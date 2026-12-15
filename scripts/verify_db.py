"""Read-only verification of the new database. Prints no credentials."""
from __future__ import annotations

from sqlalchemy import text

from app.core.db import engine

EXPECTED = {
    "alembic_version",
    "sources",
    "listings",
    "listing_restricted",
    "listing_points",
    "listing_events",
    "boundaries",
    "image_assets",
    "image_jobs",
    "sync_runs",
    "credit_accounts",
    "credit_ledger",
    "credit_rates",
    "favorites",
    "conversations",
    "conversation_messages",
    "subscriptions",
    "subscription_matches",
    "push_events",
    "news_articles",
    "ai_analysis_versions",
    "ai_analysis_cache",
    "module_configs",
    "provider_allowlist",
    "provider_sync_cursors",
    "reso_field_metadata",
    "provider_raw_records",
    "property_media",
    "property_rooms",
    "property_open_houses",
    "property_history",
    "reso_members",
    "reso_offices",
    "reso_lookups",
    "reso_queue",
}


def main() -> int:
    with engine.connect() as conn:
        postgis = conn.execute(
            text("SELECT extversion FROM pg_extension WHERE extname = 'postgis'")
        ).scalar_one_or_none()
        tables = {
            row[0]
            for row in conn.execute(
                text(
                    "SELECT table_name FROM information_schema.tables "
                    "WHERE table_schema = 'public' AND table_type = 'BASE TABLE'"
                )
            )
        }
        revision = conn.execute(text("SELECT version_num FROM alembic_version")).scalar_one()

    missing = sorted(EXPECTED - tables)
    print(f"alembic_revision={revision}")
    print(f"postgis_version={postgis}")
    print(f"table_count={len(tables)}")
    print(f"missing_tables={missing}")
    return 0 if postgis and not missing else 1


if __name__ == "__main__":
    raise SystemExit(main())
