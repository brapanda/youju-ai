"""Run against the disposable catalog seeded with --agent-catalog; no provider calls."""
import os

import pytest
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.main import app


@pytest.mark.skipif(os.getenv("YOUJU_MAP_FIXTURE_TEST") != "1" or not get_settings().test_fixtures_allowed,
                    reason="requires explicitly selected isolated map fixture catalog")
def test_map_filter_catalog():
    client = TestClient(app)
    base = {"transaction": "sale", "statuses": ["Active"], "category": "Freehold", "query": "Map Fixture"}
    bounds = {"southWest": {"latitude": 43.55, "longitude": -79.55},
              "northEast": {"latitude": 43.75, "longitude": -79.25}}

    def request(path, filters, extra, limit=100):
        body = {"selection": {"kind": "filters", "filters": {**base, **filters}}, **extra}
        cursor = None
        seen = set()
        items = []
        while True:
            res = client.post(path, json={**body, "page": {"limit": limit, **({"cursor": cursor} if cursor else {})}})
            assert res.status_code == 200, res.text
            page = res.json()
            items.extend(page["items"])
            if not page["page"]["hasMore"]:
                return items
            cursor = page["page"]["nextCursor"]
            assert cursor and cursor not in seen
            seen.add(cursor)

    def search(filters):
        return request("/v1/listings/search", filters, {})

    for window, slots in [(None, set(range(8))), ("today", {0}), ("tomorrow", {1}),
                          ("next7Days", {0, 1, 2}), ("anyUpcoming", {0, 1, 2, 3})]:
        results = search({"openHouse": window} if window else {})
        assert {r["listingId"] for r in results} == {f"TEST-MAP-{n:03}" for n in range(144) if n % 8 in slots}

    filters = {"bedroomCounts": [2, 5], "minBathrooms": 2, "minParkingSpaces": 2,
               "minPrice": "625000", "maxPrice": "1450000", "currency": "CAD", "openHouse": "anyUpcoming"}
    rows = search(filters)
    expected = {f"TEST-MAP-{n:03}" for n in range(144) if n % 8 < 4 and 10 <= n <= 120
                and (n % 36 % 7 in (2, 5, 6)) and 1 + (n % 36 // 3) % 6 >= 2
                and (n % 36 // 4 + n // 36) % 7 >= 2}
    assert expected and {r["listingId"] for r in rows} == expected
    high = request("/v1/map/listings", filters, {"bounds": bounds, "zoom": 20}, limit=3)
    assert {m["listing"]["listingId"] for m in high} == expected

    low = request("/v1/map/listings", {}, {"bounds": bounds, "zoom": 10}, limit=2)
    high = request("/v1/map/listings", {}, {"bounds": bounds, "zoom": 20})
    assert 0 < len(low) < len(high) == 144
    members = []
    for m in low:
        if m["kind"] == "listing":
            members.append(m["listing"]["id"])
        else:
            assert m["listingStatus"] == "Active"
            page = client.get(f"/v1/map/clusters/{m['id']}/listings", params={"limit": 100}).json()
            assert len(page["items"]) == m["count"]
            members.extend(r["id"] for r in page["items"])
    assert len(members) == len(set(members)) == 144
    assert set(members) == {m["listing"]["id"] for m in high}
