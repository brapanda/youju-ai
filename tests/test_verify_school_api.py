from __future__ import annotations

import httpx

from scripts.verify_school_api import Probe


def test_probe_rejects_error_envelopes_with_null_arrays():
    def respond(request):
        return httpx.Response(404, json={"error": {
            "code": "NOT_FOUND", "message": "Missing", "requestId": "request-test",
            "retryable": False, "violations": None, "pendingDecisions": None,
        }})

    with httpx.Client(base_url="http://test", transport=httpx.MockTransport(respond)) as client:
        probe = Probe(client)
        assert probe.call("missing", "GET", "/school", schema="ErrorEnvelope",
                          status=404, code="NOT_FOUND") == {}
    assert probe.results == [{"check": "missing", "passed": False}]


def test_probe_checks_expected_error_code():
    def respond(request):
        return httpx.Response(422, json={"error": {
            "code": "INVALID_FILTER", "message": "Invalid", "requestId": "request-test",
            "retryable": False,
        }})

    with httpx.Client(base_url="http://test", transport=httpx.MockTransport(respond)) as client:
        probe = Probe(client)
        result = probe.call("invalid", "POST", "/search", schema="ErrorEnvelope",
                            status=422, code="INVALID_FILTER")
        assert result["error"]["code"] == "INVALID_FILTER"
        assert probe.call("wrong code", "POST", "/search", schema="ErrorEnvelope",
                          status=422, code="OTHER") == {}
    assert [r["passed"] for r in probe.results] == [True, False]


def test_listing_audit_never_counts_fixture_coordinates_as_real(monkeypatch):
    with httpx.Client(base_url="http://test") as client:
        probe = Probe(client)
        monkeypatch.setattr(probe, "call", lambda *args, **kwargs: {
            "items": [
                {"access": "public", "source": {"provider": "PropTx"},
                 "location": None},
                {"access": "public", "source": {"provider": "PropTx test fixtures"},
                 "location": {"latitude": 43.6, "longitude": -79.4}},
                {"access": "locked"},
            ],
            "page": {"hasMore": False},
        })
        counts = probe.audit_listings()
    assert counts["complete"] is True
    assert counts["fixtures"] == 1
    assert counts["real"] == 1
    assert counts["locked"] == 1
    assert counts["real_with_coordinates"] == 0
    assert counts["real_listing_map_ready"] is False


def test_listing_audit_reports_repeated_cursor_as_incomplete(monkeypatch):
    with httpx.Client(base_url="http://test") as client:
        probe = Probe(client)
        monkeypatch.setattr(probe, "call", lambda *args, **kwargs: {
            "items": [], "page": {"hasMore": True, "nextCursor": "same"},
        })
        counts = probe.audit_listings()
    assert counts["complete"] is False
    assert probe.results[-1] == {"check": "listing audit completed", "passed": False}
