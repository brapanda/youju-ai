from __future__ import annotations

from pathlib import Path

import pytest
import yaml
from fastapi.testclient import TestClient
from jsonschema import Draft202012Validator

from app.main import app
from app.schemas.generated import ListingSelection
from app.services import listing_service


POINT = {"latitude": 43.65, "longitude": -79.38}
BOUNDS = {"southWest": POINT, "northEast": {"latitude": 43.7, "longitude": -79.3}}
SCHEMAS = yaml.safe_load(
    (Path(__file__).resolve().parents[1] / "contracts/openapi.yaml").read_text(encoding="utf-8")
)["components"]["schemas"]
VALIDATOR = Draft202012Validator({
    "components": {"schemas": SCHEMAS},
    "$ref": "#/components/schemas/ListingFilters",
})


@pytest.mark.parametrize("geographic", [
    {"near": POINT, "schoolId": "835536"},
    {"near": POINT, "municipalityId": "municipality"},
    {"schoolId": "835536", "municipalityId": "municipality"},
    {"communityId": "community"},
    {"radiusKm": 2},
])
@pytest.mark.parametrize("path", ["/v1/listings/search", "/v1/map/listings"])
def test_invalid_geography_rejected_before_provider_or_db(monkeypatch, geographic, path):
    def unexpected_access():
        pytest.fail("Invalid geographic filters must not access the provider or database")

    monkeypatch.setattr(listing_service, "_require_provider", unexpected_access)
    monkeypatch.setattr(listing_service, "_session", unexpected_access)
    filters = {"transaction": "sale", **geographic}
    assert not VALIDATOR.is_valid(filters)
    body = {"selection": {"kind": "filters", "filters": filters}}
    if path == "/v1/map/listings":
        body.update(bounds=BOUNDS, zoom=12)
    with TestClient(app) as client:
        response = client.post(path, json=body)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "INVALID_FILTER"
    assert response.json()["error"]["retryable"] is False
    Draft202012Validator({
        "components": {"schemas": SCHEMAS},
        "$ref": "#/components/schemas/ErrorEnvelope",
    }).validate(response.json())


@pytest.mark.parametrize("geographic", [
    {},
    {"near": POINT},
    {"near": POINT, "radiusKm": 2},
    {"municipalityId": "municipality"},
    {"municipalityId": "municipality", "communityId": "community"},
    {"schoolId": "835536"},
])
def test_valid_geography_matches_contract(geographic):
    filters = {"transaction": "sale", **geographic}
    assert VALIDATOR.is_valid(filters)
    selection = ListingSelection.model_validate({"kind": "filters", "filters": filters})
    listing_service._validate_geographic_filters(selection)
    listing_service._validate_geographic_filters(selection.root)


def test_id_selection_is_not_reinterpreted_as_geographic_filters():
    selection = ListingSelection.model_validate({"kind": "ids", "listingIds": []})
    listing_service._validate_geographic_filters(selection)
    listing_service._validate_geographic_filters(selection.root)
