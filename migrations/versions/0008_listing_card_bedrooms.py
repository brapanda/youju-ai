"""Backfill card bedroom counts from the exact Property revision linked to each listing."""
from alembic import op

revision = "0008_listing_card_bedrooms"
down_revision = "0007_listing_card_date"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("""
        UPDATE listings l
        SET normalized_payload = jsonb_set(l.normalized_payload, '{detailSource}',
            coalesce(l.normalized_payload->'detailSource', '{}'::jsonb)
            || jsonb_build_object('BedroomsAboveGrade', r.payload->'BedroomsAboveGrade',
                                  'BedroomsBelowGrade', r.payload->'BedroomsBelowGrade'))
        FROM provider_raw_records r
        WHERE r.resource_name = 'Property' AND r.listing_id = l.id
          AND r.source_id = l.source_id AND r.external_key = l.external_listing_id
          AND r.checksum_sha256 = l.normalized_payload->>'propertySnapshot'
          AND (l.normalized_payload #>> '{detailSource,BedroomsAboveGrade}'
                 IS DISTINCT FROM r.payload->>'BedroomsAboveGrade'
            OR l.normalized_payload #>> '{detailSource,BedroomsBelowGrade}'
                 IS DISTINCT FROM r.payload->>'BedroomsBelowGrade')
    """)


def downgrade() -> None:
    # Older clients ignore these two cached source values.
    pass
