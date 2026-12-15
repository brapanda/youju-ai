"""Upserts for normalized AMP/PropTx RESO resources.

Functions do not commit; the caller owns the transaction so a batch is atomic.
Raw payloads go to provider_raw_records, never to listings.raw_payload.
"""
from __future__ import annotations

import hashlib
import json
from datetime import datetime
from decimal import Decimal
from pathlib import Path
from typing import Any, TypeVar

from sqlalchemy import delete, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.schemas.generated import AmpRoomDetail
from app.models.domain import (
    ImageAsset,
    ImageJob,
    Listing,
    ListingOffice,
    ModuleConfig,
    PropertyHistory,
    ProviderAllowlist,
    PropertyMedia,
    PropertyOpenHouse,
    PropertyRoom,
    ProviderRawRecord,
    ProviderSyncCursor,
    ResoFieldMetadata,
    ResoLookup,
    ResoMember,
    ResoOffice,
    ResoQueue,
    Source,
)
from app.services.image_paths import (
    build_absolute_path,
    build_relative_path,
    extension_from_url,
    is_image_media,
)

ModelT = TypeVar("ModelT")


def checksum(payload: dict[str, Any]) -> str:
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def get_source(session: Session, code: str) -> Source | None:
    return session.scalar(select(Source).where(Source.code == code))


def ensure_source(
    session: Session,
    *,
    code: str,
    provider: str,
    region_code: str,
    active: bool = False,
) -> Source:
    row = get_source(session, code)
    if row is None:
        row = Source(
            code=code,
            provider=provider,
            region_code=region_code,
            country="CA",
            province_state="Ontario",
            license_info={"status": "pending-review"},
            active=active,
        )
        session.add(row)
        session.flush()
    return row


def source_active(session: Session, key: str, default: bool = False) -> bool:
    row = session.get(ModuleConfig, key)
    if row is not None and row.enabled and isinstance(row.config, dict):
        return bool(row.config.get("value", default))
    return default


def provider_allowed(session: Session, code: str, base_url: str) -> bool:
    """Opt-in gate for a provider endpoint; no implicit allowlist rows."""
    row = session.get(ProviderAllowlist, code)
    if row is None or not row.active:
        return False
    return row.base_url.rstrip("/") == base_url.rstrip("/")


def _upsert(
    session: Session,
    model: type[ModelT],
    conditions: list[Any],
    values: dict[str, Any],
) -> ModelT:
    row = session.scalar(select(model).where(*conditions))
    if row is None:
        row = model(**values)
        session.add(row)
    else:
        for key, value in values.items():
            setattr(row, key, value)
    session.flush()
    return row


def upsert_field_metadata(
    session: Session, *, source_id: Any, namespace: dict[str, Any]
) -> int:
    count = 0
    for resource, entity in namespace.items():
        if not isinstance(entity, dict) or entity.get("$Kind") != "EntityType":
            continue
        keys = set(entity.get("$Key") or [])
        for field, definition in entity.items():
            if field.startswith("$") or field.startswith("@") or not isinstance(definition, dict):
                continue
            _upsert(
                session,
                ResoFieldMetadata,
                [
                    ResoFieldMetadata.source_id == source_id,
                    ResoFieldMetadata.resource_name == resource,
                    ResoFieldMetadata.field_name == field,
                ],
                {
                    "source_id": source_id,
                    "resource_name": resource,
                    "field_name": field,
                    "data_type": definition.get("$Type"),
                    "is_key": field in keys,
                    "is_nullable": bool(definition.get("$Nullable", True)),
                    "field_metadata": dict(definition),
                },
            )
            count += 1
    return count


def upsert_raw_record(
    session: Session,
    *,
    source_id: Any,
    resource: str,
    external_key: str,
    payload: dict[str, Any],
    listing_id: Any | None = None,
    expires_at: datetime | None = None,
) -> ProviderRawRecord:
    digest = checksum(payload)
    stmt = insert(ProviderRawRecord).values(
        source_id=source_id, resource_name=resource, external_key=external_key,
        checksum_sha256=digest, payload=payload, listing_id=listing_id, expires_at=expires_at,
    )
    stmt = stmt.on_conflict_do_update(
        constraint="uq_provider_raw_record",
        set_={
            "listing_id": func.coalesce(stmt.excluded.listing_id, ProviderRawRecord.listing_id),
            "expires_at": func.coalesce(stmt.excluded.expires_at, ProviderRawRecord.expires_at),
        },
    )
    return session.scalars(stmt.returning(ProviderRawRecord)).one()


def upsert_listing(
    session: Session,
    *,
    source: Source,
    region_code: str,
    values: dict[str, Any],
    payload: dict[str, Any],
    property_record: dict[str, Any],
) -> Listing:
    update = {
        "listing_type": values.get("listing_type"),
        "property_type": payload.get("subtype"),
        "status": values.get("status"),
        "address_line": values.get("address_line"),
        "city": values.get("city"),
        "postal_code": values.get("postal_code"),
        "price": values.get("price"),
        "close_price": values.get("close_price"),
        "close_date": values.get("close_date"),
        "living_area_range": values.get("living_area_range"),
        "living_area_units": values.get("living_area_units"),
        "building_area_total": values.get("building_area_total"),
        "building_area_units": values.get("building_area_units"),
        "approximate_age": values.get("approximate_age"),
        "city_region": values.get("city_region"),
        "currency": values.get("currency") or "CAD",
        "bedrooms": values.get("bedrooms"),
        "bathrooms": values.get("bathrooms"),
        "square_feet": values.get("square_feet"),
        "year_built": values.get("year_built"),
        "latitude": values.get("latitude"),
        "longitude": values.get("longitude"),
        "description": values.get("description"),
        "source_url": values.get("source_url"),
        "access_locked": bool(values.get("access_locked", False)),
        "normalized_payload": payload,
    }
    last_seen = values.get("last_seen_at")
    if isinstance(last_seen, datetime):
        update["last_seen_at"] = last_seen
    stmt = insert(Listing).values(
        source_id=source.id, region_code=region_code, country=source.country,
        province_state=source.province_state, external_listing_id=values["external_listing_id"],
        **update,
    )
    replacements = {key: stmt.excluded[key] for key in update}
    replacements["access_locked"] = Listing.access_locked | stmt.excluded.access_locked
    replacements["normalized_payload"] = Listing.normalized_payload.op("||")(stmt.excluded.normalized_payload)
    replacements["updated_at"] = func.now()
    stmt = stmt.on_conflict_do_update(
        constraint="uq_listing_natural_key", set_=replacements,
        where=Listing.last_seen_at <= last_seen if last_seen else False,
    )
    listing = session.scalar(stmt.returning(Listing), execution_options={"populate_existing": True})
    if listing is not None:
        _sync_listing_office(session, listing, property_record)
        return listing
    # A concurrent refresh already stored a newer version. The caller still
    # archives the older raw record against the same listing ID.
    return session.scalars(select(Listing).where(
        Listing.source_id == source.id, Listing.region_code == region_code,
        Listing.external_listing_id == values["external_listing_id"],
    )).one()


def _text(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _int(value: Any) -> int | None:
    if value is None:
        return None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def _money(value: Any) -> Decimal | None:
    if value is None:
        return None
    try:
        return Decimal(str(value))
    except Exception:
        return None


def _time(value: Any) -> datetime | None:
    if isinstance(value, datetime):
        return value
    if not isinstance(value, str) or not value:
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def upsert_media(
    session: Session, *, source_id: Any, listing: Listing, row: dict[str, Any]
) -> PropertyMedia | None:
    media_key = _text(row.get("MediaKey"))
    if not media_key:
        return None
    return _upsert(
        session,
        PropertyMedia,
        [PropertyMedia.source_id == source_id, PropertyMedia.media_key == media_key],
        {
            "source_id": source_id,
            "listing_id": listing.id,
            "listing_key": _text(row.get("ResourceRecordKey")) or listing.external_listing_id,
            "media_key": media_key,
            "media_url": _text(row.get("MediaURL")),
            "media_type": _text(row.get("MediaType")),
            "media_status": _text(row.get("MediaStatus")),
            "modification_timestamp": _time(row.get("MediaModificationTimestamp")),
            "sort_order": _int(row.get("Order")) or 0,
            "width": _int(row.get("ImageWidth")),
            "height": _int(row.get("ImageHeight")),
            "attributes": {
                "permission": _text(row.get("Permission")),
                "imageOf": _text(row.get("ImageOf")),
                "resourceName": _text(row.get("ResourceName")),
                "preferredPhotoYN": row.get("PreferredPhotoYN"),
            },
        },
    )


def ensure_image_asset(
    session: Session,
    *,
    source_code: str,
    listing: Listing,
    media: PropertyMedia,
    origin: str = "amp",
    status: str = "pending-license",
    license_status: str = "pending-review",
) -> ImageAsset | None:
    """Link photo media to a deterministic sharded target path.

    Documents, videos, and other non-photo media stay metadata-only. This never
    downloads or exposes ``MediaURL``. For AMP rows the asset stays
    ``pending-license`` until the image licence is explicitly confirmed.
    """
    if not is_image_media(media.media_url, media.media_type):
        return None
    settings = get_settings()
    root = Path(settings.image_storage_root).expanduser().resolve()
    extension = extension_from_url(media.media_url, media.media_type)
    relative = build_relative_path(
        source=source_code,
        region=listing.region_code,
        bucket_key=listing.house_id or listing.external_listing_id,
        sort_order=media.sort_order or 0,
        media_key=media.media_key,
        extension=extension,
    )
    listing_key = media.listing_key or listing.external_listing_id
    file_path = str(build_absolute_path(root, relative))
    values = {
        "source": source_code,
        "region": listing.region_code,
        "listing_key": listing_key,
        "external_listing_id": listing.external_listing_id,
        "listing_id": listing.id,
        "property_media_id": media.id,
        "media_key": media.media_key,
        "origin": origin,
        "storage_root": str(root),
        "relative_path": str(relative),
        "source_url": media.media_url,
        "extension": extension,
        "license_status": license_status,
        "house_id": listing.house_id,
        "file_path": file_path,
        "sort_order": media.sort_order or 0,
        "status": status,
        "width": media.width,
        "height": media.height,
    }
    row = session.scalar(
        select(ImageAsset).where(ImageAsset.property_media_id == media.id)
    )
    if row is None:
        # uq_image_asset is the natural key. Reuse an existing row even when
        # the provider media id changed across a resync.
        row = session.scalar(
            select(ImageAsset).where(
                ImageAsset.source == source_code,
                ImageAsset.region == listing.region_code,
                ImageAsset.listing_key == listing_key,
                ImageAsset.file_path == file_path,
            )
        )
    if row is None:
        row = ImageAsset(**values)
        session.add(row)
    else:
        if (
            row.status == "downloaded"
            and row.file_path
            and Path(row.file_path).is_file()
        ):
            # Never orphan an already-downloaded file just because the path
            # scheme or provider metadata changed. Keep the working target.
            values["storage_root"] = row.storage_root
            values["relative_path"] = row.relative_path
            values["file_path"] = row.file_path
        for key, value in values.items():
            setattr(row, key, value)
    session.flush()
    return row


def ensure_image_job(session: Session, asset: ImageAsset, *, priority: int = 100) -> ImageJob:
    """Queue at most one image job per asset.

    Downloads are never started implicitly by a metadata sync. A caller must
    explicitly select and enqueue the assets it is allowed to fetch.
    """
    row = session.scalar(
        select(ImageJob)
        .where(ImageJob.image_asset_id == asset.id)
        .order_by(ImageJob.created_at.desc())
        .limit(1)
    )
    if row is not None:
        return row
    row = ImageJob(image_asset_id=asset.id, state="queued", priority=priority)
    session.add(row)
    session.flush()
    return row


def upsert_room(session: Session, *, source_id: Any, listing: Listing, row: dict[str, Any]) -> None:
    room_key = _text(row.get("RoomKey"))
    if not room_key:
        return
    values = {
        "listing_id": listing.id,
        "listing_key": _text(row.get("ListingKey")) or listing.external_listing_id,
        "room_type": _text(row.get("RoomType")),
        "room_status": _text(row.get("RoomStatus")),
        "modification_timestamp": _time(row.get("ModificationTimestamp")),
        "attributes": {
            **{k: row[k] for k in AmpRoomDetail.model_fields if k in row
               and k not in {"RoomKey", "RoomType", "RoomStatus"}},
            "roomSnapshot": checksum(row),
        },
    }
    stmt = insert(PropertyRoom).values(source_id=source_id, room_key=room_key, **values)
    session.execute(stmt.on_conflict_do_update(
        constraint="uq_property_rooms",
        set_={**{k: stmt.excluded[k] for k in values}, "updated_at": func.now()},
        where=(PropertyRoom.modification_timestamp.is_(None)
               | (PropertyRoom.modification_timestamp <= stmt.excluded.modification_timestamp)),
    ))


def upsert_open_house(
    session: Session, *, source_id: Any, listing: Listing, row: dict[str, Any]
) -> None:
    key = _text(row.get("OpenHouseKey"))
    if not key:
        return
    _upsert(
        session,
        PropertyOpenHouse,
        [PropertyOpenHouse.source_id == source_id, PropertyOpenHouse.open_house_key == key],
        {
            "source_id": source_id,
            "listing_id": listing.id,
            "listing_key": _text(row.get("ListingKey")) or listing.external_listing_id,
            "open_house_key": key,
            "start_at": _time(row.get("OpenHouseStartTime")),
            "end_at": _time(row.get("OpenHouseEndTime")),
            "attributes": {
                "date": _text(row.get("OpenHouseDate")),
                "status": _text(row.get("OpenHouseStatus")),
                "type": _text(row.get("OpenHouseType")),
            },
        },
    )


def upsert_history(
    session: Session, *, source_id: Any, listing: Listing | None, row: dict[str, Any]
) -> None:
    key = _text(row.get("HistoryTransactionalKey"))
    if not key:
        return
    changed_at = _time(row.get("ModificationTimestamp"))
    if changed_at is None:
        return
    _upsert(
        session,
        PropertyHistory,
        [
            PropertyHistory.source_id == source_id,
            PropertyHistory.resource_name == _text(row.get("ResourceName")) or "Property",
            PropertyHistory.record_key == key,
            PropertyHistory.field_name == _text(row.get("FieldName")) or "",
            PropertyHistory.changed_at == changed_at,
        ],
        {
            "source_id": source_id,
            "listing_id": listing.id if listing is not None else None,
            "listing_key": _text(row.get("ListingKey")),
            "resource_name": _text(row.get("ResourceName")) or "Property",
            "record_key": key,
            "field_name": _text(row.get("FieldName")) or "",
            "old_value": row.get("PreviousValue"),
            "new_value": row.get("NewValue"),
            "changed_at": changed_at,
            "attributes": {"change_type": _text(row.get("ChangeType"))},
        },
    )


def upsert_member(session: Session, *, source_id: Any, row: dict[str, Any]) -> None:
    key = _text(row.get("MemberKey"))
    if not key:
        return
    _upsert(
        session,
        ResoMember,
        [ResoMember.source_id == source_id, ResoMember.member_key == key],
        {
            "source_id": source_id,
            "member_key": key,
            "office_key": _text(row.get("OfficeKey")),
            "first_name": _text(row.get("MemberFirstName")),
            "last_name": _text(row.get("MemberLastName")),
            "member_status": _text(row.get("MemberStatus")),
            "attributes": {"memberFullName": _text(row.get("MemberFullName"))},
        },
    )


def upsert_office(session: Session, *, source_id: Any, row: dict[str, Any]) -> None:
    key = _text(row.get("OfficeKey"))
    if not key:
        return
    stmt = insert(ResoOffice).values(source_id=source_id, office_key=key,
                                     office_name=_text(row.get("OfficeName")),
                                     office_status=_text(row.get("OfficeStatus")))
    session.execute(stmt.on_conflict_do_update(constraint="uq_reso_offices", set_={
        "office_name": stmt.excluded.office_name, "office_status": stmt.excluded.office_status,
        "updated_at": func.now(),
    }))


def _sync_listing_office(session: Session, listing: Listing, record: dict[str, Any]) -> None:
    # An accepted full Property snapshot replaces the previous assignment.
    key = record.get("ListOfficeKey")
    if not isinstance(key, str) or not key.strip():
        session.execute(delete(ListingOffice).where(ListingOffice.listing_id == listing.id))
        return
    key = key.strip()
    name = record.get("ListOfficeName")
    name = name.strip() or None if isinstance(name, str) else None
    # The Office feed can be empty. Reserve the key without overwriting directory data.
    office = insert(ResoOffice).values(source_id=listing.source_id, office_key=key)
    session.execute(office.on_conflict_do_nothing(constraint="uq_reso_offices"))
    link = insert(ListingOffice).values(listing_id=listing.id, source_id=listing.source_id,
                                        office_key=key, office_name=name)
    session.execute(link.on_conflict_do_update(index_elements=[ListingOffice.listing_id], set_={
        "office_key": link.excluded.office_key, "office_name": link.excluded.office_name,
    }))


def upsert_lookup(session: Session, *, source_id: Any, row: dict[str, Any]) -> None:
    name = _text(row.get("LookupName"))
    value = _text(row.get("LookupValue"))
    if not name or not value:
        return
    _upsert(
        session,
        ResoLookup,
        [
            ResoLookup.source_id == source_id,
            ResoLookup.lookup_name == name,
            ResoLookup.lookup_value == value,
        ],
        {
            "source_id": source_id,
            "lookup_name": name,
            "lookup_value": value,
            "display_name": _text(row.get("LegacyODataValue")),
            "active": _text(row.get("LookupStatus")) == "Active",
            "attributes": {"order": row.get("Order")},
        },
    )


def upsert_queue(session: Session, *, source_id: Any, row: dict[str, Any]) -> None:
    key = _text(row.get("QueueTransactionKey"))
    if not key:
        return
    _upsert(
        session,
        ResoQueue,
        [ResoQueue.source_id == source_id, ResoQueue.queue_key == key],
        {
            "source_id": source_id,
            "queue_key": key,
            "resource_name": _text(row.get("ResourceName")) or "",
            "record_key": _text(row.get("ResourceRecordKey")) or "",
            "change_type": _text(row.get("QueueTransactionType")),
            "changed_at": _time(row.get("ModificationTimestamp")),
            "attributes": {"className": _text(row.get("ClassName"))},
        },
    )


def get_cursor(
    session: Session, *, source_id: Any, resource: str, scope_key: str
) -> ProviderSyncCursor | None:
    return session.scalar(
        select(ProviderSyncCursor).where(
            ProviderSyncCursor.source_id == source_id,
            ProviderSyncCursor.resource_name == resource,
            ProviderSyncCursor.scope_key == scope_key,
        )
    )


def upsert_cursor(
    session: Session,
    *,
    source_id: Any,
    resource: str,
    scope_key: str,
    last_timestamp: datetime,
    last_key: str,
    stats: dict[str, Any] | None = None,
) -> ProviderSyncCursor:
    return _upsert(
        session,
        ProviderSyncCursor,
        [
            ProviderSyncCursor.source_id == source_id,
            ProviderSyncCursor.resource_name == resource,
            ProviderSyncCursor.scope_key == scope_key,
        ],
        {
            "source_id": source_id,
            "resource_name": resource,
            "scope_key": scope_key,
            "last_timestamp": last_timestamp,
            "last_key": last_key,
            "state": "idle",
            "stats": stats or {},
        },
    )
