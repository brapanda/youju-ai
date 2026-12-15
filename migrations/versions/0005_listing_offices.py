"""Link each listing to its current listing-side office, scoped by provider."""
from alembic import op

revision = "0005_listing_offices"
down_revision = "0004_property_facts"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("""
        ALTER TABLE listings ADD CONSTRAINT uq_listing_source_id UNIQUE (source_id, id);
        CREATE TABLE listing_offices (
            listing_id uuid PRIMARY KEY,
            source_id uuid NOT NULL,
            office_key text NOT NULL,
            office_name text,
            CONSTRAINT fk_listing_offices_listing FOREIGN KEY (source_id, listing_id)
                REFERENCES listings(source_id, id) ON DELETE CASCADE,
            CONSTRAINT fk_listing_offices_office FOREIGN KEY (source_id, office_key)
                REFERENCES reso_offices(source_id, office_key)
        );
        CREATE INDEX ix_listing_offices_source_key ON listing_offices (source_id, office_key);

        CREATE TEMP TABLE current_listing_offices ON COMMIT DROP AS
            SELECT l.id AS listing_id, l.source_id, btrim(r.payload->>'ListOfficeKey') AS office_key,
                   CASE WHEN jsonb_typeof(r.payload->'ListOfficeName') = 'string'
                        THEN nullif(btrim(r.payload->>'ListOfficeName'), '') END AS office_name
            FROM listings l JOIN provider_raw_records r ON
                r.source_id = l.source_id AND r.listing_id = l.id AND r.resource_name = 'Property'
                AND r.external_key = l.external_listing_id
                AND r.checksum_sha256 = l.normalized_payload->>'propertySnapshot'
            WHERE jsonb_typeof(r.payload->'ListOfficeKey') = 'string'
              AND btrim(r.payload->>'ListOfficeKey') <> '';
        INSERT INTO reso_offices (source_id, office_key)
            SELECT DISTINCT source_id, office_key FROM current_listing_offices
            ON CONFLICT (source_id, office_key) DO NOTHING;
        INSERT INTO listing_offices (listing_id, source_id, office_key, office_name)
            SELECT listing_id, source_id, office_key, office_name FROM current_listing_offices;
    """)


def downgrade() -> None:
    op.drop_table("listing_offices")
    op.drop_constraint("uq_listing_source_id", "listings", type_="unique")
