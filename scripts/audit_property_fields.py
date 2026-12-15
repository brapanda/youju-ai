"""Count field coverage in stored Property snapshots. Output only aggregate JSON."""
from __future__ import annotations

import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

from sqlalchemy import select, text

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.core.db import SessionLocal
from app.models.domain import Listing, ResoFieldMetadata, ResoLookup, Source
from app.services.proptx_mapping import load_field_map, map_property
from scripts.seed_test_fixtures import require_test_database


def value_state(record, name):
    if name not in record:
        return "absent"
    value = record[name]
    if value is None:
        return "null"
    if value == [] or value == "":
        return "empty"
    if not isinstance(value, bool) and value == 0:
        return "zero"
    return "populated"


def report(session):
    require_test_database(session)
    source_id = session.scalar(select(Source.id).where(Source.code == "proptx-on"))
    if not source_id:
        raise SystemExit("missing sample source")
    fields = {
        row.field_name: row.field_metadata.get("@RESO.OData.Metadata.LookupName")
        for row in session.scalars(select(ResoFieldMetadata).where(
            ResoFieldMetadata.source_id == source_id, ResoFieldMetadata.resource_name == "Property"
        ))
        if row.field_metadata.get("$Kind") != "NavigationProperty"
    }
    dictionary = defaultdict(set)
    for name, value, legacy in session.execute(select(
        ResoLookup.lookup_name, ResoLookup.lookup_value, ResoLookup.display_name
    ).where(ResoLookup.source_id == source_id)):
        dictionary[name].add(value)
        if legacy:
            dictionary[name].add(legacy)
    coverage = {name: Counter() for name in fields}
    groups = defaultdict(Counter)
    unmatched_lookup_values = Counter()
    extra_fields = Counter()
    typed_mismatches = Counter()
    parking_mismatches = Counter()
    field_map = load_field_map(session)
    # The digest points to the exact current mapped version even if it is an
    # old snapshot seen again. Pre-upgrade rows use the last retained capture.
    stmt = text("""
        SELECT l.id, r.payload, r.checksum_sha256 FROM listings l
        LEFT JOIN LATERAL (
          SELECT payload, checksum_sha256 FROM provider_raw_records
          WHERE source_id=l.source_id AND resource_name='Property'
            AND external_key=l.external_listing_id
          ORDER BY (checksum_sha256=l.normalized_payload->>'propertySnapshot') DESC NULLS LAST,
                   captured_at DESC, id DESC LIMIT 1
        ) r ON true
        WHERE l.source_id=:source AND l.region_code='ON' AND lower(l.city) IN ('toronto','markham')
        ORDER BY l.id
    """)
    typed = ("price", "close_price", "close_date", "living_area_range", "living_area_units",
             "building_area_total", "building_area_units", "city_region", "approximate_age")
    important = ("ListPrice", "ClosePrice", "CloseDate", "LivingAreaRange", "BuildingAreaTotal",
                 "ApproximateAge", "CityRegion", "ParkingSpaces", "GarageParkingSpaces", "ParkingTotal")
    totals = Counter()
    # Stream bounded groups; never log a record, MLS key, dictionary value or private field value.
    result = session.execute(stmt, {"source": source_id}, execution_options={"yield_per": 64})
    for batch in result.partitions(64):
        listings = {l.id: l for l in session.scalars(select(Listing).where(
            Listing.id.in_([row.id for row in batch])
        ))}
        for row in batch:
            listing = listings[row.id]
            totals["sample_listings"] += 1
            if row.payload is None:
                totals["without_snapshot"] += 1
                continue
            record = row.payload
            totals["with_snapshot"] += 1
            if listing.normalized_payload.get("propertySnapshot") == row.checksum_sha256:
                totals["linked_current_snapshot"] += 1
            group = groups[f"{listing.listing_type}/{listing.status}"]
            group["records"] += 1
            for field in important:
                group[f"{field}.{value_state(record, field)}"] += 1
            for name, lookup in fields.items():
                state = value_state(record, name)
                coverage[name][state] += 1
                if lookup and state in {"populated", "zero"}:
                    value = record[name]
                    values = value if isinstance(value, list) else [value]
                    unmatched_lookup_values[name] += sum(str(v) not in dictionary[lookup] for v in values)
            extra_fields.update(k for k in record if k not in fields and not k.startswith("@"))
            mapped = map_property(record, field_map)
            if mapped.skipped_reason:
                totals["unmapped_snapshots"] += 1
            else:
                for name in typed:
                    if getattr(listing, name) != mapped.values[name]:
                        typed_mismatches[name] += 1
                stored = listing.normalized_payload.get("detailSource") or {}
                for name in ("ParkingSpaces", "GarageParkingSpaces", "ParkingTotal"):
                    if (name in stored) != (name in record) or stored.get(name) != record.get(name):
                        parking_mismatches[name] += 1
    referenced = {v for v in fields.values() if v}
    return {
        "source": "proptx-on", "cities": ["Markham", "Toronto"], "counts": totals,
        "metadata_fields": len(fields), "lookup_names_referenced": len(referenced),
        "missing_lookup_names": sorted(n for n in referenced if not dictionary[n]),
        "lookup_value_mismatches": {k: v for k, v in unmatched_lookup_values.items() if v},
        "typed_column_mismatches": typed_mismatches, "parking_mismatches": parking_mismatches,
        "by_transaction_status": groups,
        "fields": coverage, "other_returned_fields": extra_fields,
    }


if __name__ == "__main__":
    with SessionLocal() as session:
        session.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
        print(json.dumps(report(session), indent=2, sort_keys=True))
