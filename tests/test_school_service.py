from __future__ import annotations

from contextlib import nullcontext
from types import SimpleNamespace

from app.schemas.generated import ListingFilters
from app.services import listing_service, school_service


def test_scores_use_self_computed_0_to_10_index() -> None:
    row = SimpleNamespace(
        eqao_avg5_rating=7.5,
        latest_rating=8.25,
        latest_year="2024-25",
    )
    scores = school_service._scores(row)
    assert [score.scale for score in scores] == ["0-10 index", "0-10 index"]
    assert [score.value for score in scores] == [7.5, 8.25]
    assert scores[1].year == 2024


def test_rank_prefers_qualified_ranking_when_available() -> None:
    row = SimpleNamespace(
        qualified=True,
        rank_province_qualified=120,
        rank_province=400,
        level="elementary",
    )
    rank = school_service._rank(row)
    assert rank["position"] == 120
    assert "qualified" in rank["scope"]
    assert "elementary" in rank["scope"]
    assert rank["source"]["provider"] == "Youju (self-computed from EQAO results)"


def test_rank_falls_back_to_all_rated_schools() -> None:
    row = SimpleNamespace(
        qualified=False,
        rank_province_qualified=None,
        rank_province=2500,
        level="secondary",
    )
    rank = school_service._rank(row)
    assert rank["position"] == 2500
    assert rank["scope"] == "Ontario · secondary · all rated schools"


def test_unknown_rank_stays_null() -> None:
    row = SimpleNamespace(
        qualified=None,
        rank_province_qualified=None,
        rank_province=None,
        level=None,
    )
    assert school_service._rank(row) is None


def test_school_listing_conversion_does_not_make_default_radius_explicit(monkeypatch):
    monkeypatch.setattr(school_service, "_session", lambda: nullcontext(None))
    monkeypatch.setattr(school_service.school_repository, "get", lambda *_: object())
    monkeypatch.setattr(
        school_service.school_repository, "boundary_wkt",
        lambda *_: "POLYGON((-80 43,-79 43,-79 44,-80 43))",
    )
    sentinel = object()

    def search(selection, **kwargs):
        assert "radiusKm" not in selection.root.filters.model_fields_set
        listing_service._validate_geographic_filters(selection)
        assert kwargs["school_boundary_wkt"].startswith("POLYGON")
        return sentinel

    monkeypatch.setattr(listing_service, "search_listings", search)
    assert school_service.search_school_listings(
        "835536", ListingFilters(transaction="sale"), subject=None, limit=20, cursor=None,
    ) is sentinel
