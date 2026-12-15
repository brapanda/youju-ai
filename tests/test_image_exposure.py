from __future__ import annotations

from pathlib import Path
from types import SimpleNamespace

from app.services import listing_service


def _settings(**overrides: object) -> SimpleNamespace:
    values = {
        "image_public_base_url": "https://127.0.0.1:5443",
        "image_expose_pending_license": False,
        "test_fixtures_allowed": True,
        "image_storage_root": Path("storage-test/images"),
    }
    values.update(overrides)
    return SimpleNamespace(**values)


def _asset(**overrides: object) -> SimpleNamespace:
    values = {
        "status": "downloaded",
        "license_status": "pending-review",
        "relative_path": "proptx-on/ON/aa/bb/cccc/0001_x_y.jpg",
        "listing_id": "a623368b-c61d-47e1-ad20-13943a727e40",
    }
    values.update(overrides)
    return SimpleNamespace(**values)


def test_production_never_exposes_pending_license(monkeypatch) -> None:
    monkeypatch.setattr(
        listing_service, "get_settings", lambda: _settings(image_public_base_url="")
    )
    assert listing_service._photo_from_asset(_asset()) is None


def test_pending_license_stays_hidden_by_default(monkeypatch) -> None:
    monkeypatch.setattr(listing_service, "get_settings", lambda: _settings())
    assert listing_service._photo_from_asset(_asset()) is None


def test_test_service_can_expose_downloaded_file(monkeypatch, tmp_path) -> None:
    asset = _asset()
    path = tmp_path / asset.relative_path
    path.parent.mkdir(parents=True)
    path.touch()
    settings = _settings(image_expose_pending_license=True, image_storage_root=tmp_path)
    monkeypatch.setattr(
        listing_service,
        "get_settings",
        lambda: settings,
    )
    assert listing_service._photo_from_asset(asset) == {
        "url": f"https://127.0.0.1:5443/media/{asset.listing_id}/{asset.relative_path}"
    }
    settings.image_public_base_url = "http://127.0.0.1:5011"
    assert listing_service._photo_from_asset(asset) is None
    settings.image_public_base_url = "https://127.0.0.1:5443"
    path.unlink()
    assert listing_service._photo_from_asset(asset) is None


def test_unfinished_download_is_not_exposed(monkeypatch) -> None:
    monkeypatch.setattr(
        listing_service,
        "get_settings",
        lambda: _settings(image_expose_pending_license=True),
    )
    assert listing_service._photo_from_asset(_asset(status="pending-license")) is None
    assert listing_service._photo_from_asset(_asset(relative_path=None)) is None
