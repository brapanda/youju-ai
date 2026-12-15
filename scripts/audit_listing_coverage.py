"""Read-only coverage audit for the property data exposed by the API.

Prints counts only. Never prints raw payloads, provider URLs, tokens, or paths.
Run against a database with:
    ./deploy/run_python.sh scripts/audit_listing_coverage.py
"""
from __future__ import annotations

import sys
from pathlib import Path

from sqlalchemy import text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402

# Contract property fields and where the API reads them from.
PAYLOAD_FIELDS = [
    ("municipality", "municipalityId"),
    ("municipalityName", "municipalityName"),
    ("community", "communityId"),
    ("communityName", "communityName"),
    ("propertyType", "propertyTypeId"),
    ("category", "category"),
    ("garageSpaces", "garageSpaces"),
    ("parkingSpaces", "parkingSpaces"),
    ("description.zh", "descriptionZh"),
    ("description.en", "descriptionEn"),
    ("price.period", "pricePeriod"),
]

COLUMN_FIELDS = [
    "price",
    "address_line",
    "city",
    "bedrooms",
    "bathrooms",
    "latitude",
    "longitude",
    "property_type",
    "description",
    "source_url",
]


def _scalar(session, sql: str) -> int:
    return int(session.execute(text(sql)).scalar_one() or 0)


def main() -> int:
    with SessionLocal() as session:
        database = session.execute(text("SELECT current_database()")).scalar_one()
        total = _scalar(session, "SELECT count(*) FROM listings")
        print(f"database={database}")
        print(f"listings_total={total}")
        if total == 0:
            print("no rows; nothing to audit")
            return 0

        print(
            "listings_locked="
            f"{_scalar(session, 'SELECT count(*) FROM listings WHERE access_locked')}"
        )

        print("-- status / transaction / currency --")
        for column in ("status", "listing_type", "currency"):
            rows = session.execute(
                text(
                    f"SELECT coalesce({column}, '<null>'), count(*) "
                    f"FROM listings GROUP BY 1 ORDER BY 2 DESC"
                )
            ).all()
            for value, count in rows:
                print(f"{column}:{value}={count}")

        print("-- contract columns populated (non-null) --")
        for column in COLUMN_FIELDS:
            present = _scalar(
                session,
                f"SELECT count(*) FROM listings WHERE {column} IS NOT NULL",
            )
            print(f"{column}={present}/{total}")

        print("-- payload keys the API reads for exposed fields --")
        for label, key in PAYLOAD_FIELDS:
            present = _scalar(
                session,
                "SELECT count(*) FROM listings "
                f"WHERE normalized_payload ->> '{key}' IS NOT NULL",
            )
            print(f"{label}={present}/{total}")

        print("-- media / image links --")
        print(
            "property_media="
            f"{_scalar(session, 'SELECT count(*) FROM property_media')}"
        )
        print(
            "image_assets="
            f"{_scalar(session, 'SELECT count(*) FROM image_assets')}"
        )
        for column in ("origin", "status", "license_status"):
            rows = session.execute(
                text(
                    f"SELECT coalesce({column}, '<null>'), count(*) "
                    f"FROM image_assets GROUP BY 1 ORDER BY 2 DESC"
                )
            ).all()
            for value, count in rows:
                print(f"image_assets.{column}:{value}={count}")

        print("-- sources --")
        rows = session.execute(
            text(
                "SELECT code, coalesce(provider, '<null>'), active, count(*) "
                "FROM sources GROUP BY 1, 2, 3 ORDER BY 1"
            )
        ).all()
        for code, provider, active, count in rows:
            print(f"source:{code}|provider={provider}|active={active}|rows={count}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
