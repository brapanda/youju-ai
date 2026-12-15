"""Normalized AMP/PropTx RESO resource tables.

Revision ID: 0002_proptx_resources
Revises: 0001_initial

Additive only. It does not drop or rewrite any existing table. The two JSONB
columns on listings are left untouched until an explicit, backed-up cleanup is
approved; new ingestion writes raw RESO records to provider_raw_records and
typed sub-resources to their own tables.
"""
from __future__ import annotations

from alembic import op

revision = "0002_proptx_resources"
down_revision = "0001_initial"
branch_labels = None
depends_on = None


UP = """
CREATE TABLE provider_sync_cursors (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    resource_name varchar(80) NOT NULL,
    scope_key text NOT NULL DEFAULT '',
    last_timestamp timestamptz,
    last_key text,
    state varchar(24) NOT NULL DEFAULT 'idle',
    stats jsonb NOT NULL DEFAULT '{}'::jsonb,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_provider_sync_cursor UNIQUE (source_id, resource_name, scope_key)
);
CREATE INDEX ix_provider_sync_cursor_state ON provider_sync_cursors (state, updated_at);

CREATE TABLE reso_field_metadata (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    resource_name varchar(80) NOT NULL,
    field_name varchar(120) NOT NULL,
    data_type varchar(80),
    is_key boolean NOT NULL DEFAULT false,
    is_nullable boolean NOT NULL DEFAULT true,
    metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_reso_field_metadata UNIQUE (source_id, resource_name, field_name)
);

CREATE TABLE provider_raw_records (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    resource_name varchar(80) NOT NULL,
    external_key text NOT NULL,
    listing_id uuid REFERENCES listings(id) ON DELETE SET NULL,
    checksum_sha256 varchar(64) NOT NULL,
    payload jsonb NOT NULL,
    captured_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz,
    CONSTRAINT uq_provider_raw_record
        UNIQUE (source_id, resource_name, external_key, checksum_sha256)
);
CREATE INDEX ix_provider_raw_record_lookup
    ON provider_raw_records (source_id, resource_name, external_key, captured_at DESC);
CREATE INDEX ix_provider_raw_record_expiry
    ON provider_raw_records (expires_at) WHERE expires_at IS NOT NULL;
CREATE INDEX ix_provider_raw_record_payload_gin
    ON provider_raw_records USING gin (payload);

CREATE TABLE property_media (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
    listing_key text NOT NULL,
    media_key text NOT NULL,
    media_url text,
    media_type varchar(80),
    media_status varchar(40),
    modification_timestamp timestamptz,
    sort_order integer NOT NULL DEFAULT 0,
    width integer,
    height integer,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_property_media UNIQUE (source_id, media_key)
);
CREATE INDEX ix_property_media_listing ON property_media (listing_id, sort_order);
CREATE INDEX ix_property_media_modified ON property_media (modification_timestamp);
CREATE INDEX ix_property_media_attributes_gin ON property_media USING gin (attributes);

CREATE TABLE property_rooms (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
    listing_key text NOT NULL,
    room_key text NOT NULL,
    room_type varchar(80),
    room_status varchar(40),
    modification_timestamp timestamptz,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_property_rooms UNIQUE (source_id, room_key)
);
CREATE INDEX ix_property_rooms_listing ON property_rooms (listing_id, room_type);
CREATE INDEX ix_property_rooms_modified ON property_rooms (modification_timestamp);
CREATE INDEX ix_property_rooms_attributes_gin ON property_rooms USING gin (attributes);

CREATE TABLE property_open_houses (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
    listing_key text NOT NULL,
    open_house_key text NOT NULL,
    start_at timestamptz,
    end_at timestamptz,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_property_open_houses UNIQUE (source_id, open_house_key)
);
CREATE INDEX ix_property_open_houses_listing ON property_open_houses (listing_id, start_at);
CREATE INDEX ix_property_open_houses_attributes_gin ON property_open_houses USING gin (attributes);

CREATE TABLE property_history (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    listing_id uuid REFERENCES listings(id) ON DELETE SET NULL,
    listing_key text,
    resource_name varchar(80) NOT NULL DEFAULT 'Property',
    record_key text NOT NULL,
    field_name text NOT NULL,
    old_value jsonb,
    new_value jsonb,
    changed_at timestamptz NOT NULL,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_property_history
        UNIQUE (source_id, resource_name, record_key, field_name, changed_at)
);
CREATE INDEX ix_property_history_changed ON property_history (changed_at);
CREATE INDEX ix_property_history_listing ON property_history (listing_id, changed_at);
CREATE INDEX ix_property_history_attributes_gin ON property_history USING gin (attributes);

CREATE TABLE reso_members (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    member_key text NOT NULL,
    office_key text,
    first_name text,
    last_name text,
    member_status varchar(40),
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_reso_members UNIQUE (source_id, member_key)
);
CREATE INDEX ix_reso_members_office ON reso_members (office_key);
CREATE INDEX ix_reso_members_attributes_gin ON reso_members USING gin (attributes);

CREATE TABLE reso_offices (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    office_key text NOT NULL,
    office_name text,
    office_status varchar(40),
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_reso_offices UNIQUE (source_id, office_key)
);
CREATE INDEX ix_reso_offices_attributes_gin ON reso_offices USING gin (attributes);

CREATE TABLE reso_lookups (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    lookup_name varchar(120) NOT NULL,
    lookup_value varchar(120) NOT NULL,
    display_name text,
    active boolean NOT NULL DEFAULT true,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_reso_lookups UNIQUE (source_id, lookup_name, lookup_value)
);

CREATE TABLE reso_queue (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    source_id uuid NOT NULL REFERENCES sources(id) ON DELETE CASCADE,
    queue_key text NOT NULL,
    resource_name varchar(80) NOT NULL,
    record_key text NOT NULL,
    change_type varchar(40),
    changed_at timestamptz,
    attributes jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_reso_queue UNIQUE (source_id, queue_key)
);
CREATE INDEX ix_reso_queue_resource_changed ON reso_queue (resource_name, changed_at);
CREATE INDEX ix_reso_queue_attributes_gin ON reso_queue USING gin (attributes);
"""

DOWN = """
DROP TABLE IF EXISTS reso_queue;
DROP TABLE IF EXISTS reso_lookups;
DROP TABLE IF EXISTS reso_offices;
DROP TABLE IF EXISTS reso_members;
DROP TABLE IF EXISTS property_history;
DROP TABLE IF EXISTS property_open_houses;
DROP TABLE IF EXISTS property_rooms;
DROP TABLE IF EXISTS property_media;
DROP TABLE IF EXISTS provider_raw_records;
DROP TABLE IF EXISTS reso_field_metadata;
DROP TABLE IF EXISTS provider_sync_cursors;
"""


def upgrade() -> None:
    op.execute(UP)


def downgrade() -> None:
    op.execute(DOWN)
