from __future__ import annotations

from pathlib import Path

import pytest
import yaml
from fastapi.testclient import TestClient

from app.api.deps import require_subject
from app.main import app
from app.schemas import generated as g

ROOT = Path(__file__).resolve().parent.parent
CONTRACT = ROOT / "contracts" / "openapi.yaml"
DOCUMENT = yaml.safe_load(CONTRACT.read_text(encoding="utf-8"))

RESPONSE_MODELS = {
    "getAppConfig": g.AppConfig,
    "listRegions": g.RegionPage,
    "getRegionBoundary": g.Boundary,
    "getListingOptions": g.ListingOptions,
    "searchListings": g.ListingPage,
    "getListing": g.ListingDetail,
    "getListingMap": g.ListingMapPage,
    "getClusterListings": g.ListingPage,
    "getSchoolMap": g.SchoolMapPage,
    "getClusterSchools": g.SchoolPage,
    "searchSchools": g.SchoolPage,
    "getSchool": g.SchoolDetail,
    "getSchoolBoundary": g.Boundary,
    "searchSchoolListings": g.ListingPage,
    "listFavorites": g.FavoritePage,
    "saveFavorite": g.Favorite,
    "sendAgentMessage": g.AgentReply,
    "listConversations": g.ConversationPage,
    "listConversationMessages": g.MessagePage,
    "syncGuestState": g.GuestStateSyncResult,
    "listMarketCategories": g.MarketCategoryPage,
    "listMarketModules": g.MarketModulePage,
    "getMarketModuleListings": g.ListingPage,
    "listNews": g.NewsPage,
}


@pytest.fixture
def client() -> TestClient:
    return TestClient(app)


def test_router_operation_ids_match_contract_exactly() -> None:
    contract_ids = {
        operation["operationId"]
        for path in DOCUMENT["paths"].values()
        for operation in path.values()
        if isinstance(operation, dict) and "operationId" in operation
    }
    route_ids = {
        route.operation_id
        for route in app.routes
        if getattr(route, "operation_id", None)
    }
    assert route_ids == contract_ids
    assert len(route_ids) == 32


def test_all_contract_success_examples_validate_with_generated_models() -> None:
    checked = 0
    for path in DOCUMENT["paths"].values():
        for operation in path.values():
            if not isinstance(operation, dict) or "operationId" not in operation:
                continue
            operation_id = operation["operationId"]
            model = RESPONSE_MODELS.get(operation_id)
            if model is None:
                continue
            for status, response in operation.get("responses", {}).items():
                if status != "200":
                    continue
                examples = (
                    response.get("content", {})
                    .get("application/json", {})
                    .get("examples", {})
                )
                for example in examples.values():
                    model.model_validate(example["value"])
                    checked += 1
    assert checked == 30


def test_all_contract_not_confirmed_examples_use_error_envelope() -> None:
    checked = 0
    for path in DOCUMENT["paths"].values():
        for operation in path.values():
            if not isinstance(operation, dict):
                continue
            response = operation.get("responses", {}).get("501", {})
            examples = (
                response.get("content", {})
                .get("application/json", {})
                .get("examples", {})
            )
            for example in examples.values():
                g.ErrorEnvelope.model_validate(example["value"])
                checked += 1
    assert checked == 7


def test_app_config_matches_contract_shape(client: TestClient) -> None:
    response = client.get("/v1/app-config")
    assert response.status_code == 200
    model = g.AppConfig.model_validate(response.json())
    assert model.propertyClusterThreshold >= 1
    if model.schoolClusterThreshold is None:
        assert model.capabilities.schools.value == "pending"
    else:
        assert model.schoolClusterThreshold >= 1
        assert model.capabilities.schools.value == "available"


def test_supplied_invalid_credential_is_not_silently_ignored(client: TestClient) -> None:
    response = client.get("/v1/app-config", headers={"Authorization": "Bearer invalid"})
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "AUTHENTICATION_REQUIRED"


def test_data_sources_do_not_fall_back_to_examples(client: TestClient) -> None:
    response = client.post(
        "/v1/listings/search",
        json={"selection": {"kind": "filters", "filters": {"transaction": "sale"}}},
    )
    if response.status_code == 200:
        # Fixture-enabled test mode may read an explicitly isolated test DB.
        # It must still never invent demo rows when that DB has none.
        body = g.ListingPage.model_validate(response.json())
        assert body.items == []
        return
    assert response.status_code == 503
    assert response.json()["error"]["code"] == "DATA_UNAVAILABLE"


def test_school_boundary_reports_pending_without_fake_geometry(client: TestClient) -> None:
    response = client.get("/v1/schools/school-1/boundary")
    if response.status_code == 404:
        assert response.json()["error"]["code"] == "NOT_FOUND"
        return
    assert response.status_code == 200
    body = g.Boundary.model_validate(response.json())
    assert body.geometry is None
    assert body.source.provider is None


def test_validation_error_uses_contract_envelope(client: TestClient) -> None:
    response = client.post("/v1/listings/search", json={"selection": {}})
    assert response.status_code == 422
    error = g.ErrorEnvelope.model_validate(response.json()).error
    assert error.code == "INVALID_FILTER"
    assert error.violations


def test_invalid_cursor_returns_conflict(client: TestClient) -> None:
    response = client.get("/v1/regions", params={"cursor": "not-a-cursor"})
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "CURSOR_EXPIRED"


def test_pending_modules_return_501_without_side_effects(client: TestClient) -> None:
    app.dependency_overrides[require_subject] = lambda: "test-user"
    try:
        cases = [
            ("GET", "/v1/subscriptions", None, "SUB-01"),
            ("POST", "/v1/subscriptions", {}, "SUB-01"),
            ("DELETE", "/v1/subscriptions/sub-1", None, "SUB-01"),
            ("GET", "/v1/credits", None, "CREDIT-01"),
            ("GET", "/v1/credits/transactions", None, "CREDIT-01"),
            ("POST", "/v1/analyses", {}, "AI-01"),
            ("GET", "/v1/analyses/analysis-1", None, "AI-01"),
        ]
        for method, path, body, decision in cases:
            response = client.request(
                method,
                path,
                json=body,
                headers={"Idempotency-Key": "test-key"},
            )
            assert response.status_code == 501, (method, path, response.text)
            envelope = g.ErrorEnvelope.model_validate(response.json())
            assert envelope.error.code == "NOT_CONFIRMED"
            assert envelope.error.retryable is False
            assert decision in (envelope.error.pendingDecisions or [])
    finally:
        app.dependency_overrides.clear()


def test_guest_sync_conflict_is_not_written(client: TestClient) -> None:
    app.dependency_overrides[require_subject] = lambda: "test-user"
    try:
        response = client.post(
            "/v1/me/guest-state/sync",
            json={"favorites": [], "conversations": []},
            headers={"Idempotency-Key": "test-key"},
        )
    finally:
        app.dependency_overrides.clear()
    assert response.status_code == 409
    assert response.json()["error"]["code"] == "SYNC_POLICY_UNCONFIRMED"
