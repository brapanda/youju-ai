"""Read-only verification of the isolated test database. Prints no secrets."""
from __future__ import annotations

import sys
from pathlib import Path

from sqlalchemy import func, select, text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402
from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import (  # noqa: E402
    ImageAsset,
    Listing,
    ModuleConfig,
    ProviderAllowlist,
    ResoFieldMetadata,
    ResoLookup,
    Source,
)
from scripts.seed_test_fixtures import (  # noqa: E402
    FIXTURE_MARKER,
    TEST_SOURCE_CODE,
    require_test_database,
)


def main() -> int:
    settings = get_settings()
    require_test_database()

    with SessionLocal() as session:
        require_test_database(session)
        current = session.execute(text("SELECT current_database()")).scalar_one()
        source = session.scalar(select(Source).where(Source.code == TEST_SOURCE_CODE))
        if source is None:
            print("fixture_source=missing")
            return 1

        fields = session.scalar(
            select(func.count())
            .select_from(ResoFieldMetadata)
            .where(ResoFieldMetadata.source_id == source.id)
        )
        lookups = session.scalar(
            select(func.count())
            .select_from(ResoLookup)
            .where(ResoLookup.source_id == source.id)
        )
        listings = session.scalar(
            select(func.count())
            .select_from(Listing)
            .where(Listing.source_id == source.id)
        )
        locked = session.scalar(
            select(func.count())
            .select_from(Listing)
            .where(
                Listing.source_id == source.id,
                Listing.access_locked.is_(True),
            )
        )
        marked = session.scalar(
            select(func.count())
            .select_from(Listing)
            .where(
                Listing.source_id == source.id,
                Listing.normalized_payload.op("->>")("fixture") == FIXTURE_MARKER,
            )
        )
        active_providers = session.scalar(
            select(func.count())
            .select_from(ProviderAllowlist)
            .where(ProviderAllowlist.active.is_(True))
        )
        image_assets = session.scalars(
            select(ImageAsset).where(
                ImageAsset.source == TEST_SOURCE_CODE,
                ImageAsset.origin == FIXTURE_MARKER,
                ImageAsset.status == FIXTURE_MARKER,
            )
        ).all()
        image_files = sum(1 for asset in image_assets if Path(asset.file_path).is_file())
        sync_config = session.get(ModuleConfig, "proptx.source_active.proptx-on")
        sample_listings = session.scalar(
            select(func.count())
            .select_from(Listing)
            .join(Source, Listing.source_id == Source.id)
            .where(Source.code == "proptx-on")
        )
    sample_enabled = bool(sample_listings)

    print(f"database={current}")
    print(f"app_env={settings.app_env}")
    print(f"test_fixtures_enabled={settings.test_fixtures_enabled}")
    print(f"proptx_credential_present={bool(settings.proptx_api_key)}")
    print(f"fixture_source={TEST_SOURCE_CODE}")
    print(f"metadata_fields={fields}")
    print(f"lookup_values={lookups}")
    print(f"fixture_listings={listings}")
    print(f"locked_fixture_listings={locked}")
    print(f"marked_fixture_listings={marked}")
    print(f"test_image_assets={len(image_assets)}")
    print(f"test_image_files={image_files}")
    print(f"image_storage_root={settings.image_storage_root}")
    print(f"active_provider_allowlist_rows={active_providers}")
    print(f"sample_listings={sample_listings}")
    print(
        "provider_sync_config="
        f"{'enabled' if sync_config and sync_config.enabled and sync_config.config.get('value') else 'disabled'}"
    )

    provider_enabled = bool(
        sync_config and sync_config.enabled and sync_config.config.get("value")
    )
    ok = (
        fields
        and fields > 0
        and lookups
        and lookups > 0
        and listings == marked == 2
        and locked == 1
        and len(image_assets) == 3
        and image_files == 3
        and bool(settings.proptx_api_key) is False
        # A deliberate sample export may enable the provider gate inside the
        # isolated test DB. Without sample rows the baseline must stay closed.
        and (sample_enabled or (active_providers == 0 and not provider_enabled))
    )
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
