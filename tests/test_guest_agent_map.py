import json
from pathlib import Path

import httpx
import pytest
import yaml
from fastapi.testclient import TestClient
from jsonschema import Draft202012Validator

from app.main import app
from app.schemas.generated import PublicListing
from app.services import agent_service, listing_service, map_service

CONTRACT = yaml.safe_load((Path(__file__).resolve().parents[1] / "contracts/openapi.yaml").read_bytes())
PROMPT = {"clientConversationId": "guest-conversation", "clientMessageId": "question", "message": "找两房公寓"}
SELECTION = {"kind": "filters", "filters": {"transaction": "sale", "category": "Condo", "minBedrooms": 2}}


@pytest.fixture
def provider(monkeypatch):
    settings = agent_service.get_settings().model_copy(update={
        "ai_agent_model": "test-chat", "ai_base_url": "https://model.example.invalid/v1",
        "ai_api_key": "only-a-test",
    })
    monkeypatch.setattr(agent_service, "get_settings", lambda: settings)
    requests = []
    upstream = {"status": 200, "text": json.dumps({"answer": "按两房公寓筛选。", "filters": SELECTION["filters"]})}

    def handle(req):
        assert str(req.url) == settings.ai_base_url + "/chat/completions"
        assert req.headers["authorization"] == "Bearer only-a-test"
        requests.append(json.loads(req.content))
        return httpx.Response(upstream["status"], json={"choices": [
            {"finish_reason": upstream.get("finish", "stop"), "message": {"role": "assistant", "content": upstream["text"]}}]})

    make_client = httpx.Client
    monkeypatch.setattr(agent_service.httpx, "Client",
                        lambda **kw: make_client(transport=httpx.MockTransport(handle), **kw))
    return upstream, requests, settings


def test_guest_turn_to_public_map_with_pagination(provider, monkeypatch):
    example = CONTRACT["paths"]["/v1/map/clusters/{clusterId}/listings"]["get"]["responses"]["200"]
    page = example["content"]["application/json"]["examples"]["成员示例"]["value"]
    point = PublicListing.model_validate(page["items"][0])
    # The database public search is the only inventory source in this test.
    def preview(selection, *, subject, public_only, limit, cursor):
        assert subject is None and public_only and limit == 3 and cursor is None
        assert selection.model_dump(mode="json", exclude_unset=True) == SELECTION
        return listing_service.ListingPage.model_validate(page)

    monkeypatch.setattr(listing_service, "search_listings", preview)
    def markers(selection, *, subject, bounds):
        assert subject is None
        assert selection.model_dump(mode="json", exclude_unset=True) == SELECTION
        hidden = point.model_copy(update={"location": None})
        second = PublicListing.model_validate({**page["items"][0], "id": "other"})
        return [hidden, point, second]

    monkeypatch.setattr(listing_service, "public_listings", markers)
    monkeypatch.setattr(map_service, "_threshold", lambda: 20)
    c = TestClient(app)
    res = c.post("/v1/agent/messages", json={**PROMPT, "context": [
        {"id": "earlier", "role": "user", "createdAt": None, "content": "买房"}]})
    assert res.status_code == 200
    reply = res.json()
    Draft202012Validator({"components": CONTRACT["components"], "$ref": "#/components/schemas/AgentReply"}).validate(reply)
    assert reply["clientConversationId"] == PROMPT["clientConversationId"]
    assert reply["message"]["role"] == "assistant" and reply["message"]["content"] == "按两房公寓筛选。"
    assert reply["preview"]["items"][0]["id"] == page["items"][0]["id"]
    assert provider[1][0]["messages"][1:] == [{"role": "user", "content": "买房"},
                                              {"role": "user", "content": PROMPT["message"]}]
    request = {"selection": reply["selection"], "zoom": 11, "bounds": {
        "southWest": {"latitude": 43.4, "longitude": -80}, "northEast": {"latitude": 44, "longitude": -79}}}
    first = c.post("/v1/map/listings?limit=1", json=request).json()
    assert first["items"][0]["listing"]["id"] == page["items"][0]["id"] and first["page"]["total"] == 2
    second = c.post("/v1/map/listings", params={"cursor": first["page"]["nextCursor"], "limit": 1}, json=request).json()
    assert second["items"][0]["listing"]["id"] == "other" and second["page"]["nextCursor"] is None


def test_text_only_does_not_query_inventory(provider, monkeypatch):
    provider[0]["text"] = '{"answer":"请问您想买还是租？","filters":null}'
    monkeypatch.setattr(listing_service, "search_listings", lambda *a, **kw: pytest.fail("unexpected search"))
    reply = TestClient(app).post("/v1/agent/messages", json=PROMPT).json()
    assert reply["selection"] is None and reply["preview"] is None


@pytest.mark.parametrize("explicit,located", [(False, False), (True, False), (True, True)])
def test_nearby_sale_uses_supplied_public_address_and_close_facts(provider, monkeypatch, explicit, located):
    address = "101 Agent Fixture Lane"
    point = {"latitude": 43.65, "longitude": -79.38}
    resolved = []
    def resolve(value):
        resolved.append(value)
        return point if located else None

    filters = {"nearAddress": address, "radiusKm": 2, "statuses": ["Sold"], "transaction": "sale"}
    provider[0]["text"] = json.dumps({"answer": "附近成交", "filters": filters})
    monkeypatch.setattr(listing_service, "public_address_point", resolve)
    def preview(selection, *, public_only, **kwargs):
        assert located and public_only
        assert selection.root.filters.near.model_dump() == point and selection.root.filters.radiusKm == 2
        example = CONTRACT["paths"]["/v1/map/clusters/{clusterId}/listings"]["get"]["responses"]["200"]
        page = example["content"]["application/json"]["examples"]["成员示例"]["value"]
        sold = {**page["items"][0], "status": "Sold", "closeDate": "2026-02-10",
                "price": {"amount": "750000", "currency": "CAD"}}
        return listing_service.ListingPage.model_validate({**page, "items": [
            {**sold, "closePrice": 720000}, {**sold, "closePrice": None}]})
    monkeypatch.setattr(listing_service, "search_listings", preview)
    response = TestClient(app).post("/v1/agent/messages", json={
        **PROMPT, "message": f"查 {address} 附近成交" if explicit else "查附近成交"})
    assert response.status_code == 200
    result = response.json()
    assert resolved == ([address] if explicit else [])
    if located:
        assert "720,000.00 CAD" in result["message"]["content"]
        assert "未提供" in result["message"]["content"] and "750,000" not in result["message"]["content"]
        assert "nearAddress" not in result["selection"]["filters"]
    else:
        assert result["selection"] is None and result["preview"] is None


def test_retry_context_contains_recent_distinct_message_ids_and_one_current_question(provider):
    provider[0]["text"] = '{"answer":"ok","filters":null}'
    def turn(mid, content):
        return {"id": mid, "role": "user", "content": content, "createdAt": None}

    # Different turns with identical text still belong in history. Keep the latest
    # copy when an ID repeats, including clients that append the outgoing turn early.
    history = [turn(str(i), str(i)) for i in range(17)]
    history += [turn("a", "earlier"), turn("b", "same"), turn("a", "same"), turn("question", "old draft")]
    response = TestClient(app).post("/v1/agent/messages", json={**PROMPT, "context": history})
    assert response.status_code == 200
    assert [m["content"] for m in provider[1][0]["messages"][1:]] == [
        *map(str, range(3, 17)), "same", "same", PROMPT["message"]]


@pytest.mark.parametrize("output", [
    "not json", '{"answer":"ok","filters":null,"preview":[{"id":"made-up"}]}',
    '{"answer":"ok","filters":{"transaction":"sale","minPrice":"2"}}',
    '{"answer":"ok","filters":{"transaction":"sale","minPrice":"9.0000000000000001","maxPrice":"9","currency":"CAD"}}',
    '{"answer":"ok","filters":{"transaction":"sale","category":"unsupported"}}',
])
def test_unusable_model_output_is_not_a_success(provider, output):
    provider[0]["text"] = output
    res = TestClient(app).post("/v1/agent/messages", json=PROMPT)
    assert res.status_code == 503 and res.json()["error"]["code"] == "DATA_UNAVAILABLE"


def test_disabled_model_and_invalid_identity_do_not_call_provider(provider):
    c = TestClient(app)
    assert c.post("/v1/agent/messages", headers={"Authorization": "Bearer invalid"}, json=PROMPT).status_code == 401
    assert c.post("/v1/agent/messages", headers={"Content-Type": "application/vnd.youju.agent-ui.v1+json"},
                  json=PROMPT).status_code == 415
    for accept in ("application/vnd.youju.agent-ui.v1+json", "application/json;q=0,*/*;q=1"):
        assert c.post("/v1/agent/messages", headers={"Accept": accept}, json=PROMPT).status_code == 406
    provider[2].ai_agent_model = ""
    assert c.post("/v1/agent/messages", json=PROMPT).status_code == 503
    assert not provider[1]


def test_provider_throttle_and_failure_preserve_error_envelope(provider):
    c = TestClient(app)
    for upstream_code, status, code in ((429, 429, "RATE_LIMITED"), (401, 503, "DATA_UNAVAILABLE")):
        provider[0]["status"] = upstream_code
        res = c.post("/v1/agent/messages", json=PROMPT)
        assert res.status_code == status and res.json()["error"]["code"] == code
        assert "only-a-test" not in res.text


def test_model_billing_failure_does_not_invite_guest_retry(provider):
    provider[0]["status"] = 402
    response = TestClient(app).post("/v1/agent/messages", json=PROMPT)
    assert response.status_code == 503
    error = response.json()["error"]
    assert error["code"] == "DATA_UNAVAILABLE" and error["retryable"] is False
    assert len(provider[1]) == 1


def test_deepseek_reasoning_budget_and_truncated_answer(provider):
    upstream, requests, settings = provider
    upstream.update(finish="length", text="")
    client = TestClient(app)
    upstream_error = client.post("/v1/agent/messages", json=PROMPT)
    assert upstream_error.status_code == 503 and "长度上限" in upstream_error.json()["error"]["message"]
    assert "reasoning_effort" not in requests[0]
    settings.ai_base_url = "https://api.deepseek.com"
    settings.ai_agent_model = "deepseek-flash"
    upstream.update(finish="stop", text='{"answer":"ok","filters":null}')
    history = [{"role":"assistant", "content":"已按预算筛选。", "id":"a0", "createdAt":None}]
    assert client.post("/v1/agent/messages", json={**PROMPT,"context":history}).status_code == 200
    assert requests[1]["reasoning_effort"] == "low" and requests[1]["max_tokens"] == 4096
    previous = requests[1]["messages"][1]
    assert previous["role"] == "assistant" and json.loads(previous["content"]) == {
        "answer": history[0]["content"], "filters": None}
    upstream.update(text=" " * 16)
    blank = client.post("/v1/agent/messages", json=PROMPT)
    assert blank.status_code == 503 and "没有生成" in blank.json()["error"]["message"]
    assert len(requests) == 3
