from __future__ import annotations

import uuid
from collections import OrderedDict
from contextlib import nullcontext
from types import SimpleNamespace

import pytest

from app.repositories.listing_repository import by_ids
from app.api.errors import ApiError
from app.services import listing_service, map_service
from app.schemas.generated import Bounds, ListingSelection


class _Result:
    def all(self) -> list[object]:
        return []


class _CapturingSession:
    def __init__(self) -> None:
        self.sql = ""

    def scalar(self, statement: object) -> int:
        return 0

    def execute(self, statement: object) -> _Result:
        self.sql = str(statement.compile(compile_kwargs={"literal_binds": True}))
        return _Result()


def test_cluster_members_are_ordered_by_price_then_id() -> None:
    session = _CapturingSession()

    by_ids(
        session,  # type: ignore[arg-type]
        [str(uuid.uuid4())],
        subject=None,
        limit=20,
        offset=0,
    )

    assert "ORDER BY listings.price ASC NULLS LAST, listings.id ASC" in session.sql


def test_cluster_member_cursor_continues_only_its_own_cluster(monkeypatch):
    offsets = []

    def fetch(session, ids, *, subject, limit, offset):
        offsets.append(offset)
        return [], 2

    monkeypatch.setattr(listing_service, "_require_provider", lambda: None)
    monkeypatch.setattr(listing_service, "_session", nullcontext)
    monkeypatch.setattr(listing_service.listing_repository, "by_ids", fetch)
    for cid in ("first", "second"):
        context = {"operation": "map.cluster.listings", "subject": "anonymous", "clusterId": cid}
        snap = map_service._ClusterSnapshot(["a", "b"], map_service._fingerprint(context), float("inf"))
        monkeypatch.setitem(map_service._CLUSTERS, cid, snap)
    first = map_service.cluster_listings("first", subject=None, limit=1, cursor=None)
    cursor = first.page.model_dump(mode="json")["nextCursor"]
    assert cursor
    second = map_service.cluster_listings("first", subject=None, limit=1, cursor=cursor)
    assert second.page.model_dump(mode="json")["nextCursor"] is None
    with pytest.raises(ApiError) as err:
        map_service.cluster_listings("second", subject=None, limit=1, cursor=cursor)
    assert err.value.status_code == 409
    assert offsets == [0, 1]


def test_viewport_reclaims_old_cluster_snapshots_without_expiring_current_ones(monkeypatch):
    now = 0
    monkeypatch.setattr(map_service, "time", SimpleNamespace(monotonic=lambda: now))
    monkeypatch.setattr(map_service, "_CLUSTERS", OrderedDict())
    monkeypatch.setattr(map_service, "_threshold", lambda: 1)
    models = [SimpleNamespace(id=str(i), location=SimpleNamespace(latitude=43.7, longitude=-79.4))
              for i in range(2)]
    monkeypatch.setattr(listing_service, "public_listings", lambda *a, **kw: models)
    monkeypatch.setattr(listing_service, "by_ids", lambda ids, **kw: ids)
    bounds = Bounds.model_validate({"southWest": {"latitude": 43, "longitude": -80},
                                    "northEast": {"latitude": 44, "longitude": -79}})
    selection = ListingSelection.model_validate({"kind": "ids", "listingIds": ["0", "1"]})

    def pan():
        page = map_service.listing_map(selection, bounds, 11, subject=None, limit=20, cursor=None)
        return page.model_dump(mode="json")["items"][0]["id"]

    old = pan()
    now = map_service._CLUSTER_TTL_SECONDS
    valid = pan()
    assert map_service.cluster_listings(old, subject=None, limit=1, cursor=None) == ["0", "1"]
    now += 1
    newest = pan()
    assert list(map_service._CLUSTERS) == [valid, newest]
    assert map_service.cluster_listings(valid, subject=None, limit=1, cursor=None) == ["0", "1"]
    now += map_service._CLUSTER_TTL_SECONDS + 1
    with pytest.raises(ApiError) as err:
        map_service.cluster_listings(newest, subject=None, limit=1, cursor=None)
    assert err.value.status_code == 409
    assert not map_service._CLUSTERS
