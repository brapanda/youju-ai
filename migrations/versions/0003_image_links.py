"""Add explicit image-link metadata to image_assets.

Revision ID: 0003_image_links
Revises: 0002_proptx_resources

Additive only. Existing legacy files and paths are not moved or rewritten.
"""
from __future__ import annotations

from alembic import op

revision = "0003_image_links"
down_revision = "0002_proptx_resources"
branch_labels = None
depends_on = None


UP = """
ALTER TABLE image_assets
    ADD COLUMN IF NOT EXISTS listing_id uuid REFERENCES listings(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS property_media_id uuid REFERENCES property_media(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS media_key text,
    ADD COLUMN IF NOT EXISTS origin varchar(24) NOT NULL DEFAULT 'legacy',
    ADD COLUMN IF NOT EXISTS storage_root text,
    ADD COLUMN IF NOT EXISTS relative_path text,
    ADD COLUMN IF NOT EXISTS source_url text,
    ADD COLUMN IF NOT EXISTS extension varchar(16),
    ADD COLUMN IF NOT EXISTS license_status varchar(24) NOT NULL DEFAULT 'pending-review';

CREATE INDEX IF NOT EXISTS ix_image_assets_listing_order
    ON image_assets (listing_id, sort_order);
CREATE INDEX IF NOT EXISTS ix_image_assets_origin_status
    ON image_assets (origin, status);
CREATE UNIQUE INDEX IF NOT EXISTS uq_image_asset_media_key
    ON image_assets (source, region, listing_key, media_key)
    WHERE media_key IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_image_asset_relative_path
    ON image_assets (source, storage_root, relative_path)
    WHERE relative_path IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_image_asset_property_media
    ON image_assets (property_media_id)
    WHERE property_media_id IS NOT NULL;
"""

DOWN = """
DROP INDEX IF EXISTS uq_image_asset_property_media;
DROP INDEX IF EXISTS uq_image_asset_relative_path;
DROP INDEX IF EXISTS uq_image_asset_media_key;
DROP INDEX IF EXISTS ix_image_assets_origin_status;
DROP INDEX IF EXISTS ix_image_assets_listing_order;
ALTER TABLE image_assets
    DROP COLUMN IF EXISTS license_status,
    DROP COLUMN IF EXISTS extension,
    DROP COLUMN IF EXISTS source_url,
    DROP COLUMN IF EXISTS relative_path,
    DROP COLUMN IF EXISTS storage_root,
    DROP COLUMN IF EXISTS origin,
    DROP COLUMN IF EXISTS media_key,
    DROP COLUMN IF EXISTS property_media_id,
    DROP COLUMN IF EXISTS listing_id;
"""


def upgrade() -> None:
    op.execute(UP)


def downgrade() -> None:
    op.execute(DOWN)
