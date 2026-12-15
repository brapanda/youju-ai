"""School directory, EQAO ratings, and published attendance areas.

Revision ID: 0009_schools
Revises: 0008_listing_card_bedrooms
Create Date: 2026-12-12

Populated only by scripts/import_school_data.py from the versioned Ontario
schools package. No production data is touched by this migration.
"""
from __future__ import annotations

from alembic import op

revision = "0009_schools"
down_revision = "0008_listing_card_bedrooms"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute(
        """
        CREATE TABLE schools (
            bsid varchar(20) PRIMARY KEY,
            name text NOT NULL,
            board_number varchar(20),
            board_name text NOT NULL,
            level varchar(20),
            grades text,
            city text,
            address text,
            postal_code varchar(20),
            latitude numeric(10, 7),
            longitude numeric(10, 7),
            phone text,
            website text,
            eqao_avg5_rating numeric(6, 2),
            latest_rating numeric(6, 2),
            latest_year varchar(20),
            years_used integer,
            qualified boolean,
            rank_province integer,
            rank_board integer,
            rank_province_qualified integer,
            rank_board_qualified integer,
            board_median_avg5 numeric(6, 2),
            province_median_avg5 numeric(6, 2),
            payload jsonb NOT NULL DEFAULT '{}'::jsonb,
            updated_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX ix_schools_board_level ON schools (board_name, level);
        CREATE INDEX ix_schools_location ON schools (latitude, longitude);

        CREATE TABLE school_boundaries (
            id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
            board text NOT NULL,
            school_key text NOT NULL,
            school_name text NOT NULL,
            bsid varchar(20),
            level varchar(20),
            program varchar(80),
            grades text,
            address text,
            effective varchar(40),
            source_file text,
            source_url text,
            source_layer text,
            geom geometry(Geometry, 4326) NOT NULL,
            properties jsonb NOT NULL DEFAULT '{}'::jsonb,
            updated_at timestamptz NOT NULL DEFAULT now()
        );
        CREATE INDEX ix_school_boundaries_bsid ON school_boundaries (bsid);
        CREATE INDEX ix_school_boundaries_board_key
            ON school_boundaries (board, school_key);
        CREATE INDEX ix_school_boundaries_geom
            ON school_boundaries USING gist (geom);
        """
    )


def downgrade() -> None:
    op.execute(
        """
        DROP TABLE IF EXISTS school_boundaries;
        DROP TABLE IF EXISTS schools;
        """
    )
