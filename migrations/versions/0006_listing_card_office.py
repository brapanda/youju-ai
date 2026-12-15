"""Backfill the listing-side display name even when Property has no ListOfficeKey."""
from alembic import op

revision = "0006_listing_card_office"
down_revision = "0005_listing_offices"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("""
        UPDATE listings l
        SET normalized_payload = jsonb_set(l.normalized_payload, '{detailSource}',
            coalesce(l.normalized_payload->'detailSource', '{}'::jsonb)
              || jsonb_build_object('ListOfficeName', r.payload->'ListOfficeName'))
        FROM provider_raw_records r
        WHERE r.resource_name = 'Property' AND r.listing_id = l.id
          AND r.source_id = l.source_id AND r.external_key = l.external_listing_id
          AND r.checksum_sha256 = l.normalized_payload->>'propertySnapshot'
          AND jsonb_typeof(r.payload->'ListOfficeName') = 'string'
          AND l.normalized_payload #> '{detailSource,ListOfficeName}' IS DISTINCT FROM r.payload->'ListOfficeName'
    """)


def downgrade() -> None:
    # Data only: previous versions ignore this normalized source field.
    pass
