from __future__ import annotations

from sqlalchemy import create_engine, select

from app.models.domain import Listing
from app.repositories.listing_repository import _apply_selection, _selection_root
from app.schemas.generated import FilterSelection, ListingSelection


def _selection() -> FilterSelection:
    return FilterSelection.model_validate(
        {"kind": "filters", "filters": {"transaction": "sale"}}
    )


def test_selection_root_accepts_wrapped_and_unwrapped_models() -> None:
    unwrapped = _selection()
    wrapped = ListingSelection.model_validate(
        {"kind": "filters", "filters": {"transaction": "sale"}}
    )

    assert _selection_root(unwrapped) is unwrapped
    assert _selection_root(wrapped).kind == "filters"


def test_apply_selection_accepts_wrapped_and_unwrapped_models() -> None:
    unwrapped = _selection()
    wrapped = ListingSelection.model_validate(
        {"kind": "filters", "filters": {"transaction": "sale"}}
    )

    counts: list[int] = []
    for selection in (unwrapped, wrapped):
        conditions: list[object] = []
        joins: set[str] = set()
        _apply_selection(selection, conditions, joins)  # type: ignore[arg-type]
        counts.append(len(conditions))

    assert counts[0] == counts[1]
    assert counts[0] > 0


def test_toronto_city_search_does_not_depend_on_words_in_remarks():
    engine = create_engine("sqlite://")
    with engine.begin() as db:
        db.exec_driver_sql("""CREATE TABLE listings (listing_type TEXT, status TEXT, city TEXT,
            normalized_payload JSON, address_line TEXT, description TEXT)""")
        db.exec_driver_sql("""INSERT INTO listings VALUES
            ('sale','active','Toronto','{}','1 Example Lane',NULL),
            ('sale','active',NULL,'{"municipalityName":"Toronto"}','2 Example Lane',NULL),
            ('sale','active','Markham','{}','3 Toronto Street','Near Toronto')""")
        for name in ("Toronto", "多伦多", "多倫多"):
            conditions = []
            selection = FilterSelection.model_validate({"kind":"filters","filters":{"transaction":"sale","query":name}})
            _apply_selection(selection, conditions, set())
            addresses = db.scalars(select(Listing.address_line).where(*conditions)).all()
            assert set(addresses) == {"1 Example Lane", "2 Example Lane"}
