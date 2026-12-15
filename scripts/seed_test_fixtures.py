"""Seed only an isolated *_test database with explicitly test-only fixtures.

This script refuses to run unless APP_ENV=test, TEST_FIXTURES_ENABLED=true,
the database name ends in _test, and no PropTx credential is present. It never
calls the provider and never writes a token. Metadata/Lookup JSON files are
schema/dictionary values, not listing payloads or secrets.

Any sample listings are synthetic, are marked ``test-only-fixture`` in their
payload, and can never be used as a production fallback.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import uuid
from datetime import datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo
from decimal import Decimal
from pathlib import Path
from typing import Any

from geoalchemy2.elements import WKTElement
from sqlalchemy import select, text
from sqlalchemy.orm import Session

ROOT = Path(__file__).resolve().parent.parent
import sys  # noqa: E402

sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402
from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import (  # noqa: E402
    ImageAsset,
    Listing,
    ListingPoint,
    ListingRestricted,
    ModuleConfig,
    PropertyMedia,
)
from app.repositories import proptx_repository as proptx  # noqa: E402
from app.services.proptx_mapping import load_field_map, map_property  # noqa: E402
from scripts.agent_fixture_properties import properties  # noqa: E402

DEFAULT_METADATA = Path("/tmp/opencode/proptx_metadata.json")
DEFAULT_LOOKUPS = Path("/tmp/opencode/proptx_lookups.json")
TEST_SOURCE_CODE = "proptx-test-fixtures"
REGION_CODE = "ON"
FIXTURE_MARKER = "test-only-fixture"

PUBLIC_EXTERNAL_ID = "TEST-FIXTURE-PUBLIC-001"
LOCKED_EXTERNAL_ID = "TEST-FIXTURE-LOCKED-001"
_FIXTURE_NAMESPACE = uuid.UUID("6b1c6c2e-9d0b-5c7a-8f1e-2a3b4c5d6e7f")


def require_test_database(session: Session | None = None) -> None:
    settings = get_settings()
    if not settings.is_test_database or not settings.test_fixtures_allowed:
        raise SystemExit(
            "refusing to seed: APP_ENV=test, TEST_FIXTURES_ENABLED=true, "
            "a *_test database, and no PropTx credential are required"
        )
    if session is not None:
        current = session.execute(text("SELECT current_database()")).scalar_one()
        if current != settings.database_name or not str(current).endswith("_test"):
            raise SystemExit(
                f"refusing to seed: connected database {current!r} is not the isolated test database"
            )


_TEST_IMAGE_BYTES = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8"
    "/x8AAusB9Wl2ZQAAAABJRU5ErkJggg=="
)


def require_test_image_root() -> Path:
    settings = get_settings()
    root = Path(settings.image_storage_root).expanduser().resolve()
    if "test" not in str(root).lower():
        raise SystemExit(
            "refusing to write test images: IMAGE_STORAGE_ROOT must "
            "contain 'test' and must not point at production/legacy storage"
        )
    return root


def _write_test_image(asset: ImageAsset, root: Path) -> None:
    path = Path(asset.file_path)
    try:
        path.relative_to(root)
    except ValueError:
        raise SystemExit(f"refusing to write outside test image root: {path}") from None
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        data = path.read_bytes()
        if data != _TEST_IMAGE_BYTES:
            raise SystemExit(f"refusing to overwrite non-fixture image: {path}")
    else:
        path.write_bytes(_TEST_IMAGE_BYTES)
        os.chmod(path, 0o644)

    asset.checksum_sha256 = hashlib.sha256(_TEST_IMAGE_BYTES).hexdigest()
    asset.file_size = len(_TEST_IMAGE_BYTES)
    asset.width = 1
    asset.height = 1
    asset.fetched_at = datetime.now(timezone.utc)

    sudo_uid = os.getenv("SUDO_UID")
    sudo_gid = os.getenv("SUDO_GID")
    if sudo_uid and sudo_gid:
        os.chown(path, int(sudo_uid), int(sudo_gid))


def load_json(path: Path, label: str) -> dict[str, Any]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"{label} not found: {path}") from None
    except json.JSONDecodeError as exc:
        raise SystemExit(f"{label} is not valid JSON: {path}: {exc}") from None
    if not isinstance(payload, dict):
        raise SystemExit(f"{label} has an unexpected shape: {path}")
    return payload


def namespace_from_metadata(metadata: dict[str, Any]) -> dict[str, Any]:
    for value in metadata.values():
        if isinstance(value, dict) and any(
            isinstance(definition, dict) and definition.get("$Kind") == "EntityType"
            for definition in value.values()
        ):
            return value
    raise SystemExit("no OData namespace with EntityType definitions found in metadata")


def upsert_module_config(session: Session, *, key: str, config: dict[str, Any]) -> None:
    row = session.get(ModuleConfig, key)
    if row is None:
        session.add(ModuleConfig(key=key, config=config, enabled=True))
        return
    row.config = config
    row.enabled = True


def _fixture_values(*, locked: bool) -> dict[str, Any]:
    common: dict[str, Any] = {
        "listing_type": "sale",
        "property_type": "Detached",
        "status": "active",
        "address_line": "1 Test Fixture Lane",
        "city": "Toronto",
        "postal_code": "M5V 1A1",
        "price": Decimal("750000.00"),
        "currency": "CAD",
        "bedrooms": 3,
        "bathrooms": Decimal("2.00"),
        "square_feet": 1500,
        "lot_size": None,
        "year_built": 2000,
        "latitude": Decimal("43.6532000"),
        "longitude": Decimal("-79.3832000"),
        "source_url": None,
        "access_locked": locked,
        "first_seen_at": None,
        "last_seen_at": None,
    }
    if locked:
        payload = {
            "fixture": FIXTURE_MARKER,
            "note": "Synthetic locked-listing fixture. Not a real listing.",
        }
    else:
        payload = {
            "fixture": FIXTURE_MARKER,
            "note": "Synthetic public-listing fixture. Not a real listing.",
            "subtype": "Detached",
            "propertyTypeId": "pt-detached",
            "propertyTypeLabel": "Detached",
            "category": "Freehold",
            "municipalityId": "test-municipality-toronto",
            "municipalityName": "Toronto",
            "communityId": "test-community-downtown",
            "communityName": "Downtown",
            "descriptionZh": "仅用于接口联调的测试房源，不是真实房源。",
            "descriptionEn": "Test fixture for API integration only; not a real listing.",
            "garageSpaces": 1,
            "parkingSpaces": 1,
            "sourceStatus": "Active",
        }
    common["normalized_payload"] = payload
    common["raw_payload"] = {
        "fixture": FIXTURE_MARKER,
        "note": "Synthetic fixture payload; no provider data is stored here.",
    }
    # first_seen_at/last_seen_at have server defaults; do not override them.
    common.pop("first_seen_at")
    common.pop("last_seen_at")
    return common


def upsert_fixture_listing(
    session: Session, *, source: Any, external_id: str, fixture_key: str, locked: bool,
    values: dict[str, Any] | None = None,
) -> Listing:
    if values is None:
        values = _fixture_values(locked=locked)
    existing = session.scalar(
        select(Listing).where(
            Listing.source_id == source.id,
            Listing.region_code == REGION_CODE,
            Listing.external_listing_id == external_id,
        )
    )
    if existing is not None:
        if existing.normalized_payload.get("fixture") != FIXTURE_MARKER:
            raise SystemExit(
                f"refusing to overwrite non-fixture listing {external_id!r}"
            )
        listing = existing
        for key, value in values.items():
            setattr(listing, key, value)
    else:
        listing = Listing(
            id=uuid.uuid5(_FIXTURE_NAMESPACE, fixture_key),
            house_id=uuid.uuid5(_FIXTURE_NAMESPACE, f"house:{fixture_key}"),
            source_id=source.id,
            region_code=REGION_CODE,
            country=source.country,
            province_state=source.province_state,
            external_listing_id=external_id,
            **values,
        )
        session.add(listing)
    session.flush()
    return listing


def upsert_point(session: Session, listing: Listing) -> None:
    longitude = listing.longitude
    latitude = listing.latitude
    if longitude is None or latitude is None:
        return
    geom = WKTElement(
        f"SRID=4326;POINT({float(longitude)} {float(latitude)})", extended=True
    )
    point = session.get(ListingPoint, listing.id)
    if point is None:
        session.add(ListingPoint(listing_id=listing.id, geom=geom))
    else:
        point.geom = geom


def seed_dictionary(session: Session, source: Any, *, metadata_path: Path, lookups_path: Path) -> tuple[int, int]:
    metadata = load_json(metadata_path, "metadata JSON")
    lookups = load_json(lookups_path, "lookup JSON")
    field_count = proptx.upsert_field_metadata(
        session, source_id=source.id, namespace=namespace_from_metadata(metadata)
    )
    lookup_rows = [row for row in lookups.get("value", []) if isinstance(row, dict)]
    for row in lookup_rows:
        proptx.upsert_lookup(session, source_id=source.id, row=row)
    return field_count, len(lookup_rows)


def _seed_test_media(
    session: Session,
    source: Any,
    listing: Listing,
    *,
    media_key: str,
    order: int,
) -> int:
    # No MediaURL is supplied: this is a locally generated test-only file, not
    # an AMP download. The API still returns photos=[] because the licence gate
    # is deliberately closed.
    media = proptx.upsert_media(
        session,
        source_id=source.id,
        listing=listing,
        row={
            "MediaKey": media_key,
            "ResourceRecordKey": listing.external_listing_id,
            "MediaURL": None,
            "MediaType": "image/png",
            "MediaStatus": "Active",
            "MediaModificationTimestamp": None,
            "Order": order,
            "ImageWidth": 1,
            "ImageHeight": 1,
            "Permission": None,
            "ImageOf": None,
            "ResourceName": "Property",
            "PreferredPhotoYN": order == 0,
        },
    )
    if media is None:
        return 0
    asset = proptx.ensure_image_asset(
        session,
        source_code=source.code,
        listing=listing,
        media=media,
        origin=FIXTURE_MARKER,
        status=FIXTURE_MARKER,
        license_status=FIXTURE_MARKER,
    )
    _write_test_image(asset, require_test_image_root())
    return 1


def seed_listings(session: Session, source: Any) -> tuple[int, int, int]:
    public = upsert_fixture_listing(
        session,
        source=source,
        external_id=PUBLIC_EXTERNAL_ID,
        fixture_key="public",
        locked=False,
    )
    locked = upsert_fixture_listing(
        session,
        source=source,
        external_id=LOCKED_EXTERNAL_ID,
        fixture_key="locked",
        locked=True,
    )
    for listing in (public, locked):
        upsert_point(session, listing)

    image_count = 0
    image_count += _seed_test_media(
        session,
        source,
        public,
        media_key="TEST-FIXTURE-MEDIA-001",
        order=0,
    )
    image_count += _seed_test_media(
        session,
        source,
        public,
        media_key="TEST-FIXTURE-MEDIA-002",
        order=1,
    )
    image_count += _seed_test_media(
        session,
        source,
        locked,
        media_key="TEST-FIXTURE-MEDIA-LOCKED-001",
        order=0,
    )

    restricted = session.get(ListingRestricted, locked.id)
    restricted_payload = {
        "fixture": FIXTURE_MARKER,
        "note": "Synthetic sensitive fields; never serialized by public endpoints.",
    }
    if restricted is None:
        session.add(
            ListingRestricted(
                listing_id=locked.id,
                sensitive_fields=restricted_payload,
                secure_image_refs=[],
            )
        )
    elif restricted.sensitive_fields.get("fixture") == FIXTURE_MARKER:
        restricted.sensitive_fields = restricted_payload
        restricted.secure_image_refs = []
    else:
        raise SystemExit("refusing to overwrite non-fixture restricted fields")

    return 2, 1, image_count


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--metadata", type=Path, default=DEFAULT_METADATA)
    parser.add_argument("--lookups", type=Path, default=DEFAULT_LOOKUPS)
    parser.add_argument("--skip-dictionary", action="store_true")
    parser.add_argument("--skip-listings", action="store_true")
    parser.add_argument("--agent-catalog", action="store_true",
                        help="Add synthetic AMP Property records for Agent search and nearby comparisons")
    args = parser.parse_args()
    if args.agent_catalog and args.skip_listings:
        parser.error("--agent-catalog requires listings")

    require_test_database()

    field_count = 0
    lookup_count = 0
    listing_count = 0
    locked_count = 0
    image_count = 0

    with SessionLocal() as session:
        require_test_database(session)
        source = proptx.ensure_source(
            session,
            code=TEST_SOURCE_CODE,
            provider="PropTx test fixtures",
            region_code=REGION_CODE,
            active=True,
        )
        source.license_info = {"status": FIXTURE_MARKER}
        source.active = True

        if not args.skip_dictionary:
            field_count, lookup_count = seed_dictionary(
                session,
                source,
                metadata_path=args.metadata,
                lookups_path=args.lookups,
            )

        if not args.skip_listings:
            listing_count, locked_count, image_count = seed_listings(session, source)
        if args.agent_catalog:
            field_map = load_field_map(session)
            zone = ZoneInfo("America/Toronto")
            today = datetime.now(zone).date()
            for record in properties():
                mapped = map_property(record, field_map)
                if mapped.skipped_reason:
                    raise ValueError(mapped.skipped_reason)
                values = mapped.values
                external_id = values.pop("external_listing_id")
                # Explicit terms of these fictional leases. LeaseTerm on live AMP
                # rows is a contract duration, not evidence of monthly pricing.
                if external_id in {"TEST-AGENT-119", "TEST-AGENT-120", "TEST-AGENT-219", "TEST-AGENT-220"}:
                    mapped.payload["pricePeriod"] = "month"
                values.update(property_type=mapped.payload["subtype"],
                              normalized_payload={**mapped.payload, "fixture": FIXTURE_MARKER})
                listing = upsert_fixture_listing(
                    session, source=source, external_id=external_id, fixture_key=external_id,
                    locked=values["access_locked"], values=values,
                )
                upsert_point(session, listing)
                if external_id.startswith("TEST-MAP-"):
                    slot = int(external_id.split("-")[-1]) % 8
                    # Cover today, tomorrow, seven-day edge, a later date, past,
                    # cancelled, broker-only, and no event. Stable ID on reseed.
                    if slot != 7:
                        day = today + timedelta(days=(0, 1, 6, 8, -1, 1, 1)[slot])
                        start = datetime.combine(day, time(13), zone)
                        end = datetime.combine(day + timedelta(days=1), time.min, zone) if slot == 0 else start + timedelta(hours=2)
                        proptx.upsert_open_house(session, source_id=source.id, listing=listing, row={
                            "OpenHouseKey": f"{external_id}-OH", "OpenHouseDate": day.isoformat(),
                            "OpenHouseStartTime": start.isoformat(), "OpenHouseEndTime": end.isoformat(),
                            "OpenHouseStatus": "Canceled" if slot == 5 else "Active",
                            "OpenHouseType": "Broker" if slot == 6 else "Public",
                        })
                proptx.upsert_raw_record(session, source_id=source.id, resource="Property",
                                         external_key=external_id, payload=record, listing_id=listing.id)
                listing_count += 1
                locked_count += int(listing.access_locked)

        # Explicitly mark the provider disabled in the test database. No
        # allowlist row is created, so the live sync gate stays closed.
        upsert_module_config(
            session,
            key="proptx.source_active.proptx-on",
            config={"value": False, "fixture": FIXTURE_MARKER},
        )
        upsert_module_config(
            session,
            key="test.fixtures.seeded",
            config={"value": True, "fixture": FIXTURE_MARKER},
        )
        session.commit()

    print(f"fixture_marker={FIXTURE_MARKER}")
    print(f"metadata_fields={field_count}")
    print(f"lookup_values={lookup_count}")
    print(f"listings={listing_count}")
    print(f"locked_listings={locked_count}")
    print(f"test_image_assets={image_count}")
    print(f"image_storage_root={get_settings().image_storage_root}")
    print("provider_sync=disabled")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
