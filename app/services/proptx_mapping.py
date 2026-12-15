"""Field and value mapping for AMP/PropTx RESO records.

Defaults use field names present in the fetched $metadata. Value mappings use
the fetched Lookup dictionaries; anything outside these confirmed values is
left unmapped and skipped rather than guessed.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, timezone
from decimal import Decimal, InvalidOperation
from typing import Any

from sqlalchemy.orm import Session

from app.models.domain import ModuleConfig
from app.services.property_types import property_type_id, property_type_label

DEFAULT_FIELD_MAP: dict[str, str] = {
    "external_listing_id": "ListingKey",
    "listing_id_alt": "ListingId",
    "status": "StandardStatus",
    "contract_status": "ContractStatus",
    "transaction": "TransactionType",
    "category": "PropertyType",
    "subtype": "PropertySubType",
    "price": "ListPrice",
    "sold_price": "ClosePrice",
    "close_date": "CloseDate",
    "bedrooms": "BedroomsTotal",
    "bathrooms": "BathroomsTotalInteger",
    "building_area_total": "BuildingAreaTotal",
    "building_area_units": "BuildingAreaUnits",
    "living_area_range": "LivingAreaRange",
    "living_area_units": "LivingAreaUnits",
    "approximate_age": "ApproximateAge",
    "city_region": "CityRegion",
    "year_built": "YearBuilt",
    "latitude": "Latitude",
    "longitude": "Longitude",
    "street_number": "StreetNumber",
    "street_name": "StreetName",
    "street_suffix": "StreetSuffix",
    "unit_number": "UnitNumber",
    "city": "City",
    "postal_code": "PostalCode",
    "description": "PublicRemarks",
    "modification_timestamp": "ModificationTimestamp",
    "photos_change_timestamp": "PhotosChangeTimestamp",
    "media_change_timestamp": "MediaChangeTimestamp",
}

DEFAULT_STATUS_MAP: dict[str, str] = {
    "Active": "Active",
    "Active Under Contract": "Active",
    "Closed": "Sold",
    "Cancelled": "Delisted",
    "Expired": "Delisted",
    "Withdrawn": "Delisted",
}

DEFAULT_TRANSACTION_MAP: dict[str, str] = {
    "For Sale": "sale",
    "For Lease": "rent",
    "For Sub-Lease": "rent",
}

DEFAULT_CATEGORY_MAP: dict[str, str] = {
    "Residential Freehold": "Freehold",
    "Residential Condo & Other": "Condo",
    "Commercial": "Commercial",
}

CONFIG_KEY = "proptx.field_map"

# Only these supplier attributes are needed for the detail view. Preserve the
# original units, frequency and list values; no defaults or aggregation here.
DETAIL_SOURCE_FIELDS = (
    "GarageParkingSpaces", "ParkingSpaces", "ParkingTotal", "ParkingFeatures", "GarageType",
    "AssociationFee", "AssociationFeeFrequency", "AssociationFeeIncludes",
    "AssociationAmenities", "RentIncludes", "ListOfficeName", "ListingContractDate",
    "BedroomsAboveGrade", "BedroomsBelowGrade",
)


@dataclass(frozen=True)
class FieldMap:
    fields: dict[str, str]
    status: dict[str, str]
    transaction: dict[str, str]
    category: dict[str, str]


@dataclass
class ListingMapping:
    values: dict[str, Any]
    payload: dict[str, Any]
    skipped_reason: str | None = None


def load_field_map(session: Session) -> FieldMap:
    row = session.get(ModuleConfig, CONFIG_KEY)
    config = row.config if row is not None and row.enabled and isinstance(row.config, dict) else {}
    fields = dict(DEFAULT_FIELD_MAP)
    fields.update(config.get("fields", {}) or {})
    status = dict(DEFAULT_STATUS_MAP)
    status.update(config.get("status", {}) or {})
    transaction = dict(DEFAULT_TRANSACTION_MAP)
    transaction.update(config.get("transaction", {}) or {})
    category = dict(DEFAULT_CATEGORY_MAP)
    category.update(config.get("category", {}) or {})
    return FieldMap(fields, status, transaction, category)


def _value(row: dict[str, Any], field_map: FieldMap, key: str) -> Any:
    name = field_map.fields.get(key)
    return row.get(name) if name else None


def _text(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _decimal(value: Any) -> Decimal | None:
    if value is None:
        return None
    try:
        return Decimal(str(value))
    except (InvalidOperation, TypeError, ValueError):
        return None


def _integer(value: Any) -> int | None:
    if value is None:
        return None
    try:
        number = int(float(value))
    except (TypeError, ValueError):
        return None
    return number if number >= 0 else None


def _nonnegative(value: Any) -> Decimal | None:
    number = _decimal(value)
    return number if number is not None and number.is_finite() and number >= 0 else None


def _date(value: Any) -> date | None:
    try:
        return date.fromisoformat(str(value))
    except ValueError:
        return None


def _timestamp(value: Any) -> datetime | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo else parsed.replace(tzinfo=timezone.utc)


def map_property(row: dict[str, Any], field_map: FieldMap) -> ListingMapping:
    external_id = _text(_value(row, field_map, "external_listing_id"))
    if not external_id:
        return ListingMapping({}, {}, "missing ListingKey")

    raw_status = _text(_value(row, field_map, "status"))
    status = field_map.status.get(raw_status or "") if raw_status else None
    # The contract only exposes Active/Sold/Delisted. Unknown supplier statuses
    # are still stored verbatim (lower-cased) so a full AMP export is not
    # silently dropped; the API omits the status field because it is optional.
    stored_status = (status or raw_status or "unknown").lower()[:40]

    raw_transaction = _text(_value(row, field_map, "transaction"))
    transaction = field_map.transaction.get(raw_transaction or "") if raw_transaction else None
    if transaction is None:
        return ListingMapping({}, {}, f"unmapped transaction: {raw_transaction}")

    raw_category = _text(_value(row, field_map, "category"))
    # Category is optional in the contract. Keep unknown supplier categories in
    # the internal payload instead of dropping the entire listing.
    category = field_map.category.get(raw_category or "") if raw_category else None

    street_parts = [
        _text(_value(row, field_map, "street_number")),
        _text(_value(row, field_map, "street_name")),
        _text(_value(row, field_map, "street_suffix")),
    ]
    address_line = " ".join(part for part in street_parts if part) or None
    unit = _text(_value(row, field_map, "unit_number"))
    if unit and address_line:
        address_line = f"{unit} {address_line}"

    area = _nonnegative(_value(row, field_map, "building_area_total"))
    area_units = _text(_value(row, field_map, "building_area_units"))
    square_feet = None
    if area_units == "Square Feet" and area is not None and area <= 2147483647:
        if area == area.to_integral_value():
            square_feet = int(area)

    values: dict[str, Any] = {
        "external_listing_id": external_id,
        "listing_type": transaction,
        "status": stored_status,
        "address_line": address_line,
        "city": _text(_value(row, field_map, "city")),
        "postal_code": _text(_value(row, field_map, "postal_code")),
        "price": _nonnegative(_value(row, field_map, "price")),
        "close_price": _nonnegative(_value(row, field_map, "sold_price")),
        "close_date": _date(_value(row, field_map, "close_date")),
        "currency": "CAD",
        "bedrooms": _integer(_value(row, field_map, "bedrooms")),
        "bathrooms": _decimal(_value(row, field_map, "bathrooms")),
        "building_area_total": area,
        "building_area_units": area_units,
        "square_feet": square_feet,
        "living_area_range": _text(_value(row, field_map, "living_area_range")),
        "living_area_units": _text(_value(row, field_map, "living_area_units")),
        "city_region": _text(_value(row, field_map, "city_region")),
        "approximate_age": _text(_value(row, field_map, "approximate_age")),
        "year_built": _integer(_value(row, field_map, "year_built")),
        "latitude": _decimal(_value(row, field_map, "latitude")),
        "longitude": _decimal(_value(row, field_map, "longitude")),
        "description": _text(_value(row, field_map, "description")),
        "last_seen_at": _timestamp(_value(row, field_map, "modification_timestamp")),
        "source_url": None,
        "access_locked": (row.get("InternetEntireListingDisplayYN") is False
                          or row.get("InternetAddressDisplayYN") is False),
    }
    subtype = _text(_value(row, field_map, "subtype"))
    payload = {
        "detailSource": {k: row[k] for k in DETAIL_SOURCE_FIELDS if k in row},
        "category": category or raw_category,
        "transaction": transaction,
        "status": status or raw_status,
        "contractStatus": status,
        "sourceContractStatus": _text(_value(row, field_map, "contract_status")),
        "mlsStatus": _text(row.get("MlsStatus")),
        "subtype": subtype,
        "propertyTypeId": property_type_id(subtype),
        "propertyTypeLabel": property_type_label(subtype),
        "listingId": _text(_value(row, field_map, "listing_id_alt")),
        "sourceStatus": raw_status,
        # "Active Under Contract" means an offer was received but the listing
        # remains active. The contract has no dedicated status field, so keep
        # the flag in internal normalized_payload only.
        "underContract": raw_status == "Active Under Contract",
        "offerReceived": raw_status == "Active Under Contract",
        "sourceTransaction": raw_transaction,
        "sourceCategory": raw_category,
        "photosChangeTimestamp": _text(_value(row, field_map, "photos_change_timestamp")),
        "mediaChangeTimestamp": _text(_value(row, field_map, "media_change_timestamp")),
    }
    return ListingMapping(values, payload)
