import json
import secrets
import socket
import threading
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from decimal import Decimal
from pathlib import Path

import httpx
import pytest
import uvicorn
from fastapi.testclient import TestClient
from jsonschema import Draft7Validator, Draft202012Validator
from referencing import Registry, Resource

from fixtures.mortgage.__main__ import credentials
from fixtures.mortgage.api import create_app
from fixtures.mortgage.protocol import CONTRACT, SSE, TIMING, UI, payment

SCHEMA = json.loads((Path(__file__).resolve().parents[1] / "fixtures/mortgage/contracts"
                     / "generative-ui.schema.json").read_bytes())
REGISTRY = Registry().with_resources([("urn:review:ui", Resource.from_contents(SCHEMA)),
                                      ("https://fixture.invalid/generative-ui.schema.json",
                                       Resource.from_contents(SCHEMA))])
MESSAGE = {"clientMessageId": "cm", "clientConversationId": "cc", "message": "测试零利率月供",
           "fixtureScenarioId": "mortgage-zero"}


def validate(name, body):
    Draft202012Validator({"$id": "https://fixture.invalid/openapi.yaml",
                          "components": CONTRACT["components"], "$ref": "#/components/schemas/" + name},
                         registry=REGISTRY).validate(body)


def headers(token, accept=UI):
    return {"Authorization": f"Bearer {token}", "Accept": accept, "Content-Type": UI}


def events(rid, lines):
    result = []
    event_id = None
    for line in lines:
        if line.startswith("id: "):
            event_id = line[4:]
        if line.startswith("data: "):
            frame = json.loads(line[6:])
            assert event_id == f"{rid}:{frame['seq']}"
            Draft7Validator({"$ref": "#/definitions/event", "definitions": SCHEMA["definitions"]}).validate(frame)
            result.append(frame)
    return result


@contextmanager
def localhost(app):
    # Supply an already-bound ephemeral socket; no port race and no interface other than loopback.
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        cfg = uvicorn.Config(app, log_level="error", proxy_headers=False, access_log=False)
        server = uvicorn.Server(cfg)
        thread = threading.Thread(target=server.run, kwargs={"sockets": [sock]}, daemon=True)
        thread.start()
        try:
            for _ in range(300):
                if server.started:
                    break
                thread.join(0.01)
            assert server.started
            with httpx.Client(base_url=f"http://127.0.0.1:{sock.getsockname()[1]}",
                              trust_env=False, timeout=5) as client:
                yield client
        finally:
            server.should_exit = True
            thread.join(5)
            assert not thread.is_alive()


def interaction(snap, principal, key):
    return {"clientInteractionId": key, "componentId": "loan", "operation": "recalculateMortgage",
            "expectedMessageVersion": snap["messageVersion"],
            "parameters": {"years": 10, "annualRate": 0, "principal": principal}}


def test_real_tcp_mortgage_disconnect_resume_interact_and_restart(tmp_path):
    grants = credentials(tmp_path)
    a = next(token for token, owner in grants.items() if owner == "A")
    b = next(token for token, owner in grants.items() if owner == "B")
    path = tmp_path / "fixture.sqlite"
    with localhost(create_app(grants, database=path, step_seconds=0.04)) as client:
        res = client.post("/v1/agent/messages", headers=headers(a), json=MESSAGE)
        assert res.status_code == 200 and res.headers["content-type"] == UI
        snap = res.json()
        validate("UiRunSnapshot", snap)
        rid, mid, cid = snap["runId"], snap["message"]["id"], snap["conversationId"]
        url = f"/v1/agent/runs/{rid}"
        with client.stream("GET", url + "/events", headers=headers(a, SSE)) as stream:
            assert stream.status_code == 200 and stream.headers["content-type"].startswith(SSE)
            lines = []
            for line in stream.iter_lines():
                lines.append(line)
                if line.startswith("data:") and json.loads(line[5:])["seq"] == 2:
                    break
        frames = events(rid, lines)
        assert [f["op"] for f in frames] == ["snapshot", "upsert"]
        tail = client.get(url + "/events?afterSeq=2", headers={**headers(a, SSE), "Last-Event-ID": rid + ":2"})
        assert [e["seq"] for e in events(rid, tail.text.splitlines())] == [3, 4]
        first = client.get(url, headers=headers(a)).json()
        assert first["status"] == "completed" and first["messageVersion"] == 2
        assert first["uiMessage"]["components"][1]["props"]["value"] == 1000
        assert "1000.00" in first["message"]["content"]
        assert client.post("/v1/agent/messages", json=MESSAGE, headers=headers(a)).json()["runId"] == rid
        assert client.post("/v1/agent/messages", json=dict(MESSAGE, message="other"), headers=headers(a)).status_code == 409
        endpoint = f"/v1/agent/messages/{mid}/interactions"
        for principal, key in [(60000, "i1"), (72000, "i2")]:
            req = interaction(first, principal, key)
            accepted = client.post(endpoint, headers=headers(a), json=req).json()
            new = accepted["runId"]
            assert new != first["runId"] and accepted["message"]["id"] == mid
            stream = client.get(f"/v1/agent/runs/{new}/events", headers=headers(a, SSE))
            frames = events(new, stream.text.splitlines())
            assert [f["op"] for f in frames] == ["snapshot", "upsert", "upsert", "complete"]
            final = client.get(f"/v1/agent/runs/{new}", headers=headers(a)).json()
            validate("UiRunSnapshot", final)
            loan, metric = final["uiMessage"]["components"]
            assert loan["id"] == "loan" and loan["props"]["principal"] == principal
            assert metric["id"] == "monthly" and metric["props"]["value"] == principal / 120
            assert final["uiMessage"]["id"] == mid and final["messageVersion"] == first["messageVersion"] + 1
            assert client.post(endpoint, headers=headers(a), json=req).json()["runId"] == new
            for changed in [dict(req, clientInteractionId="stale"), dict(req, parameters={**req["parameters"], "years": 20})]:
                assert client.post(endpoint, headers=headers(a), json=changed).status_code == 409
            first = final
        history = f"/v1/me/conversations/{cid}/messages"
        listing = "/v1/me/conversations"
        page = client.get(history + "?limit=1", headers=headers(a)).json()
        cursor = page["page"]["nextCursor"]
        last = client.get(history, params={"limit": 1, "cursor": cursor}, headers=headers(a)).json()
        assert last["items"] == [final]
        assert client.get(listing, params={"limit": 1, "cursor": cursor}, headers=headers(a, "application/json")).status_code == 409
        for method, route, accept, body in [
            ("GET", url, UI, None), ("GET", url + "/events", SSE, None),
            ("POST", url + "/cancel", UI, None), ("POST", endpoint, UI, req), ("GET", history, UI, None)
        ]:
            response = client.request(method, route, json=body, headers=headers(b, accept))
            assert response.status_code == 404
            validate("ErrorEnvelope", response.json())
        assert not client.get(listing, headers=headers(b, "application/json")).json()["items"]
        own = client.post("/v1/agent/messages", headers=headers(b), json=MESSAGE).json()
        assert own["conversationId"] != cid
    # New process-lifetime store and subject configuration, same local durable state.
    with localhost(create_app(credentials(tmp_path), database=path)) as reopened:
        page = reopened.get(history, headers=headers(a)).json()
        validate("UiHistoryPage", page)
        assert len(page["items"]) == 2 and page["items"][1] == final
        legacy = reopened.get(history, headers=headers(a, "application/json")).json()
        validate("MessagePage", legacy)
        assert legacy["items"][-1] == final["message"]
        assert reopened.get(url, headers=headers(a)).json()["messageVersion"] == 2


def test_terminal_cursor_deadline_and_retention_boundaries():
    now = [1700000000.]
    token = secrets.token_urlsafe()
    app = create_app({token: "A"}, clock=lambda: now[0], step_seconds=60)
    with TestClient(app) as c:
        h = headers(token)
        post = lambda body: c.post("/v1/agent/messages", json=body, headers=h).json()
        run = post(MESSAGE)
        rid = run["runId"]
        url = f"/v1/agent/runs/{rid}"
        for suffix, wire, code in [("?afterSeq=x", None, 400), ("", "foreign:1", 400),
                                   ("?afterSeq=0", rid + ":1", 400), ("?afterSeq=2", None, 409)]:
            auth = headers(token, SSE)
            if wire:
                auth["Last-Event-ID"] = wire
            assert c.get(url + "/events" + suffix, headers=auth).status_code == code
        now[0] += 60
        partial = c.get(url, headers=h).json()
        assert partial["lastSeq"] == 2 and partial["uiMessage"]["components"][0]["id"] == "loan"
        cancelled = c.post(url + "/cancel", headers=h).json()
        assert cancelled["status"] == "cancelled" and cancelled["error"] is None
        assert c.post(url + "/cancel", headers=h).json() == cancelled
        assert [e["op"] for e in events(rid, c.get(url + "/events?afterSeq=2", headers=headers(token, SSE)).text.splitlines())] == ["complete"]
        other = post(dict(MESSAGE, clientMessageId="second"))
        now[0] += TIMING["runDeadlineSeconds"]
        failed = c.get("/v1/agent/runs/" + other["runId"], headers=h).json()
        validate("UiRunSnapshot", failed)
        assert failed["status"] == "failed" and failed["error"] and failed["lastSeq"] == 2
        assert c.get(url, headers=h).json() == cancelled
        now[0] = 1700000060 + TIMING["eventRetentionSeconds"] - 1
        assert c.get(url + "/events", headers=headers(token, SSE)).status_code == 200
        now[0] += 1
        assert c.get(url + "/events", headers=headers(token, SSE)).status_code == 410
        assert c.get(url, headers=h).json() == cancelled
        now[0] = 1700000060 + TIMING["snapshotRetentionSeconds"]
        assert c.get(url, headers=h).status_code == 404
        assert c.post("/v1/agent/messages", json=MESSAGE, headers=h).status_code == 404


def test_admission_media_and_schema_validation():
    with TestClient(create_app({"synthetic-A": "A", "synthetic-denied": None}, step_seconds=0.005)) as c:
        h = headers("synthetic-A")
        for auth, status in [({}, 401), (headers("wrong"), 401), (headers("synthetic-denied"), 403)]:
            resp = c.post("/v1/agent/messages", headers={**h, "Authorization": "", **auth}, json=MESSAGE)
            assert resp.status_code == status
            validate("ErrorEnvelope", resp.json())
        catalog = c.get("/v1/agent/fixture-scenarios", headers=h).json()
        validate("UiScenarioList", catalog)
        assert [s["id"] for s in catalog["items"]] == ["mortgage-zero"]
        for media, accept, status in [(UI, "*/*", 406), (UI, UI + ";q=0", 406), ("text/plain", UI, 415)]:
            assert c.post("/v1/agent/messages", json=MESSAGE,
                          headers={**h, "Accept": accept, "Content-Type": media}).status_code == status
        legacy = {k: v for k, v in MESSAGE.items() if k != "fixtureScenarioId"}
        assert c.post("/v1/agent/messages", json=legacy).status_code == 503
        assert c.post("/v1/agent/messages", json=legacy, headers={"Authorization": "Bearer wrong"}).status_code == 401
        bad_context = {"id": "m", "role": "user", "content": "x", "createdAt": "not-a-timestamp"}
        for bad in [legacy, dict(MESSAGE, fixtureScenarioId="unknown"), dict(MESSAGE, model="test"),
                    dict(MESSAGE, context=[bad_context])]:
            assert c.post("/v1/agent/messages", json=bad, headers=h).status_code == 422
        snap = c.post("/v1/agent/messages", json=MESSAGE, headers=h).json()
        run = "/v1/agent/runs/" + snap["runId"]
        c.get(run + "/events", headers=headers("synthetic-A", SSE))
        snap = c.get(run, headers=h).json()
        req = interaction(snap, 60000, "i")
        endpoint = "/v1/agent/messages/" + snap["message"]["id"] + "/interactions"
        for key, value in [("years", 10.5), ("annualRate", 101), ("principal", -1), ("principal", True)]:
            assert c.post(endpoint, headers=h, json=dict(req, parameters={**req["parameters"], key: value})).status_code == 422
        assert c.post(endpoint, headers=h, json=dict(req, componentId="monthly")).status_code == 422
        c.app.state.subjects.pop("synthetic-A")
        assert c.get(run + "/events", headers=headers("synthetic-A", SSE)).status_code == 401


def test_racing_recalculations_only_one_new_run_and_idempotent_retry():
    token = secrets.token_urlsafe()
    with localhost(create_app({token: "A"}, step_seconds=.03)) as c:
        h = headers(token)
        snap = c.post("/v1/agent/messages", json=MESSAGE, headers=h).json()
        url = "/v1/agent/runs/" + snap["runId"]
        c.get(url + "/events", headers=headers(token, SSE))
        snap = c.get(url, headers=h).json()
        endpoint = "/v1/agent/messages/" + snap["message"]["id"] + "/interactions"
        requests = [interaction(snap, 60000, "first"), interaction(snap, 72000, "second")]
        with ThreadPoolExecutor(max_workers=2) as pool:
            responses = list(pool.map(lambda body: c.post(endpoint, json=body, headers=h), requests))
        codes = [resp.status_code for resp in responses]
        assert sorted(codes) == [200, 409]
        winner = codes.index(200)
        assert c.post(endpoint, json=requests[winner], headers=h).json()["runId"] == responses[winner].json()["runId"]


def test_heartbeat_and_revoke_open_stream(monkeypatch):
    assert TIMING["heartbeatIntervalSeconds"] == 15
    # Accelerate only the heartbeat in this test; the worker and socket are real.
    monkeypatch.setitem(TIMING, "heartbeatIntervalSeconds", .04)
    token = secrets.token_urlsafe()
    app = create_app({token: "A"}, step_seconds=60)
    with localhost(app) as c:
        snap = c.post("/v1/agent/messages", json=MESSAGE, headers=headers(token)).json()
        url = "/v1/agent/runs/" + snap["runId"]
        with c.stream("GET", url + "/events?afterSeq=1", headers=headers(token, SSE)) as stream:
            lines = stream.iter_lines()
            assert next(lines) == ": heartbeat"
            assert c.get(url, headers=headers(token)).json()["lastSeq"] == 1
            del app.state.subjects[token]
            assert not any(line.startswith("data:") for line in lines)
        assert c.get(url, headers=headers(token)).status_code == 401


@pytest.mark.parametrize("p,rate,years,expected", [
    ("350000", "4.75", 25, "1995.41"), ("123456.78", "5.125", 17, "907.83"),
    ("120.06", "0", 1, "10.01"), ("0", "6", 5, "0.00"),
    ("1000000000", "100", 50, "83333333.33")])
def test_fixture_monthly_v1(p, rate, years, expected):
    assert str(payment({"principal": Decimal(p), "annualRate": Decimal(rate), "years": years})) == expected
