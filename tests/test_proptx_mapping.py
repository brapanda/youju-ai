from __future__ import annotations

from datetime import date, datetime, timezone
from decimal import Decimal

import httpx
import pytest

from app.services import proptx_client as client_module
from app.services.proptx_client import ProptxForbidden
from app.models.domain import ModuleConfig
from app.services.proptx_adapter import (
    DEFAULT_RESOURCES,
    RESOURCE_CONFIG_KEY,
    _is_newer,
    _params,
    active_resources,
)
from app.services.proptx_mapping import DEFAULT_FIELD_MAP, FieldMap, map_property


@pytest.fixture()
def field_map() -> FieldMap:
    return FieldMap(
        fields=dict(DEFAULT_FIELD_MAP),
        status={
            "Active": "Active",
            "Active Under Contract": "Active",
            "Closed": "Sold",
            "Cancelled": "Delisted",
            "Expired": "Delisted",
            "Withdrawn": "Delisted",
        },
        transaction={"For Sale": "sale", "For Lease": "rent"},
        category={"Residential Freehold": "Freehold", "Commercial": "Commercial"},
    )


def _property_row(**overrides: object) -> dict[str, object]:
    row: dict[str, object] = {
        "ListingKey": "LK-1",
        "ListingId": "MLS-1",
        "StandardStatus": "Closed",
        "TransactionType": "For Sale",
        "PropertyType": "Residential Freehold",
        "PropertySubType": "Detached",
        "ListPrice": 1250000.0,
        "ClosePrice": 1200000.0,
        "BedroomsTotal": 4,
        "BathroomsTotalInteger": 3,
        "BuildingAreaTotal": 2100.0,
        "YearBuilt": 2018,
        "Latitude": 43.65,
        "Longitude": -79.38,
        "StreetNumber": "10",
        "StreetName": "King",
        "StreetSuffix": "St",
        "UnitNumber": None,
        "City": "Toronto",
        "PostalCode": "M5V 1A1",
        "PublicRemarks": "Test listing",
        "ModificationTimestamp": "2026-01-02T03:04:05Z",
    }
    row.update(overrides)
    return row


def test_maps_confirmed_lookup_values(field_map: FieldMap) -> None:
    mapped = map_property(_property_row(), field_map)
    assert mapped.skipped_reason is None
    assert mapped.values["external_listing_id"] == "LK-1"
    assert mapped.values["listing_type"] == "sale"
    assert mapped.values["status"] == "sold"
    assert mapped.values["address_line"] == "10 King St"
    assert mapped.values["price"] == 1250000
    assert mapped.payload["category"] == "Freehold"
    assert mapped.values["last_seen_at"] == datetime(
        2026, 1, 2, 3, 4, 5, tzinfo=timezone.utc
    )


def test_active_under_contract_stays_active_with_internal_flag(
    field_map: FieldMap,
) -> None:
    mapped = map_property(
        _property_row(StandardStatus="Active Under Contract"), field_map
    )
    assert mapped.skipped_reason is None
    assert mapped.values["status"] == "active"
    assert mapped.payload["sourceStatus"] == "Active Under Contract"
    assert mapped.payload["underContract"] is True
    assert mapped.payload["offerReceived"] is True


def test_truly_unmapped_status_is_kept_for_full_exports(
    field_map: FieldMap,
) -> None:
    mapped = map_property(_property_row(StandardStatus="Some New Status"), field_map)
    assert mapped.skipped_reason is None
    assert mapped.values["status"] == "some new status"
    assert mapped.payload["sourceStatus"] == "Some New Status"
    assert mapped.payload["contractStatus"] is None


def test_missing_listing_key_is_skipped(field_map: FieldMap) -> None:
    mapped = map_property(_property_row(ListingKey=None), field_map)
    assert mapped.skipped_reason == "missing ListingKey"


@pytest.mark.parametrize("transaction", ["For Sale", "For Lease"])
def test_close_facts_are_independent_of_asking_price(field_map, transaction):
    values = map_property(_property_row(ListPrice=None, ClosePrice="1250.25",
                                        CloseDate="2026-11-28", TransactionType=transaction),
                          field_map).values
    assert values["price"] is None
    assert values["close_price"] == Decimal("1250.25")
    assert values["close_date"] == date(2026, 11, 28)
    active = map_property(_property_row(StandardStatus="Active", ClosePrice=None), field_map)
    assert active.values["price"] == 1250000 and active.values["close_price"] is None
    assert active.values["close_date"] is None


def test_area_age_region_and_parking_keep_source_meaning(field_map):
    row = _property_row(BuildingAreaTotal=95.75, BuildingAreaUnits="Square Meters",
                        LivingAreaRange="1000-1199", LivingAreaUnits="Square Feet",
                        ApproximateAge="6-10", CityRegion="Downtown",
                        ParkingSpaces=0, GarageParkingSpaces=None, ParkingTotal=1)
    mapped = map_property(row, field_map)
    assert mapped.values["building_area_total"] == Decimal("95.75")
    assert mapped.values["square_feet"] is None
    assert mapped.values["living_area_range"] == "1000-1199"
    assert mapped.values["living_area_units"] == "Square Feet"
    assert mapped.values["approximate_age"] == "6-10"
    assert mapped.values["city_region"] == "Downtown"
    assert mapped.payload["detailSource"] == {
        "ParkingSpaces": 0, "GarageParkingSpaces": None, "ParkingTotal": 1,
    }
    for resource in ("Property", "Lookup"):
        assert "$select" not in _params(resource, datetime.now(timezone.utc), "0", 10)


@pytest.mark.parametrize(("garage", "expected"), [("2", 2), ("0", 0), ("1-2", None), (None, None)])
def test_detail_parking_and_internal_attributes(field_map, garage, expected):
    from types import SimpleNamespace
    from app.services import listing_service

    provider = _property_row(
        GarageParkingSpaces=garage, ParkingSpaces=0, ParkingTotal=3,
        AssociationFee=0, AssociationAmenities=["Gym"], RentIncludes=["Water"],
        PrivateRemarks="agent only", ListOfficeName="Sample Office", GarageType="Attached",
        ClosePrice=650000, CloseDate="2026-04-12", ListingContractDate="2026-02-03",
        City="Markham", CityRegion="Unionville", PostalCode="L3R 0A1",
        BedroomsAboveGrade=3, BedroomsBelowGrade=0,
    )
    mapped = map_property(provider, field_map)
    source = mapped.payload["detailSource"]
    assert source["AssociationFee"] == 0 and source["AssociationAmenities"] == ["Gym"]
    assert source["RentIncludes"] == ["Water"] and "PrivateRemarks" not in source
    listing = SimpleNamespace(**mapped.values, id="sample-id",
                              normalized_payload=mapped.payload, updated_at=None)
    row = (listing, SimpleNamespace(provider="AMP"))
    detail = listing_service._detail(row)
    assert detail.garageSpaces == expected
    assert detail.parkingSpaces == 0
    assert detail.description is None
    card = listing_service._public(row)
    assert card.parkingSpaces == 0 and card.parkingTotal == 3
    assert card.garage == "Attached" and card.garageSpaces == expected
    assert card.officeName == "Sample Office" and card.listingId == provider.get("ListingId")
    out = card.model_dump(mode="json")
    assert (out["closePrice"], out["closeDate"], out["listingDate"]) == (650000, "2026-04-12", "2026-02-03")
    assert (card.city, card.cityRegion, card.postalCode) == ("Markham", "Unionville", "L3R 0A1")
    assert (out["bedroomsAboveGrade"], out["bedroomsBelowGrade"]) == (3, 0)


def test_replication_uses_descending_order_without_filter() -> None:
    params = _params(
        "Property", datetime(2026, 1, 1, tzinfo=timezone.utc), "LK-9", 100
    )
    assert "$filter" not in params
    assert params["$orderby"] == "ModificationTimestamp desc,ListingKey desc"
    assert params["$top"] == "100"


def test_is_newer_uses_timestamp_then_key() -> None:
    cursor_time = datetime(2026, 1, 1, tzinfo=timezone.utc)
    assert _is_newer(
        datetime(2026, 1, 2, tzinfo=timezone.utc), "A", cursor_time, "ZZZ"
    )
    assert _is_newer(cursor_time, "ZZZ2", cursor_time, "ZZZ")
    assert not _is_newer(cursor_time, "ZZZ", cursor_time, "ZZZ")
    assert not _is_newer(cursor_time, "AAA", cursor_time, "ZZZ")
    assert not _is_newer(
        datetime(2025, 12, 31, tzinfo=timezone.utc), "ZZZ2", cursor_time, "ZZZ"
    )


class _FakeSession:
    def __init__(self, row: ModuleConfig | None) -> None:
        self.row = row

    def get(self, _model: object, key: str) -> ModuleConfig | None:
        return self.row if key == RESOURCE_CONFIG_KEY else None


def test_active_resources_defaults_to_confirmed_feeds() -> None:
    assert active_resources(_FakeSession(None)) == DEFAULT_RESOURCES


def test_active_resources_filters_unknown_names() -> None:
    row = ModuleConfig(
        key=RESOURCE_CONFIG_KEY,
        config={"resources": ["Property", "Bogus"]},
        enabled=True,
    )
    assert active_resources(_FakeSession(row)) == ["Property"]


def test_client_refuses_urls_outside_controlled_endpoint() -> None:
    client = client_module.ProptxClient(
        base_url="https://query.ampre.ca/odata/", api_key="unit-test-only"
    )
    with pytest.raises(client_module.ProptxError, match="outside the configured provider"):
        client.get_json("https://evil.example/collect")


def test_client_raises_forbidden_for_denied_feed(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    response = httpx.Response(
        403,
        json={"error": {"code": "1109", "message": "Feed does not include HistoryTransactional resource"}},
    )
    monkeypatch.setattr(client_module.httpx, "get", lambda *a, **k: response)
    client = client_module.ProptxClient(
        base_url="https://query.ampre.ca/odata/", api_key="unit-test-only"
    )
    with pytest.raises(ProptxForbidden) as excinfo:
        client.collection("HistoryTransactional", {"$top": "1"})
    assert excinfo.value.code == "1109"
    assert "HistoryTransactional" in excinfo.value.message


def test_client_translates_rate_limit_header(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    response = httpx.Response(
        429, headers={"X-Rate-Limit-Retry-After-Seconds": "7"}
    )
    monkeypatch.setattr(client_module.httpx, "get", lambda *a, **k: response)
    client = client_module.ProptxClient(
        base_url="https://query.ampre.ca/odata/", api_key="unit-test-only"
    )
    with pytest.raises(client_module.ProptxRateLimited) as excinfo:
        client.collection("Property", {"$top": "1"})
    assert excinfo.value.retry_after == 7
