"""Read-only listing queries against the new PostgreSQL schema.

Only public columns are selected. listing_restricted and secure image refs are
never joined here, which keeps sensitive fields out of list/map serialization.
"""
from __future__ import annotations

import uuid
from datetime import datetime, time, timedelta
from zoneinfo import ZoneInfo
from decimal import Decimal, InvalidOperation
from typing import Any, Iterable

from sqlalchemy import Numeric, Select, and_, case, cast, false, func, or_, select
from sqlalchemy.orm import Session
from sqlalchemy.sql.elements import ColumnElement

from app.api.errors import ApiError
from app.models.domain import ImageAsset, Listing, ListingPoint, PropertyMedia, PropertyOpenHouse, PropertyRoom, ProviderRawRecord, Source
from app.schemas.generated import AmpPropertyDetail, AmpRoomDetail, Bounds, ListingSelection
from app.services.image_paths import IMAGE_EXTENSIONS


def _opaque(value: Any) -> str:
    root = getattr(value, "root", value)
    return str(root)


def _enum_value(value: Any) -> str:
    return str(getattr(value, "value", value))


def _decimal(value: Any) -> Decimal:
    try:
        return Decimal(str(getattr(value, "root", value)))
    except (InvalidOperation, TypeError, ValueError):
        raise ApiError(422, "INVALID_FILTER", "请检查筛选条件。") from None


def _uuid_or_none(value: Any) -> uuid.UUID | None:
    try:
        return uuid.UUID(_opaque(value))
    except (ValueError, TypeError, AttributeError):
        return None


def _id_values(values: Iterable[Any] | None) -> list[str]:
    if not values:
        return []
    return [_opaque(v) for v in values]


def _selection_root(selection: Any) -> Any:
    """Accept both ListingSelection and already-unwrapped selection models.

    Contract routes pass ``body.selection.root``, while module config keeps a
    full RootModel. Normalizing here avoids a 500 on either path.
    """
    return getattr(selection, "root", selection)


def public_address_location(session: Session, address: str) -> tuple[str | None, float, float] | None:
    """Resolve only a unique public address (optionally suffixed with its city)."""
    address_key = address.casefold()
    stmt = (select(Listing.city, Listing.latitude, Listing.longitude).join(Source)
            .where(Source.active.is_(True), Listing.access_locked.is_(False),
                   or_(func.lower(Listing.address_line) == address_key,
                       func.lower(Listing.address_line + ", " + Listing.city) == address_key))
            .distinct().limit(2))
    rows = session.execute(stmt).all()
    if len(rows) != 1:
        return None
    city, lat, lon = rows[0]
    if lat is None or lon is None or not (-90 <= lat <= 90 and -180 <= lon <= 180):
        return None
    return city, float(lat), float(lon)


def public_address_point(session: Session, address: str) -> dict[str, float] | None:
    location = public_address_location(session, address)
    if location is None:
        return None
    return {"latitude": location[1], "longitude": location[2]}


def _open_house_exists(window: str, now: datetime):
    local = now.astimezone(ZoneInfo("America/Toronto"))
    start_day = local.date() + timedelta(days=int(window == "tomorrow"))
    start = max(local, datetime.combine(start_day, time.min, local.tzinfo))
    end = datetime.combine(start_day + timedelta(days=7 if window == "next7Days" else 1), time.min, local.tzinfo)
    event = PropertyOpenHouse
    event_date = event.attributes["date"].astext
    # Date-only AMP events have day precision. Do not invent a start time.
    dated = [event.start_at.is_(None), event_date.op("~")(r"^\d{4}-\d{2}-\d{2}$"),
             event_date >= start_day.isoformat(), or_(event.end_at.is_(None), event.end_at > start)]
    timed = [event.start_at.is_not(None), or_(event.end_at > start,
             and_(event.end_at.is_(None), event.start_at >= start))]
    if window != "anyUpcoming":
        dated.append(event_date < end.date().isoformat())
        timed.append(event.start_at < end)
    return select(event.id).where(
        event.listing_id == Listing.id, event.source_id == Listing.source_id,
        func.lower(event.attributes["status"].astext) == "active",
        func.lower(event.attributes["type"].astext) == "public",
        or_(and_(*dated), and_(*timed)),
    ).exists()


def _apply_selection(
    selection: ListingSelection,
    conditions: list[ColumnElement[bool]],
    joins: set[str],
) -> None:
    selected = _selection_root(selection)
    if getattr(selected, "kind", None) == "ids":
        ids = [_uuid_or_none(v) for v in selected.listingIds]
        ids = [value for value in ids if value is not None]
        conditions.append(Listing.id.in_(ids) if ids else false())
        return

    filters = selected.filters
    transaction = _enum_value(filters.transaction)
    conditions.append(func.lower(Listing.listing_type) == transaction)

    statuses = [_enum_value(v).lower() for v in (filters.statuses or [])]
    if statuses:
        conditions.append(func.lower(Listing.status).in_(statuses))

    if filters.category is not None:
        conditions.append(
            Listing.normalized_payload.op("->>")("category") == _enum_value(filters.category)
        )

    if filters.query:
        keyword = filters.query.strip()
        city = keyword.casefold()
        if city in {"多伦多", "多倫多"}:
            city = "toronto"
        named_city = or_(
            func.lower(Listing.city) == city,
            func.lower(Listing.normalized_payload.op("->>")("municipalityName")) == city,
        )
        if city == "toronto":
            conditions.append(named_city)
        else:
            pattern = f"%{keyword}%"
            conditions.append(or_(named_city, Listing.address_line.ilike(pattern), Listing.description.ilike(pattern)))

    if filters.municipalityId is not None or filters.communityId is not None:
        # Canonical region IDs are pending (FIELDS-01/DATA-01).
        raise ApiError(
            503,
            "DATA_UNAVAILABLE",
            "区域规范 ID 尚不可用，没有以名称或半径替代。",
            retryable=True,
        )

    if filters.propertyTypeIds:
        ids = [_opaque(v) for v in filters.propertyTypeIds]
        conditions.append(
            or_(
                Listing.normalized_payload.op("->>")("propertyTypeId").in_(ids),
                Listing.property_type.in_(ids),
            )
        )

    has_price = filters.minPrice is not None or filters.maxPrice is not None
    if has_price and not filters.currency:
        raise ApiError(422, "INVALID_FILTER", "价格筛选缺少币种，未猜测市场默认币种。")
    if filters.currency:
        conditions.append(func.upper(Listing.currency) == filters.currency)

    if filters.minPrice is not None:
        conditions.append(Listing.price >= _decimal(filters.minPrice))
    if filters.maxPrice is not None:
        conditions.append(Listing.price <= _decimal(filters.maxPrice))

    if filters.minBedrooms is not None:
        conditions.append(Listing.bedrooms >= filters.minBedrooms)
    if filters.bedroomCounts:
        counts = [bucket.root for bucket in filters.bedroomCounts]
        exact = [n for n in counts if n < 5]
        choices = [Listing.bedrooms.in_(exact)] if exact else []
        if 5 in counts:
            choices.append(Listing.bedrooms >= 5)
        conditions.append(or_(*choices))
    if filters.openHouse is not None:
        conditions.append(_open_house_exists(_enum_value(filters.openHouse), datetime.now(ZoneInfo("America/Toronto"))))
    if filters.minBathrooms is not None:
        conditions.append(Listing.bathrooms >= Decimal(str(filters.minBathrooms)))

    if filters.minParkingSpaces is not None:
        total = Listing.normalized_payload["detailSource"]["ParkingTotal"].astext
        conditions.append(case((total.op("~")(r"^[0-9]+(\.[0-9]+)?$"), cast(total, Numeric))) >= filters.minParkingSpaces)
    if filters.minGarageSpaces is not None:
        raise ApiError(
            503,
            "DATA_UNAVAILABLE",
            "车库/停车位口径待确认，未与其他字段相加或推算。",
            retryable=True,
        )

    if filters.near is not None:
        joins.add("points")

    if filters.schoolId is not None:
        raise ApiError(
            503,
            "DATA_UNAVAILABLE",
            "真实学区边界/映射尚不可用，未用附近半径替代。",
            retryable=True,
        )


def _apply_bounds(bounds: Bounds | None, conditions: list[ColumnElement[bool]]) -> None:
    if bounds is None:
        return
    south = float(bounds.southWest.latitude)
    north = float(bounds.northEast.latitude)
    west = float(bounds.southWest.longitude)
    east = float(bounds.northEast.longitude)
    conditions.append(Listing.latitude >= south)
    conditions.append(Listing.latitude <= north)
    if west <= east:
        conditions.append(Listing.longitude >= west)
        conditions.append(Listing.longitude <= east)
    else:
        conditions.append(or_(Listing.longitude >= west, Listing.longitude <= east))


def _ordering(sort: Any) -> list[Any]:
    value = _enum_value(sort) if sort is not None else "priceAsc"
    if value == "priceDesc":
        return [Listing.price.desc().nulls_last(), Listing.id.asc()]
    if value == "bedroomsDesc":
        return [Listing.bedrooms.desc().nulls_last(), Listing.id.asc()]
    return [Listing.price.asc().nulls_last(), Listing.id.asc()]


def _build_stmt(
    selection: ListingSelection,
    *,
    subject: str | None,
    bounds: Bounds | None,
    public_only: bool,
    school_boundary_wkt: str | None = None,
) -> tuple[Select[tuple[Listing, Source]], list[Any], dict[str, float]]:
    conditions: list[ColumnElement[bool]] = [
        Source.active.is_(True),
    ]
    joins: set[str] = set()
    params: dict[str, float] = {}

    _apply_selection(selection, conditions, joins)
    _apply_bounds(bounds, conditions)

    if school_boundary_wkt is not None:
        joins.add("points")
        conditions.append(school_boundary_condition(school_boundary_wkt))

    if public_only:
        conditions.append(Listing.access_locked.is_(False))

    selected = _selection_root(selection)
    ordering: list[Any] = []
    if getattr(selected, "kind", None) == "filters":
        ordering = _ordering(selected.filters.sort)
        if selected.filters.near is not None:
            params = {
                "near_latitude": float(selected.filters.near.latitude),
                "near_longitude": float(selected.filters.near.longitude),
                "near_radius_meters": float(
                    (selected.filters.radiusKm or 5) * 1000
                ),
            }
            conditions.append(text_condition(params))

    stmt = select(Listing, Source).join(Source, Listing.source_id == Source.id)
    if "points" in joins:
        stmt = stmt.outerjoin(ListingPoint, ListingPoint.listing_id == Listing.id)
    stmt = stmt.where(and_(*conditions)).order_by(*ordering)
    return stmt, ordering, params


def text_condition(params: dict[str, float]):  # type: ignore[no-untyped-def]
    from sqlalchemy import text

    return text(
        "ST_DWithin("
        "COALESCE(listing_points.geom, CASE WHEN listings.latitude BETWEEN -90 AND 90 "
        "AND listings.longitude BETWEEN -180 AND 180 THEN "
        "ST_SetSRID(ST_MakePoint(listings.longitude, listings.latitude), 4326) END)::geography, "
        "ST_SetSRID(ST_MakePoint(:near_longitude, :near_latitude), 4326)::geography, "
        ":near_radius_meters)"
    ).bindparams(**params)


def school_boundary_condition(wkt: str):
    """Keep only listings whose point is inside a real attendance area."""
    from sqlalchemy import text

    return text(
        "ST_Contains("
        "ST_GeomFromText(:school_boundary_wkt, 4326), "
        "COALESCE(listing_points.geom, CASE WHEN listings.latitude BETWEEN -90 AND 90 "
        "AND listings.longitude BETWEEN -180 AND 180 THEN "
        "ST_SetSRID(ST_MakePoint(listings.longitude, listings.latitude), 4326) END))"
    ).bindparams(school_boundary_wkt=wkt)


def search(
    session: Session,
    selection: ListingSelection,
    *,
    subject: str | None,
    limit: int,
    offset: int,
    bounds: Bounds | None = None,
    public_only: bool = False,
    school_boundary_wkt: str | None = None,
) -> tuple[list[tuple[Listing, Source]], int]:
    stmt, _, _ = _build_stmt(
        selection,
        subject=subject,
        bounds=bounds,
        public_only=public_only,
        school_boundary_wkt=school_boundary_wkt,
    )
    total = int(session.scalar(select(func.count()).select_from(stmt.subquery())) or 0)
    rows = session.execute(stmt.limit(limit).offset(offset)).all()
    return list(rows), total


def _id_condition(listing_id: Any) -> ColumnElement[bool]:
    parsed = _uuid_or_none(listing_id)
    return Listing.id == parsed if parsed else false()


def by_ids(
    session: Session,
    ids: list[Any],
    *,
    subject: str | None,
    limit: int,
    offset: int,
) -> tuple[list[tuple[Listing, Source]], int]:
    stmt = (
        select(Listing, Source)
        .join(Source, Listing.source_id == Source.id)
        .where(Source.active.is_(True))
        .where(Listing.access_locked.is_(False))
    )
    if ids:
        stmt = stmt.where(or_(*[_id_condition(value) for value in ids]))
        # Contract: cluster members are stably ordered by price ascending.
        stmt = stmt.order_by(Listing.price.asc().nulls_last(), Listing.id.asc())
    else:
        stmt = stmt.where(false())
    total = int(session.scalar(select(func.count()).select_from(stmt.subquery())) or 0)
    rows = session.execute(stmt.limit(limit).offset(offset)).all()
    return list(rows), total


def by_id(session: Session, listing_id: Any) -> tuple[Listing, Source] | None:
    parsed = _uuid_or_none(listing_id)
    if parsed is None:
        return None
    row = (
        session.execute(
            select(Listing, Source)
            .join(Source, Listing.source_id == Source.id)
            .where(Source.active.is_(True), Listing.id == parsed)
        )
    ).first()
    return row


def media_for_listing(session: Session, listing_id: Any) -> list[PropertyMedia]:
    rows = (
        session.execute(
            select(PropertyMedia)
            .where(PropertyMedia.listing_id == listing_id)
            .order_by(PropertyMedia.sort_order.asc(), PropertyMedia.media_key.asc())
            .limit(50)
        )
    ).scalars().all()
    return list(rows)


def downloaded_assets_for_listing(session: Session, listing_id: Any) -> list[ImageAsset]:
    """Only locally downloaded, path-backed assets are candidates for photos."""
    rows = (
        session.execute(
            select(ImageAsset)
            .where(
                ImageAsset.listing_id == listing_id,
                ImageAsset.status == "downloaded",
                ImageAsset.relative_path.is_not(None),
                ImageAsset.extension.in_(IMAGE_EXTENSIONS),
            )
            .order_by(ImageAsset.sort_order.asc(), ImageAsset.media_key.asc())
            .limit(50)
        )
    ).scalars().all()
    return list(rows)


def amp_detail_fields(session: Session, listing: Listing, *, allow_remarks: bool) -> dict | None:
    """Project the contract allowlist inside PostgreSQL; never load a raw entity into the API."""
    digest = (listing.normalized_payload or {}).get("propertySnapshot")
    if not digest:
        return None
    columns = [ProviderRawRecord.payload[name].label(name) for name in AmpPropertyDetail.model_fields
               if name != "PublicRemarks" or allow_remarks]
    row = session.execute(select(*columns).where(
        ProviderRawRecord.source_id == listing.source_id,
        ProviderRawRecord.listing_id == listing.id,
        ProviderRawRecord.resource_name == "Property",
        ProviderRawRecord.external_key == listing.external_listing_id,
        ProviderRawRecord.checksum_sha256 == digest,
    )).mappings().one_or_none()
    return dict(row) if row is not None else None


def rooms_for_detail(session: Session, listing: Listing) -> list[dict]:
    rows = session.scalars(select(PropertyRoom).where(
        PropertyRoom.listing_id == listing.id, PropertyRoom.source_id == listing.source_id,
        PropertyRoom.listing_key == listing.external_listing_id,
        PropertyRoom.room_status == "Active",
    ).order_by(PropertyRoom.attributes["Order"].as_integer().asc().nulls_last(), PropertyRoom.room_key))
    rooms = []
    for row in rows:
        attrs = row.attributes or {}
        room = {name: attrs.get(name) for name in AmpRoomDetail.model_fields}
        room.update(RoomKey=row.room_key, RoomStatus=row.room_status, RoomType=row.room_type)
        # Older synchronized rows used these four names inside the JSONB column.
        for name, old in (("RoomLevel", "level"), ("RoomDimensions", "dimensions"),
                          ("RoomDescription", "description"), ("RoomArea", "area")):
            if name not in attrs:
                room[name] = attrs.get(old)
        rooms.append(room)
    return rooms
