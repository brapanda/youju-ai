from __future__ import annotations

from app.main import app
from app.models import Base


def test_app_disables_auto_openapi_before_contract() -> None:
    assert app.openapi_url is None
    assert app.docs_url is None
    assert app.redoc_url is None


def test_models_use_separate_legacy_independent_metadata() -> None:
    # Guards against accidentally mapping legacy MySQL tables into this project.
    assert "listings" in Base.metadata.tables
    assert "image_assets" in Base.metadata.tables
    assert "credit_ledger" in Base.metadata.tables
    assert "provider_raw_records" in Base.metadata.tables
    assert "property_media" in Base.metadata.tables
    assert "property_rooms" in Base.metadata.tables
    assert "property_history" in Base.metadata.tables
    assert "provider_sync_cursors" in Base.metadata.tables
    assert not any(name.startswith("legacy_") for name in Base.metadata.tables)
