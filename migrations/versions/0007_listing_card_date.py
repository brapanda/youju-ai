"""Copy the listing contract date from each listing's current AMP snapshot."""
from alembic import op

revision = "0007_listing_card_date"
down_revision = "0006_listing_card_office"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("""
        UPDATE listings l
        SET normalized_payload = jsonb_set(l.normalized_payload, '{detailSource}',
            coalesce(l.normalized_payload->'detailSource', '{}'::jsonb)
              || jsonb_build_object('ListingContractDate', r.payload->'ListingContractDate'))
        FROM provider_raw_records r
        WHERE r.resource_name = 'Property' AND r.listing_id = l.id
          AND r.source_id = l.source_id AND r.external_key = l.external_listing_id
          AND r.checksum_sha256 = l.normalized_payload->>'propertySnapshot'
          AND jsonb_typeof(r.payload->'ListingContractDate') = 'string'
          AND l.normalized_payload #> '{detailSource,ListingContractDate}'
              IS DISTINCT FROM r.payload->'ListingContractDate'
    """)


def downgrade() -> None:
    # Data-only backfill: older code ignores this key.
    pass
