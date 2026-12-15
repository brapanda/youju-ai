"""Listings service: maps authorized DB rows to contract response models."""
from __future__ import annotations

from contextlib import contextmanager
from datetime import datetime
from decimal import Decimal
from pathlib import Path
from typing import Any, Iterator
from urllib.parse import quote, urlsplit

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.errors import ApiError, data_unavailable
from app.api.pagination import decode_cursor, page_info
from app.core.config import get_settings
from app.core.db import SessionLocal
from app.models.domain import Listing, Source
from app.repositories import listing_repository
from app.schemas.generated import (
    Category,
    Listing,
    ListingDetail,
    ListingPage,
    ListingSelection,
    LocalizedText,
    Price,
    Provenance,
    PublicListing,
    PublicListingDetail,
    RegionRef,
    Status,
    Transaction,
)

_STATUS_MAP = {
    "active": Status.Active,
    "sold": Status.Sold,
    "delisted": Status.Delisted,
    "offmarket": Status.Delisted,
}
TOUR_URL_FIELDS = (
    "VirtualTourURLBranded", "VirtualTourURLBranded2",
    "VirtualTourURLUnbranded", "VirtualTourURLUnbranded2",
)


@contextmanager
def _session() -> Iterator[Session]:
    session = SessionLocal()
    try:
        yield session
    except SQLAlchemyError:
        raise data_unavailable("房源数据源或数据库暂不可用。") from None
    finally:
        session.close()


def _require_provider() -> None:
    settings = get_settings()
    if settings.test_fixtures_allowed:
        # Explicitly isolated test database only; no production fallback.
        return
    if settings.allow_db_listings:
        # Isolated test service reading an explicitly synced mirror. This never
        # permits demo data; it only lets already-stored rows be served.
        return
    if not settings.proptx_base_url or not settings.proptx_api_key:
        raise data_unavailable("房源数据源尚未接入，没有返回开发样例。")


def _opaque(value: Any) -> str:
    return str(getattr(value, "root", value))


def _validate_geographic_filters(selection: ListingSelection) -> None:
    """Enforce contract cross-field rules omitted by generated models."""
    selected = getattr(selection, "root", selection)
    if getattr(selected, "kind", None) != "filters":
        return
    filters = selected.filters
    if filters.communityId is not None and filters.municipalityId is None:
        raise ApiError(422, "INVALID_FILTER", "社区筛选必须同时提供所属市政 ID。")
    if ("radiusKm" in filters.model_fields_set
            and filters.radiusKm is not None and filters.near is None):
        raise ApiError(422, "INVALID_FILTER", "半径筛选必须同时提供中心坐标。")
    geographic = (filters.near, filters.municipalityId, filters.schoolId)
    if sum(value is not None for value in geographic) > 1:
        raise ApiError(422, "INVALID_FILTER", "附近、市政与学校边界筛选不能同时使用。")


def _as_nonnegative_int(value: Any) -> int | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, int) and value >= 0:
        return value
    return None


def _https_url(value: Any) -> str | None:
    if isinstance(value, str) and value.startswith("https://"):
        return value
    return None


def _timestamp(value: Any) -> datetime | None:
    return value if isinstance(value, datetime) else None


def tour_link(value: Any) -> str | None:
    if not isinstance(value, str) or not value.startswith(("https://", "http://")):
        return None
    if "\\" in value or any(char.isspace() or ord(char) < 32 for char in value):
        return None
    try:
        url = urlsplit(value)
        if url.hostname and url.username is None and url.password is None:
            return value
    except ValueError:
        pass
    return None


def _region(payload: dict[str, Any], prefix: str) -> dict[str, Any] | None:
    identifier = payload.get(f"{prefix}Id")
    name = payload.get(f"{prefix}Name")
    if identifier and name:
        return {"id": _opaque(identifier), "name": str(name)}
    return None


def _localized(payload: dict[str, Any], prefix: str) -> dict[str, Any] | None:
    zh = payload.get(f"{prefix}Zh")
    en = payload.get(f"{prefix}En")
    if not zh and not en:
        return None
    return {"zh": str(zh) if zh else None, "en": str(en) if en else None}


def _provenance(row: tuple[Listing, Source]) -> Provenance:
    listing, source = row
    return Provenance.model_validate(
        {
            "provider": source.provider or None,
            "asOf": _timestamp(listing.updated_at),
            "referenceUrl": _https_url(listing.source_url),
        }
    )


def _price(listing: Listing) -> dict[str, Any] | None:
    if listing.price is None:
        return None
    amount = Decimal(listing.price)
    if amount < 0:
        return None
    period = listing.normalized_payload.get("pricePeriod")
    return Price.model_validate(
        {
            "amount": format(amount, "f"),
            "currency": listing.currency,
            "period": str(period) if period else None,
        }
    )


def _photo_from_asset(asset: Any) -> dict[str, Any] | None:
    """Expose only locally downloaded files, and only through an explicit gate.

    Production keeps ``image_public_base_url`` empty and
    ``image_expose_pending_license`` false, so provider ``MediaURL`` values and
    pending-licence files never appear in a response.
    """
    settings = get_settings()
    base = (settings.image_public_base_url or "").strip().rstrip("/")
    if not settings.test_fixtures_allowed or not _https_url(base):
        return None
    if getattr(asset, "status", None) != "downloaded":
        return None
    license_status = str(getattr(asset, "license_status", "") or "")
    if license_status != "cleared" and not (
        settings.image_expose_pending_license
        and license_status in {"pending-review", "test-only-fixture"}
    ):
        return None
    relative = getattr(asset, "relative_path", None)
    if not relative or Path(relative).is_absolute() or ".." in Path(relative).parts:
        return None
    root = settings.image_storage_root.resolve()
    target = (root / relative).resolve()
    if not target.is_relative_to(root) or not target.is_file():
        return None
    return {"url": f"{base}/media/{asset.listing_id}/{quote(relative)}"}


def _photos_for_listing(session: Session | None, listing: Listing) -> list[dict[str, Any]]:
    if session is None:
        return []
    photos: list[dict[str, Any]] = []
    for asset in listing_repository.downloaded_assets_for_listing(session, listing.id):
        photo = _photo_from_asset(asset)
        if photo is not None:
            photos.append(photo)
    return photos


def _property_type(payload: dict[str, Any]) -> dict[str, Any] | None:
    entry_id = payload.get("propertyTypeId")
    label = payload.get("propertyTypeLabel") or payload.get("subtype")
    if isinstance(entry_id, str) and isinstance(label, str) and entry_id and label:
        return {"id": entry_id, "label": {"zh": None, "en": label}}
    return None


def _common_fields(
    row: tuple[Listing, Source], *, session: Session | None = None
) -> dict[str, Any] | None:
    listing, _ = row
    try:
        transaction = Transaction(str(listing.listing_type).lower())
    except ValueError:
        # Unknown supplier mapping must not be guessed from examples.
        return None

    payload = listing.normalized_payload or {}
    facts = payload.get("detailSource") or {}
    garage_spaces = _as_nonnegative_int(payload.get("garageSpaces"))
    garage = facts.get("GarageParkingSpaces")
    if isinstance(garage, str):
        text = garage.strip()
        if text.isascii() and text.isdigit() and len(text) <= 10:
            garage_spaces = int(text)
    parking_spaces = _as_nonnegative_int(facts.get("ParkingSpaces"))
    if parking_spaces is None:
        parking_spaces = _as_nonnegative_int(payload.get("parkingSpaces"))
    status = _STATUS_MAP.get(str(listing.status).lower())
    category_value = payload.get("category")
    try:
        category = Category(category_value) if category_value else None
    except ValueError:
        category = None

    location = None
    if (listing.latitude is not None and -90 <= float(listing.latitude) <= 90
            and listing.longitude is not None and -180 <= float(listing.longitude) <= 180):
        location = {
            "latitude": float(listing.latitude),
            "longitude": float(listing.longitude),
        }

    return {
        "id": str(listing.id),
        "access": "public",
        "transaction": transaction.value,
        "price": _price(listing),
        "address": listing.address_line,
        "municipality": _region(payload, "municipality"),
        "community": _region(payload, "community"),
        "bedrooms": listing.bedrooms,
        "bathrooms": float(listing.bathrooms) if listing.bathrooms is not None else None,
        "listingId": payload.get("listingId"),
        "garage": facts.get("GarageType"),
        "garageSpaces": garage_spaces,
        "parkingSpaces": parking_spaces,
        "parkingTotal": facts.get("ParkingTotal"),
        "officeName": facts.get("ListOfficeName"),
        "status": status.value if status else None,
        "propertyType": _property_type(payload),
        "category": category.value if category else None,
        "photos": _photos_for_listing(session, listing),
        "location": location,
        "source": _provenance(row),
    }


def _public(
    row: tuple[Listing, Source], *, session: Session | None = None
) -> PublicListing | None:
    fields = _common_fields(row, session=session)
    if fields is None:
        return None
    listing, _ = row
    facts = (listing.normalized_payload or {}).get("detailSource") or {}
    fields.update(
        closePrice=listing.close_price,
        closeDate=listing.close_date,
        listingDate=facts.get("ListingContractDate"),
        city=listing.city,
        postalCode=listing.postal_code,
        cityRegion=listing.city_region,
        bedroomsAboveGrade=_as_nonnegative_int(facts.get("BedroomsAboveGrade")),
        bedroomsBelowGrade=_as_nonnegative_int(facts.get("BedroomsBelowGrade")),
    )
    return PublicListing.model_validate(fields)


def _populated_fields(values: dict[str, Any]) -> dict[str, Any]:
    return {key: value for key, value in values.items()
            if value is not None and value != [] and not (isinstance(value, str) and not value.strip())}


def _detail(
    row: tuple[Listing, Source], *, session: Session | None = None, subject: str | None = None
) -> PublicListingDetail | None:
    fields = _common_fields(row, session=session)
    if not fields:
        return None
    payload = row[0].normalized_payload or {}
    fields["description"] = _localized(payload, "description")
    fields["rooms"] = []
    if session is not None and get_settings().test_fixtures_allowed and row[1].code == "proptx-on":
        property_values = listing_repository.amp_detail_fields(
            session, row[0], allow_remarks=bool(subject) or get_settings().amp_public_remarks_allowed,
        )
        if property_values:
            for key in TOUR_URL_FIELDS:
                property_values[key] = tour_link(property_values.get(key))
        populated = _populated_fields(property_values or {})
        if populated:
            fields["ampProperty"] = populated
        fields["rooms"] = [_populated_fields(room) for room in listing_repository.rooms_for_detail(session, row[0])]
    return PublicListingDetail.model_validate(fields)


def _locked(row: tuple[Listing, Source]) -> Listing:
    return Listing.model_validate({"id": str(row[0].id), "access": "locked"})


def _wrap_public(model: PublicListing) -> Listing:
    return Listing.model_validate(model.model_dump(mode="json", warnings=False))


def public_address_point(address: str) -> dict[str, float] | None:
    _require_provider()
    with _session() as session:
        return listing_repository.public_address_point(session, address)


def search_listings(
    selection: ListingSelection,
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
    bounds: Any = None,
    public_only: bool = False,
    school_boundary_wkt: str | None = None,
    context_extra: dict[str, Any] | None = None,
) -> ListingPage:
    _validate_geographic_filters(selection)
    context = {
        "operation": "listings.search",
        "subject": subject or "anonymous",
        "selection": selection.model_dump(mode="json", warnings=False),
    }
    if bounds is not None:
        context["bounds"] = bounds.model_dump(mode="json", warnings=False)
    if context_extra:
        context.update(context_extra)
    offset = decode_cursor(context, cursor)
    _require_provider()

    with _session() as session:
        rows, total = listing_repository.search(
            session,
            selection,
            subject=subject,
            limit=limit,
            offset=offset,
            bounds=bounds,
            public_only=public_only,
            school_boundary_wkt=school_boundary_wkt,
        )

        items: list[Listing] = []
        for row in rows:
            if row[0].access_locked:
                items.append(_locked(row))
            else:
                public = _public(row, session=session)
                if public is not None:
                    items.append(_wrap_public(public))

    return ListingPage.model_validate(
        {
            "items": [item.model_dump(mode="json", warnings=False) for item in items],
            "page": page_info(
                limit=limit, offset=offset, total=total, context=context
            ).model_dump(mode="json", warnings=False),
        }
    )


def by_ids(
    ids: list[Any],
    *,
    subject: str | None,
    limit: int,
    cursor: str | None,
    offset: int | None = None,
    cursor_context: dict[str, Any] | None = None,
) -> ListingPage:
    context = cursor_context if cursor_context is not None else {
        "operation": "listings.by_ids",
        "subject": subject or "anonymous",
        "ids": [str(getattr(value, "root", value)) for value in ids],
    }
    resolved_offset = offset if offset is not None else decode_cursor(context, cursor)
    _require_provider()

    with _session() as session:
        rows, total = listing_repository.by_ids(
            session, ids, subject=subject, limit=limit, offset=resolved_offset
        )

        items = []
        for row in rows:
            public = _public(row, session=session)
            if public is not None:
                items.append(_wrap_public(public))

    return ListingPage.model_validate(
        {
            "items": [item.model_dump(mode="json", warnings=False) for item in items],
            "page": page_info(
                limit=limit, offset=resolved_offset, total=total, context=context
            ).model_dump(mode="json", warnings=False),
        }
    )


def public_listings(
    selection: ListingSelection,
    *,
    subject: str | None,
    bounds: Any = None,
) -> list[PublicListing]:
    """Internal, bounded fetch used for map clustering (not an API page)."""
    _validate_geographic_filters(selection)
    _require_provider()
    with _session() as session:
        rows, _ = listing_repository.search(
            session,
            selection,
            subject=subject,
            limit=10_000,
            offset=0,
            bounds=bounds,
            public_only=True,
        )
        models: list[PublicListing] = []
        for row in rows:
            model = _public(row, session=session)
            if model is not None:
                models.append(model)
    return models


def get_listing(listing_id: Any, *, subject: str | None) -> ListingDetail:
    _require_provider()
    with _session() as session:
        row = listing_repository.by_id(session, listing_id)
        if row is None:
            raise ApiError(404, "NOT_FOUND", "资源不可用。")
        if row[0].access_locked:
            return ListingDetail.model_validate({"id": str(row[0].id), "access": "locked"})
        detail = _detail(row, session=session, subject=subject)
    if detail is None:
        raise ApiError(404, "NOT_FOUND", "资源不可用。")
    return ListingDetail.model_validate(detail)
