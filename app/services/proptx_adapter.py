"""Incremental AMP/PropTx sync into normalized PostgreSQL tables.

Uses timestamp + unique-key replication from the AMP docs. Raw RESO objects go
to provider_raw_records; typed sub-resources go to their own tables. Unknown
status/transaction/category values are skipped, never guessed.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.domain import Listing, ModuleConfig
from app.repositories import proptx_repository as repo
from app.schemas.generated import AmpRoomDetail
from app.services.proptx_client import ProptxClient, ProptxForbidden
from app.services.proptx_mapping import load_field_map, map_property

INITIAL_TIMESTAMP = datetime(1970, 1, 1, tzinfo=timezone.utc)
INITIAL_KEY = "0"
SOURCE_CODE = "proptx-on"
REGION_CODE = "ON"
settings = get_settings()

# Confirmed by the current vendor feed; denied feeds are skipped until the
# vendor agreement changes and config is updated.
DEFAULT_RESOURCES = ["Property", "Media", "PropertyRooms", "OpenHouse", "Office", "Lookup"]
RESOURCE_CONFIG_KEY = "proptx.resources"


def active_resources(session: Session) -> list[str]:
    row = session.get(ModuleConfig, RESOURCE_CONFIG_KEY)
    if row is not None and row.enabled and isinstance(row.config, dict):
        configured = row.config.get("resources")
        if isinstance(configured, list):
            return [name for name in configured if name in RESOURCE_FIELDS]
    return list(DEFAULT_RESOURCES)

RESOURCE_FIELDS: dict[str, list[str]] = {
    "Property": [],  # Unprojected authorized entity; no navigation expansion.
    "Media": [
        "MediaKey", "ResourceRecordKey", "MediaURL", "MediaType", "MediaStatus",
        "MediaModificationTimestamp", "ModificationTimestamp", "Order",
        "ImageWidth", "ImageHeight", "Permission", "ImageOf", "ResourceName",
        "PreferredPhotoYN",
    ],
    "PropertyRooms": ["ListingKey", "ModificationTimestamp", *AmpRoomDetail.model_fields],
    "OpenHouse": [
        "OpenHouseKey", "ListingKey", "OpenHouseDate", "OpenHouseStartTime",
        "OpenHouseEndTime", "OpenHouseStatus", "OpenHouseType",
        "ModificationTimestamp",
    ],
    "HistoryTransactional": [
        "HistoryTransactionalKey", "ListingKey", "ResourceName", "FieldName",
        "PreviousValue", "NewValue", "ChangeType", "ModificationTimestamp",
    ],
    "Member": [
        "MemberKey", "OfficeKey", "MemberFirstName", "MemberLastName",
        "MemberFullName", "MemberStatus", "ModificationTimestamp",
    ],
    "Office": [
        "OfficeKey", "OfficeName", "OfficeStatus", "ModificationTimestamp",
    ],
    "Lookup": [],
    "Queue": [
        "QueueTransactionKey", "ResourceName", "ResourceRecordKey",
        "QueueTransactionType", "ClassName", "ModificationTimestamp",
    ],
}

RESOURCE_KEYS: dict[str, str] = {
    "Property": "ListingKey",
    "Media": "MediaKey",
    "PropertyRooms": "RoomKey",
    "OpenHouse": "OpenHouseKey",
    "HistoryTransactional": "HistoryTransactionalKey",
    "Member": "MemberKey",
    "Office": "OfficeKey",
    "Lookup": "LookupKey",
    "Queue": "QueueTransactionKey",
}


def _timestamp(value: datetime) -> str:
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def _row_key(resource: str, row: dict[str, Any]) -> str:
    key_field = RESOURCE_KEYS[resource]
    return str(row.get(key_field) or "")


def _row_timestamp(resource: str, row: dict[str, Any]) -> datetime | None:
    value = row.get("ModificationTimestamp")
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=timezone.utc)


def _find_listing(
    session: Session, *, source_id: Any, region_code: str, external_id: str
) -> Listing | None:
    return session.scalar(
        select(Listing).where(
            Listing.source_id == source_id,
            Listing.region_code == region_code,
            Listing.external_listing_id == external_id,
        )
    )


def import_metadata(
    session: Session,
    client: ProptxClient,
    *,
    source_code: str = SOURCE_CODE,
    region_code: str = REGION_CODE,
) -> int:
    source = repo.ensure_source(
        session, code=source_code, provider="PropTx", region_code=region_code
    )
    metadata = client.metadata()
    namespace = metadata.get("us.ampre.webapi", {})
    if not isinstance(namespace, dict):
        raise RuntimeError("unexpected $metadata namespace")
    count = repo.upsert_field_metadata(session, source_id=source.id, namespace=namespace)
    session.commit()
    return count


def _params(
    resource: str,
    last_timestamp: datetime,
    last_key: str,
    batch_size: int,
    filter_expression: str | None = None,
) -> dict[str, str]:
    """AMP rejects relational operators in $filter; order descending instead.

    An explicit equality/boolean filter is still accepted for bounded sample
    exports (for example ``City eq 'Markham'``). The timestamp cursor remains
    the pagination mechanism, so the filter never has to use ``gt``.
    """
    key_field = RESOURCE_KEYS[resource]
    params = {
        "$orderby": f"ModificationTimestamp desc,{key_field} desc",
        "$top": str(batch_size),
    }
    if RESOURCE_FIELDS[resource]:
        params["$select"] = ",".join(RESOURCE_FIELDS[resource])
    if filter_expression:
        params["$filter"] = filter_expression
    return params


def _is_newer(
    row_timestamp: datetime | None, row_key: str, last_timestamp: datetime, last_key: str
) -> bool:
    """True when (timestamp, key) is strictly after the saved cursor."""
    if row_timestamp is None or not row_key:
        return False
    if row_timestamp > last_timestamp:
        return True
    if row_timestamp < last_timestamp:
        return False
    return row_key > last_key


def _process_row(
    session: Session,
    *,
    source: Any,
    resource: str,
    row: dict[str, Any],
    field_map: Any,
    stats: dict[str, Any],
    region_code: str,
) -> None:
    key = _row_key(resource, row)
    listing: Listing | None = None
    skipped_reason: str | None = None

    if resource == "Property":
        mapped = map_property(row, field_map)
        skipped_reason = mapped.skipped_reason
        if skipped_reason is None:
            mapped.payload["propertySnapshot"] = repo.checksum(row)
            listing = repo.upsert_listing(
                session,
                source=source,
                region_code=region_code,
                values=mapped.values,
                payload=mapped.payload,
                property_record=row,
            )
    else:
        relation_key = str(
            row.get("ResourceRecordKey") or row.get("ListingKey") or ""
        )
        if relation_key:
            listing = _find_listing(
                session,
                source_id=source.id,
                region_code=region_code,
                external_id=relation_key,
            )

    repo.upsert_raw_record(
        session,
        source_id=source.id,
        resource=resource,
        external_key=key or "unknown",
        payload=row,
        listing_id=listing.id if listing is not None else None,
    )

    if skipped_reason:
        stats["skipped_unmapped"] += 1
        if len(stats["skipped_reasons"]) < 10:
            stats["skipped_reasons"].append(skipped_reason)
        return
    if not key:
        stats["skipped_missing_key"] += 1
        return

    if resource == "Media" and listing is not None:
        media = repo.upsert_media(session, source_id=source.id, listing=listing, row=row)
        if media is not None:
            repo.ensure_image_asset(
                session,
                source_code=source.code,
                listing=listing,
                media=media,
            )
    elif resource == "PropertyRooms" and listing is not None:
        repo.upsert_room(session, source_id=source.id, listing=listing, row=row)
    elif resource == "OpenHouse" and listing is not None:
        repo.upsert_open_house(session, source_id=source.id, listing=listing, row=row)
    elif resource == "HistoryTransactional":
        repo.upsert_history(session, source_id=source.id, listing=listing, row=row)
    elif resource == "Member":
        repo.upsert_member(session, source_id=source.id, row=row)
    elif resource == "Office":
        repo.upsert_office(session, source_id=source.id, row=row)
    elif resource == "Lookup":
        repo.upsert_lookup(session, source_id=source.id, row=row)
    elif resource == "Queue":
        repo.upsert_queue(session, source_id=source.id, row=row)

    stats["written"] += 1


def sync_resource(
    session: Session,
    client: ProptxClient,
    resource: str,
    *,
    batch_size: int = 100,
    max_batches: int = 1,
    source_code: str = SOURCE_CODE,
    region_code: str = REGION_CODE,
    backfill: bool = False,
    filter_expression: str | None = None,
    scope_key: str | None = None,
    city_allowlist: set[str] | None = None,
    limit: int | None = None,
) -> dict[str, Any]:
    """Sync one resource with an optional bounded sample scope.

    ``filter_expression`` is an explicit provider-side equality/boolean filter.
    ``city_allowlist`` filters client-side when the provider rejects city
    filters. Both are still paginated by the timestamp+key cursor, so a sample
    export never touches the live incremental cursor.
    """
    if resource not in RESOURCE_FIELDS:
        raise ValueError(f"unsupported resource: {resource}")

    active = repo.source_active(session, f"proptx.source_active.{source_code}", False)
    if not repo.provider_allowed(session, "proptx", settings.proptx_base_url) or not active:
        raise RuntimeError(
            "PropTx sync is disabled; enable the controlled allowlist and source config first"
        )
    source = repo.ensure_source(
        session,
        code=source_code,
        provider="PropTx",
        region_code=region_code,
        active=active,
    )
    field_map = load_field_map(session)
    # Backfill/sample use their own cursor so the live incremental cursor is
    # untouched. An explicit scope_key always wins.
    if scope_key is None:
        scope_key = f"backfill:{region_code}" if backfill else region_code
    cursor = repo.get_cursor(
        session, source_id=source.id, resource=resource, scope_key=scope_key
    )
    has_backfill_cursor = backfill and bool(cursor and cursor.last_timestamp)
    last_timestamp = cursor.last_timestamp if cursor and cursor.last_timestamp else INITIAL_TIMESTAMP
    last_key = cursor.last_key if cursor and cursor.last_key else INITIAL_KEY

    stats: dict[str, Any] = {
        "resource": resource,
        "mode": "backfill" if backfill else "incremental",
        "filter": filter_expression,
        "city_allowlist": sorted(city_allowlist) if city_allowlist else None,
        "target_limit": limit,
        "scanned": 0,
        "matched": 0,
        "fetched": 0,
        "skipped_already_backfilled": 0,
        "written": 0,
        "skipped_unmapped": 0,
        "skipped_missing_key": 0,
        "skipped_reasons": [],
        "batches": 0,
        "last_timestamp": _timestamp(last_timestamp),
        "last_key": last_key,
    }
    normalized_cities = {city.strip().lower() for city in city_allowlist or set()}

    next_url: str | None = None
    params: dict[str, str] | None = _params(
        resource,
        last_timestamp,
        last_key,
        batch_size,
        filter_expression=filter_expression,
    )

    for _ in range(max_batches):
        try:
            payload = (
                client.collection(resource, params)
                if next_url is None
                else client.get_json(next_url)
            )
        except ProptxForbidden as exc:
            # A vendor agreement may include only some RESO feeds. Skipping one
            # resource must not abort the other resources in the same run.
            stats["skipped"] = "provider denied resource"
            stats["error_code"] = exc.code
            stats["error_message"] = exc.message[:200]
            return stats
        rows = payload.get("value", [])
        if not isinstance(rows, list) or not rows:
            break

        checkpoint_timestamp = last_timestamp
        checkpoint_key = last_key
        reached_cursor = False
        reached_limit = False
        for row in rows:
            if not isinstance(row, dict):
                continue
            row_timestamp = _row_timestamp(resource, row)
            row_key = _row_key(resource, row)
            newer = _is_newer(row_timestamp, row_key, last_timestamp, last_key)
            if backfill:
                # In backfill we keep walking past already-loaded records and
                # stop only when the provider feed ends or max_batches is hit.
                # A missing cursor means nothing has been backfilled yet.
                if has_backfill_cursor and newer:
                    stats["skipped_already_backfilled"] += 1
                    continue
            elif not newer:
                # Incremental: descending order means everything after this
                # row is already seen.
                reached_cursor = True
                break
            stats["scanned"] += 1
            if normalized_cities:
                city = str(row.get("City") or "").strip().lower()
                if city not in normalized_cities:
                    if row_timestamp is not None and row_key:
                        checkpoint_timestamp = row_timestamp
                        checkpoint_key = row_key
                    continue
            stats["matched"] += 1
            stats["fetched"] += 1
            _process_row(
                session,
                source=source,
                resource=resource,
                row=row,
                field_map=field_map,
                stats=stats,
                region_code=region_code,
            )
            if row_timestamp is not None and row_key:
                checkpoint_timestamp = row_timestamp
                checkpoint_key = row_key
            if limit is not None and stats["matched"] >= limit:
                reached_limit = True
                break

        repo.upsert_cursor(
            session,
            source_id=source.id,
            resource=resource,
            scope_key=scope_key,
            last_timestamp=checkpoint_timestamp,
            last_key=checkpoint_key,
            stats=stats,
        )
        session.commit()
        stats["batches"] += 1
        stats["last_timestamp"] = _timestamp(checkpoint_timestamp)
        stats["last_key"] = checkpoint_key

        if reached_cursor or reached_limit:
            break

        # AMP @odata.nextLink is followed verbatim; parameters are already
        # encoded in the link and must not be re-applied.
        next_url = payload.get("@odata.nextLink")
        params = None
        if not next_url:
            break

    return stats
