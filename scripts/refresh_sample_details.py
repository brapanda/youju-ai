"""Refresh complete authorized Property and Lookup snapshots in the existing test sample."""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from scripts.download_sample_batch import (
    DEFAULT_TARGET_ENV, DEFAULT_TOKEN_ENV, REGION_CODE, SOURCE_CODE,
    _chunks, _configure_environment, _odata_text,
)

def collection_rows(client, resource, params):
    page = client.collection(resource, params)
    visited = set()
    while True:
        rows = page.get("value")
        if not isinstance(rows, list):
            raise ValueError(f"{resource}: invalid collection")
        yield from rows
        link = page.get("@odata.nextLink")
        if not link:
            return
        if link in visited:
            raise ValueError(f"{resource}: repeated page")
        visited.add(link)
        page = client.get_json(link)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--rooms-only", action="store_true", help="only refresh PropertyRooms")
    args = parser.parse_args()
    _configure_environment(Path(DEFAULT_TARGET_ENV), Path(DEFAULT_TOKEN_ENV), "")

    from sqlalchemy import func, select

    from app.core.config import get_settings
    from app.core.db import SessionLocal
    from app.models.domain import Listing, Source
    from app.repositories import proptx_repository as repo
    from app.services.proptx_client import ProptxClient, ProptxError
    from app.services.proptx_mapping import load_field_map, map_property
    from app.services.proptx_adapter import RESOURCE_FIELDS

    settings = get_settings()
    if settings.app_env != "test" or settings.database_name != "youju_ai_test":
        raise SystemExit("detail refresh requires youju_ai_test")
    with SessionLocal() as session:
        if not (repo.provider_allowed(session, "proptx", settings.proptx_base_url)
                and repo.source_active(session, f"proptx.source_active.{SOURCE_CODE}", False)):
            raise SystemExit("sample source is not enabled")
        source = session.scalar(select(Source).where(Source.code == SOURCE_CODE, Source.active.is_(True)))
        if source is None:
            raise SystemExit("sample source not found")
        scope = (
            Listing.source_id == source.id,
            Listing.region_code == REGION_CODE,
            func.lower(Listing.city).in_(["markham", "toronto"]),
        )
        keys = session.scalars(select(Listing.external_listing_id).where(*scope)
                               .order_by(Listing.external_listing_id)).all()
        print(f"existing_sample={len(keys)}", flush=True)
        if not keys:
            raise SystemExit("no sample listings to refresh")
        client = ProptxClient()
        if args.rooms_only:
            written = 0
            for chunk in _chunks(list(keys), 20):
                listings = {
                    listing.external_listing_id: listing for listing in session.scalars(
                        select(Listing).where(*scope, Listing.external_listing_id.in_(chunk))
                    )
                }
                params = {
                    "$filter": " or ".join(f"ListingKey eq '{_odata_text(k)}'" for k in chunk),
                    "$select": ",".join(RESOURCE_FIELDS["PropertyRooms"]),
                    "$orderby": "ListingKey,RoomKey",
                }
                for record in collection_rows(client, "PropertyRooms", params):
                    listing = listings.get(record.get("ListingKey"))
                    if listing is None or not record.get("RoomKey"):
                        raise SystemExit("unexpected PropertyRooms identity; batch not committed")
                    repo.upsert_raw_record(session, source_id=source.id, resource="PropertyRooms",
                                           external_key=record["RoomKey"], listing_id=listing.id,
                                           payload=record)
                    repo.upsert_room(session, source_id=source.id, listing=listing, row=record)
                    written += 1
                session.commit()
            print(f"PropertyRooms fetched={written} sample_listings={len(keys)}")
            return 0
        field_map = load_field_map(session)
        namespace = client.metadata()["us.ampre.webapi"]
        if not namespace.get("Property") or not namespace.get("Lookup"):
            raise SystemExit("incomplete provider metadata")
        repo.upsert_field_metadata(session, source_id=source.id, namespace=namespace)
        lookups = 0
        for record in collection_rows(client, "Lookup", {}):
            if not record.get("LookupKey"):
                raise SystemExit("lookup row without provider key")
            repo.upsert_raw_record(session, source_id=source.id, resource="Lookup",
                                   external_key=record["LookupKey"], payload=record)
            repo.upsert_lookup(session, source_id=source.id, row=record)
            lookups += 1
        if not lookups:
            raise SystemExit("empty Lookup response")
        session.commit()
        print(f"lookup_rows_fetched={lookups}", flush=True)
        refreshed = 0
        skipped = 0
        for chunk in _chunks(list(keys), 20):
            params = {
                "$filter": " or ".join(f"ListingKey eq '{_odata_text(k)}'" for k in chunk),
                "$top": str(len(chunk)),
            }
            try:
                source_rows = {}
                for record in collection_rows(client, "Property", params):
                    key = record.get("ListingKey")
                    if key not in chunk:
                        raise SystemExit("provider returned an unexpected listing key")
                    source_rows[key] = record
            except ProptxError as exc:
                print(f"detail refresh stopped: {type(exc).__name__}; refreshed={refreshed}")
                return 1
            listings = session.scalars(select(Listing).where(
                *scope, Listing.external_listing_id.in_(source_rows)
            ).with_for_update())
            for listing in listings:
                record = source_rows[listing.external_listing_id]
                raw = repo.upsert_raw_record(session, source_id=source.id, resource="Property",
                                             external_key=listing.external_listing_id,
                                             listing_id=listing.id, payload=record)
                mapped = map_property(record, field_map)
                changed = mapped.values.get("last_seen_at")
                if mapped.skipped_reason or not changed or (listing.last_seen_at and changed < listing.last_seen_at):
                    skipped += 1
                    continue
                payload = {**(listing.normalized_payload or {}), **mapped.payload,
                           "propertySnapshot": raw.checksum_sha256}
                repo.upsert_listing(session, source=source, region_code=REGION_CODE,
                                    values=mapped.values, payload=payload, property_record=record)
                refreshed += 1
            session.commit()
        missing = len(keys) - refreshed - skipped
        print(f"property_rows_refreshed={refreshed} unmatched={missing} stale_or_unmapped={skipped}")
        return 0 if refreshed == len(keys) else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        # API/SQL errors may contain raw fields. Only report the exception class.
        raise SystemExit(f"sample refresh failed: {type(exc).__name__}") from None
