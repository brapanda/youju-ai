"""Controlled property type dictionary for contract ListingOptions/filters.

Values are sourced from the confirmed PropTx PropertySubType lookup. IDs are
stable opaque-ish slugs derived from the subtype string; labels are the
provider display strings. No guessing from other providers.
"""
from __future__ import annotations

import re

KNOWN_PROPERTY_SUBTYPES: tuple[str, ...] = (
    "Att/Row/Townhouse",
    "Co-Ownership Apartment",
    "Co-op Apartment",
    "Commercial",
    "Commercial Retail",
    "Common Element Condo",
    "Condo Apartment",
    "Condo Townhouse",
    "Cottage",
    "Detached",
    "Detached Condo",
    "Duplex",
    "Farm",
    "Fourplex",
    "Industrial",
    "Investment",
    "Land",
    "Leasehold Condo",
    "Link",
    "Locker",
    "Lower Level",
    "MobileTrailer",
    "Modular Home",
    "Multiplex",
    "Office",
    "Other",
    "Parking Space",
    "Phased Condo",
    "Residential Condo & Other",
    "Residential Freehold",
    "Room",
    "Rural Residential",
    "Sale Of Business",
    "Semi-Detached ",
    "Semi-Detached Condo",
    "Shared Room",
    "Store W Apt/Office",
    "Timeshare",
    "Triplex",
    "Upper Level",
    "Vacant Land",
    "Vacant Land Condo",
)

_SLUG_RE = re.compile(r"[^a-z0-9]+")


def _normalize(value: str) -> str:
    return " ".join(value.strip().split())


def property_type_id(subtype: str | None) -> str | None:
    if not subtype:
        return None
    normalized = _normalize(subtype)
    slug = _SLUG_RE.sub("-", normalized.lower()).strip("-")
    return f"pt-{slug}" if slug else None


def property_type_label(subtype: str | None) -> str | None:
    if not subtype:
        return None
    normalized = _normalize(subtype)
    return normalized or None


def dictionary_entries() -> list[dict[str, object]]:
    entries: list[dict[str, object]] = []
    seen: set[str] = set()
    for subtype in KNOWN_PROPERTY_SUBTYPES:
        entry_id = property_type_id(subtype)
        label = property_type_label(subtype)
        if not entry_id or not label or entry_id in seen:
            continue
        seen.add(entry_id)
        # Contract DictionaryEntry.label is LocalizedText. The provider value
        # is English; no Chinese translation is invented.
        entries.append({"id": entry_id, "label": {"zh": None, "en": label}})
    return entries
