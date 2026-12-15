"""Separate AMP close facts and retain source-specific area, region and age."""
from alembic import op
import sqlalchemy as sa

revision = "0004_property_facts"
down_revision = "0003_image_links"
branch_labels = None
depends_on = None


def upgrade() -> None:
    for name, kind in (
        ("close_price", sa.Numeric(18, 2)), ("close_date", sa.Date()),
        ("building_area_total", sa.Numeric()), ("building_area_units", sa.Text()),
        ("living_area_range", sa.Text()), ("living_area_units", sa.Text()),
        ("city_region", sa.Text()), ("approximate_age", sa.Text()),
    ):
        op.add_column("listings", sa.Column(name, kind, nullable=True))


def downgrade() -> None:
    for name in ("close_price", "close_date", "building_area_total", "building_area_units",
                 "living_area_range", "living_area_units", "city_region", "approximate_age"):
        op.drop_column("listings", name)
