"""Read-only counts after a PropTx sync. Prints no token or raw payloads."""
from __future__ import annotations

import sys
from pathlib import Path

from sqlalchemy import text

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import ProviderSyncCursor  # noqa: E402

TABLES = [
    "sources",
    "listings",
    "provider_raw_records",
    "property_media",
    "property_rooms",
    "property_open_houses",
    "property_history",
    "reso_members",
    "reso_offices",
    "reso_lookups",
    "reso_queue",
    "provider_sync_cursors",
]


def main() -> int:
    with SessionLocal() as session:
        for table in TABLES:
            count = session.execute(text(f"SELECT count(*) FROM {table}")).scalar_one()
            print(f"{table}={count}")
        cursors = (
            session.query(ProviderSyncCursor)
            .order_by(ProviderSyncCursor.resource_name)
            .all()
        )
        for cursor in cursors:
            print(
                f"cursor:{cursor.resource_name}:{cursor.scope_key}="
                f"{cursor.last_timestamp.isoformat() if cursor.last_timestamp else None}|"
                f"{cursor.last_key}"
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
