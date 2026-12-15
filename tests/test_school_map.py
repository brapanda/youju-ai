from __future__ import annotations

from types import SimpleNamespace

import pytest

from app.api.errors import ApiError
from app.schemas.generated import Bounds, School
from app.services import config_service, map_service


def _school(bsid: str, name: str, latitude: float, longitude: float) -> School:
    return School.model_validate(
        {
            "id": bsid,
            "name": name,
            "location": {"latitude": latitude, "longitude": longitude},
            "rank": None,
            "source": {
                "provider": "test directory",
                "asOf": None,
                "referenceUrl": None,
            },
        }
    )


def _row(bsid: str, latitude: float, longitude: float) -> SimpleNamespace:
    return SimpleNamespace(bsid=bsid, latitude=latitude, longitude=longitude)


def test_school_map_clusters_and_cluster_members(monkeypatch: pytest.MonkeyPatch) -> None:
    rows = [
        _row("1", 43.6401, -79.4001),
        _row("2", 43.6402, -79.4002),
        _row("3", 43.7001, -79.5001),
    ]
    models = {
        "1": _school("1", "Alpha PS", 43.6401, -79.4001),
        "2": _school("2", "Beta PS", 43.6402, -79.4002),
        "3": _school("3", "Gamma PS", 43.7001, -79.5001),
    }
    monkeypatch.setattr(map_service, "_school_threshold", lambda: 1)
    monkeypatch.setattr(map_service.school_service, "school_data_available", lambda: True)
    monkeypatch.setattr(map_service.school_service, "schools_in_bounds", lambda bounds: rows)
    monkeypatch.setattr(map_service.school_service, "school_model", lambda row: models[row.bsid])
    monkeypatch.setattr(
        map_service.school_service,
        "schools_by_ids",
        lambda ids: [row for row in rows if row.bsid in ids],
    )

    bounds = Bounds.model_validate(
        {
            "southWest": {"latitude": 43.0, "longitude": -80.0},
            "northEast": {"latitude": 44.0, "longitude": -79.0},
        }
    )
    page = map_service.school_map(
        bounds, 12, subject=None, limit=20, cursor=None
    )
    assert page.page.root.total == 2
    clusters = [item for item in page.items if item.kind == "cluster"]
    points = [item for item in page.items if item.kind == "school"]
    assert [item.count for item in clusters] == [2]
    assert [item.school.name for item in points] == ["Gamma PS"]

    cluster = clusters[0]
    members = map_service.cluster_schools(
        str(cluster.id.root), subject=None, limit=20, cursor=None
    )
    assert [item.name for item in members.items] == ["Alpha PS", "Beta PS"]
    assert members.page.root.total == 2
    map_service._CLUSTERS.pop(str(cluster.id.root), None)


def test_school_map_requires_its_own_threshold(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(map_service, "_school_threshold", lambda: None)
    bounds = Bounds.model_validate(
        {
            "southWest": {"latitude": 43.0, "longitude": -80.0},
            "northEast": {"latitude": 44.0, "longitude": -79.0},
        }
    )
    with pytest.raises(ApiError) as error:
        map_service.school_map(bounds, 12, subject=None, limit=20, cursor=None)
    assert error.value.status_code == 503


def test_app_config_reports_schools_only_after_import(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    values = {"map.listing_threshold": 20, "map.school_threshold": 10}
    monkeypatch.setattr(
        config_service,
        "config_value",
        lambda key, default: values.get(key, default),
    )

    monkeypatch.setattr(config_service, "_school_data_available", lambda: False)
    pending = config_service.app_config()
    assert pending.schoolClusterThreshold is None
    assert pending.capabilities.schools.value == "pending"

    monkeypatch.setattr(config_service, "_school_data_available", lambda: True)
    available = config_service.app_config()
    assert available.propertyClusterThreshold == 20
    assert available.schoolClusterThreshold == 10
    assert available.capabilities.schools.value == "available"


def test_school_listings_reject_geographic_filters() -> None:
    from fastapi.testclient import TestClient

    from app.main import app

    response = TestClient(app).post(
        "/v1/schools/835536/listings",
        json={
            "filters": {
                "transaction": "sale",
                "near": {"latitude": 43.66, "longitude": -79.77},
            }
        },
    )
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "INVALID_FILTER"
