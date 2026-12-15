"""Initial schema for the new Youju AI database.

Revision ID: 0001_initial
Revises: None
Create Date: 2026-11-29

This migration only operates on the new PostgreSQL/PostGIS database. It does
not read, write, rename, or delete legacy MySQL data or image files.
"""
from __future__ import annotations

from alembic import op

revision = "0001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        CREATE EXTENSION IF NOT EXISTS postgis;
        CREATE EXTENSION IF NOT EXISTS pgcrypto;

        CREATE TABLE sources (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            code varchar(80) NOT NULL UNIQUE,
            provider varchar(80) NOT NULL,
            region_code varchar(40) NOT NULL,
            country varchar(2) NOT NULL DEFAULT 'CA',
            province_state varchar(80) NOT NULL,
            license_info jsonb NOT NULL DEFAULT '{}'::jsonb,
            active boolean NOT NULL DEFAULT true,
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE listings (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            house_id uuid NOT NULL DEFAULT gen_random_uuid(),
            source_id uuid NOT NULL REFERENCES sources(id) ON DELETE RESTRICT,
            region_code varchar(40) NOT NULL,
            country varchar(2) NOT NULL,
            province_state varchar(80) NOT NULL,
            external_listing_id text NOT NULL,
            listing_type varchar(40),
            property_type varchar(80),
            status varchar(40) NOT NULL DEFAULT 'active',
            address_line text,
            city varchar(160),
            postal_code varchar(20),
            price numeric(18,2),
            currency varchar(3) NOT NULL DEFAULT 'CAD',
            bedrooms integer,
            bathrooms numeric(5,2),
            square_feet integer,
            lot_size varchar(120),
            year_built integer,
            description text,
            latitude numeric(10,7),
            longitude numeric(10,7),
            source_url text,
            access_locked boolean NOT NULL DEFAULT false,
            raw_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
            normalized_payload jsonb NOT NULL DEFAULT '{}'::jsonb,
            first_seen_at timestamptz NOT NULL DEFAULT now(),
            last_seen_at timestamptz NOT NULL DEFAULT now(),
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_listing_natural_key
                UNIQUE (source_id, region_code, external_listing_id),
            CONSTRAINT uq_listing_house_id UNIQUE (house_id)
        );
        CREATE INDEX ix_listings_status_updated ON listings (status, updated_at);
        CREATE INDEX ix_listings_place ON listings (country, province_state, city);

        CREATE TABLE listing_restricted (
            listing_id uuid PRIMARY KEY REFERENCES listings(id) ON DELETE CASCADE,
            sensitive_fields jsonb NOT NULL DEFAULT '{}'::jsonb,
            secure_image_refs jsonb NOT NULL DEFAULT '[]'::jsonb,
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE listing_points (
            listing_id uuid PRIMARY KEY REFERENCES listings(id) ON DELETE CASCADE,
            geom geometry(Point, 4326) NOT NULL,
            updated_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX ix_listing_points_geom ON listing_points USING gist (geom);

        CREATE TABLE listing_events (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
            event_type varchar(40) NOT NULL,
            source_event_id text NOT NULL,
            event_at timestamptz NOT NULL,
            payload jsonb NOT NULL DEFAULT '{}'::jsonb,
            created_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_listing_event
                UNIQUE (listing_id, event_type, source_event_id)
        );
        CREATE INDEX ix_listing_events_event_at ON listing_events (event_at);

        CREATE TABLE boundaries (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            kind varchar(40) NOT NULL,
            external_id text,
            name text NOT NULL,
            country varchar(2) NOT NULL,
            province_state varchar(80) NOT NULL,
            source varchar(80) NOT NULL,
            geom geometry(Geometry, 4326) NOT NULL,
            properties jsonb NOT NULL DEFAULT '{}'::jsonb,
            updated_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX ix_boundaries_geom ON boundaries USING gist (geom);
        CREATE INDEX ix_boundaries_kind_region ON boundaries (kind, country, province_state);

        CREATE TABLE image_assets (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            source varchar(80) NOT NULL,
            region varchar(40) NOT NULL,
            listing_key text NOT NULL,
            external_listing_id text,
            house_id uuid REFERENCES listings(house_id) ON DELETE SET NULL,
            file_path text NOT NULL,
            sort_order integer NOT NULL DEFAULT 0,
            status varchar(24) NOT NULL DEFAULT 'pending',
            checksum_sha256 varchar(64),
            file_size integer,
            width integer,
            height integer,
            last_error text,
            fetched_at timestamptz,
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_image_asset UNIQUE (source, region, listing_key, file_path)
        );
        CREATE INDEX ix_image_assets_house_id ON image_assets (house_id, sort_order);
        CREATE INDEX ix_image_assets_status ON image_assets (status);

        CREATE TABLE image_jobs (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            image_asset_id uuid NOT NULL REFERENCES image_assets(id) ON DELETE CASCADE,
            state varchar(24) NOT NULL DEFAULT 'queued',
            attempts integer NOT NULL DEFAULT 0,
            resume_offset integer NOT NULL DEFAULT 0,
            priority integer NOT NULL DEFAULT 100,
            next_attempt_at timestamptz NOT NULL DEFAULT now(),
            locked_at timestamptz,
            last_error text,
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX ix_image_jobs_state_next ON image_jobs (state, next_attempt_at);

        CREATE TABLE sync_runs (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            source varchar(80) NOT NULL,
            region varchar(40) NOT NULL,
            idempotency_key text NOT NULL UNIQUE,
            state varchar(24) NOT NULL DEFAULT 'queued',
            watermark text,
            stats jsonb NOT NULL DEFAULT '{}'::jsonb,
            error text,
            started_at timestamptz,
            finished_at timestamptz,
            created_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE credit_accounts (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            subject_type varchar(16) NOT NULL,
            subject_id text NOT NULL,
            month date NOT NULL,
            free_quota integer NOT NULL DEFAULT 0,
            bonus_quota integer NOT NULL DEFAULT 0,
            used integer NOT NULL DEFAULT 0,
            updated_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_credit_account_month UNIQUE (subject_type, subject_id, month)
        );

        CREATE TABLE credit_ledger (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            account_id uuid NOT NULL REFERENCES credit_accounts(id) ON DELETE RESTRICT,
            delta integer NOT NULL,
            reason varchar(80) NOT NULL,
            rate_code varchar(80),
            reference_type varchar(80),
            reference_id text,
            idempotency_key text NOT NULL UNIQUE,
            created_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE credit_rates (
            code varchar(80) PRIMARY KEY,
            amount integer NOT NULL,
            description text,
            active boolean NOT NULL DEFAULT true,
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE favorites (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            subject_type varchar(16) NOT NULL,
            subject_id text NOT NULL,
            listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
            created_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_favorite UNIQUE (subject_type, subject_id, listing_id)
        );

        CREATE TABLE conversations (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            subject_type varchar(16) NOT NULL,
            subject_id text NOT NULL,
            title text,
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE conversation_messages (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            conversation_id uuid NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
            role varchar(24) NOT NULL,
            content jsonb NOT NULL DEFAULT '{}'::jsonb,
            created_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE subscriptions (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id text NOT NULL,
            name text NOT NULL,
            criteria jsonb NOT NULL DEFAULT '{}'::jsonb,
            channels jsonb NOT NULL DEFAULT '{}'::jsonb,
            active boolean NOT NULL DEFAULT true,
            created_at timestamptz NOT NULL DEFAULT now(),
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE subscription_matches (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            subscription_id uuid NOT NULL REFERENCES subscriptions(id) ON DELETE CASCADE,
            listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
            event_type varchar(40) NOT NULL,
            notified_at timestamptz,
            created_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_subscription_match UNIQUE (subscription_id, listing_id, event_type)
        );

        CREATE TABLE push_events (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id text NOT NULL,
            kind varchar(40) NOT NULL,
            payload jsonb NOT NULL DEFAULT '{}'::jsonb,
            status varchar(24) NOT NULL DEFAULT 'queued',
            created_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE news_articles (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            source varchar(80) NOT NULL,
            source_url text NOT NULL UNIQUE,
            title text NOT NULL,
            original_language varchar(16),
            translated_title text,
            summary text,
            published_at timestamptz,
            fetched_at timestamptz NOT NULL DEFAULT now(),
            translated_at timestamptz,
            license_status varchar(24) NOT NULL DEFAULT 'pending'
        );

        CREATE TABLE ai_analysis_versions (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            listing_id uuid NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
            version integer NOT NULL,
            model_name varchar(80) NOT NULL,
            prompt_hash varchar(64) NOT NULL,
            input_hash varchar(64) NOT NULL,
            status varchar(24) NOT NULL DEFAULT 'pending',
            result jsonb NOT NULL DEFAULT '{}'::jsonb,
            created_at timestamptz NOT NULL DEFAULT now(),
            CONSTRAINT uq_analysis_version UNIQUE (listing_id, version)
        );

        CREATE TABLE ai_analysis_cache (
            listing_id uuid PRIMARY KEY REFERENCES listings(id) ON DELETE CASCADE,
            current_version_id uuid REFERENCES ai_analysis_versions(id) ON DELETE SET NULL,
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE module_configs (
            key varchar(120) PRIMARY KEY,
            config jsonb NOT NULL DEFAULT '{}'::jsonb,
            enabled boolean NOT NULL DEFAULT true,
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        CREATE TABLE provider_allowlist (
            provider_code varchar(80) PRIMARY KEY,
            base_url text NOT NULL,
            capabilities jsonb NOT NULL DEFAULT '{}'::jsonb,
            auth_config_ref varchar(160),
            active boolean NOT NULL DEFAULT true,
            updated_at timestamptz NOT NULL DEFAULT now()
        );

        INSERT INTO credit_rates (code, amount, description, active) VALUES
            ('agent_search_sample', 5, 'Agent natural-language search sample rate', true),
            ('ai_analysis_sample', 20, 'AI house analysis sample rate', true),
            ('subscription_structure', 0, 'Structured subscription save; no per-match model call', true)
        ON CONFLICT (code) DO NOTHING;

        INSERT INTO module_configs (key, config, enabled) VALUES
            ('sync.interval_minutes', '{"value": 15}'::jsonb, true),
            ('map.listing_threshold', '{"value": 20}'::jsonb, true),
            ('map.school_threshold', '{"value": 10}'::jsonb, true),
            ('news.fetch_interval_minutes', '{"value": 360}'::jsonb, true),
            ('news.translation_interval_minutes', '{"value": 720}'::jsonb, true),
            ('credit.guest_monthly_free', '{"value": 25}'::jsonb, true),
            ('credit.user_monthly_free', '{"value": 160}'::jsonb, true)
        ON CONFLICT (key) DO NOTHING;
        """
    )


def downgrade() -> None:
    op.execute(
        """
        DROP TABLE IF EXISTS provider_allowlist;
        DROP TABLE IF EXISTS module_configs;
        DROP TABLE IF EXISTS ai_analysis_cache;
        DROP TABLE IF EXISTS ai_analysis_versions;
        DROP TABLE IF EXISTS news_articles;
        DROP TABLE IF EXISTS push_events;
        DROP TABLE IF EXISTS subscription_matches;
        DROP TABLE IF EXISTS subscriptions;
        DROP TABLE IF EXISTS conversation_messages;
        DROP TABLE IF EXISTS conversations;
        DROP TABLE IF EXISTS favorites;
        DROP TABLE IF EXISTS credit_rates;
        DROP TABLE IF EXISTS credit_ledger;
        DROP TABLE IF EXISTS credit_accounts;
        DROP TABLE IF EXISTS sync_runs;
        DROP TABLE IF EXISTS image_jobs;
        DROP TABLE IF EXISTS image_assets;
        DROP TABLE IF EXISTS boundaries;
        DROP TABLE IF EXISTS listing_events;
        DROP TABLE IF EXISTS listing_points;
        DROP TABLE IF EXISTS listing_restricted;
        DROP TABLE IF EXISTS listings;
        DROP TABLE IF EXISTS sources;
        """
    )
