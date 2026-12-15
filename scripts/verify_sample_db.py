"""Read-only verification of the Markham/Toronto sample in the test DB.

Prints counters only. Never prints provider URLs, tokens, or listing payloads.
Run with:
    ./deploy/run_python_test.sh scripts/verify_sample_db.py
"""
from __future__ import annotations

import sys
from pathlib import Path

from sqlalchemy import func, select, text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import ImageAsset, Listing, PropertyMedia, Source  # noqa: E402
from scripts.seed_test_fixtures import require_test_database  # noqa: E402

SOURCE_CODE = "proptx-on"
CITIES = ("markham", "toronto")


def main() -> int:
    require_test_database()
    with SessionLocal() as session:
        require_test_database(session)
        current = session.execute(text("SELECT current_database()")).scalar_one()
        source = session.scalar(select(Source).where(Source.code == SOURCE_CODE))
        if source is None:
            print("sample_source=missing")
            return 1

        city_filter = func.lower(Listing.city).in_(CITIES)
        listings = session.scalar(
            select(func.count())
            .select_from(Listing)
            .where(Listing.source_id == source.id, city_filter)
        )
        media = session.scalar(
            select(func.count())
            .select_from(PropertyMedia)
            .join(Listing, PropertyMedia.listing_id == Listing.id)
            .where(Listing.source_id == source.id, city_filter)
        )
        assets = session.scalar(
            select(func.count())
            .select_from(ImageAsset)
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(ImageAsset.source == SOURCE_CODE, city_filter)
        )
        downloaded = session.scalars(
            select(ImageAsset)
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(
                ImageAsset.source == SOURCE_CODE,
                ImageAsset.status == "downloaded",
                city_filter,
            )
        ).all()
        files_ok = sum(1 for asset in downloaded if Path(asset.file_path).is_file())
        total_bytes = sum(int(asset.file_size or 0) for asset in downloaded)

        print(f"database={current}")
        print(f"source={SOURCE_CODE}")
        print(f"sample_listings={listings}")
        print(f"sample_media={media}")
        print(f"sample_image_assets={assets}")
        print(f"sample_images_downloaded={len(downloaded)}")
        print(f"sample_image_files_present={files_ok}")
        print(f"sample_image_bytes={total_bytes}")

        for city in ("Markham", "Toronto"):
            count = session.scalar(
                select(func.count())
                .select_from(Listing)
                .where(
                    Listing.source_id == source.id,
                    func.lower(Listing.city) == city.lower(),
                )
            )
            print(f"listings_{city.lower()}={count}")

        status_rows = session.execute(
            select(Listing.status, func.count())
            .where(Listing.source_id == source.id, city_filter)
            .group_by(Listing.status)
            .order_by(func.count().desc())
            .limit(20)
        ).all()
        print(
            "statuses="
            + ",".join(f"{status}:{count}" for status, count in status_rows)
        )
        asset_rows = session.execute(
            select(ImageAsset.status, func.count())
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(ImageAsset.source == SOURCE_CODE, city_filter)
            .group_by(ImageAsset.status)
            .order_by(func.count().desc())
        ).all()
        print(
            "image_statuses="
            + ",".join(f"{status}:{count}" for status, count in asset_rows)
        )
        license_rows = session.execute(
            select(ImageAsset.license_status, func.count())
            .join(Listing, ImageAsset.listing_id == Listing.id)
            .where(ImageAsset.source == SOURCE_CODE, city_filter)
            .group_by(ImageAsset.license_status)
        ).all()
        print(
            "image_license_statuses="
            + ",".join(f"{status}:{count}" for status, count in license_rows)
        )

        ok = bool(listings) and len(downloaded) > 0 and files_ok == len(downloaded)
        return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
