"""Generate readable PropTx/AMP field documentation.

Sources (in priority order):
1. Local JSON files produced by fetch_proptx_metadata.py/fetch_proptx_lookups.py
2. Database tables reso_field_metadata / reso_lookups (use --from-db)

No token, credentials, or listing payloads are read or written.
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

DEFAULT_METADATA = Path("/tmp/opencode/proptx_metadata.json")
DEFAULT_LOOKUPS = Path("/tmp/opencode/proptx_lookups.json")
DEFAULT_OUT = Path("docs/proptx")


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def entity_types(metadata: dict[str, Any]) -> dict[str, dict[str, Any]]:
    namespace = None
    for key, value in metadata.items():
        if isinstance(value, dict) and any(
            isinstance(v, dict) and v.get("$Kind") == "EntityType" for v in value.values()
        ):
            namespace = value
            break
    if namespace is None:
        raise ValueError("no OData namespace with EntityType definitions found")
    return {
        name: definition
        for name, definition in namespace.items()
        if isinstance(definition, dict) and definition.get("$Kind") == "EntityType"
    }


def field_rows(entities: dict[str, dict[str, Any]]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for resource, entity in sorted(entities.items()):
        keys = set(entity.get("$Key") or [])
        for field, definition in entity.items():
            if field.startswith("$") or field.startswith("@") or not isinstance(definition, dict):
                continue
            rows.append(
                {
                    "resource": resource,
                    "field": field,
                    "type": definition.get("$Type", ""),
                    "nullable": definition.get("$Nullable", True),
                    "max_length": definition.get("$MaxLength", ""),
                    "precision": definition.get("$Precision", ""),
                    "scale": definition.get("$Scale", ""),
                    "is_key": field in keys,
                    "lookup_name": definition.get("@RESO.OData.Metadata.LookupName", ""),
                    "annotations": json.dumps(
                        {k: v for k, v in definition.items() if k.startswith("@")},
                        ensure_ascii=False,
                        sort_keys=True,
                    ),
                }
            )
    return rows


def lookup_rows(lookups: dict[str, Any]) -> list[dict[str, Any]]:
    rows = []
    for item in lookups.get("value", []):
        if not isinstance(item, dict):
            continue
        rows.append(
            {
                "lookup_name": item.get("LookupName", ""),
                "lookup_value": item.get("LookupValue", ""),
                "legacy_odata_value": item.get("LegacyODataValue", ""),
                "lookup_status": item.get("LookupStatus", ""),
                "order": item.get("Order", ""),
            }
        )
    rows.sort(key=lambda r: (r["lookup_name"], str(r["order"]), r["lookup_value"]))
    return rows


def write_csv(path: Path, rows: list[dict[str, Any]], fieldnames: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def write_entities_md(
    path: Path,
    entities: dict[str, dict[str, Any]],
    lookups_by_name: dict[str, list[dict[str, Any]]],
    *,
    source_label: str,
) -> None:
    lines: list[str] = []
    lines.append("# PropTx/AMP Entity Field Documentation")
    lines.append("")
    lines.append(f"Generated from {source_label}. No token or listing data included.")
    lines.append("")
    lines.append("## Entities")
    lines.append("")
    for resource in sorted(entities):
        entity = entities[resource]
        keys = entity.get("$Key") or []
        field_count = sum(
            1
            for f, d in entity.items()
            if not f.startswith("$") and not f.startswith("@") and isinstance(d, dict)
        )
        lines.append(f"- [{resource}](#{resource.lower()}): {field_count} fields, keys={keys}")
    lines.append("")

    for resource in sorted(entities):
        entity = entities[resource]
        keys = set(entity.get("$Key") or [])
        lines.append(f"## {resource}")
        lines.append("")
        lines.append(f"- Keys: `{sorted(keys)}`")
        lines.append("")
        lines.append("| Field | Type | Nullable | MaxLength | Key | Lookup |")
        lines.append("|---|---|---:|---:|:---:|---|")
        for field, definition in entity.items():
            if field.startswith("$") or field.startswith("@") or not isinstance(definition, dict):
                continue
            lookup = definition.get("@RESO.OData.Metadata.LookupName", "")
            lookup_note = lookup
            if lookup and lookup in lookups_by_name:
                lookup_note = f"{lookup} ({len(lookups_by_name[lookup])} values)"
            elif lookup:
                lookup_note = f"{lookup} (values not fetched)"
            lines.append(
                f"| {field} | {definition.get('$Type','')} | {definition.get('$Nullable',True)} | "
                f"{definition.get('$MaxLength','')} | {'Y' if field in keys else ''} | {lookup_note} |"
            )
        lines.append("")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8")


def write_readme(
    path: Path,
    entities: dict[str, dict[str, Any]],
    rows: list[dict[str, Any]],
    lookup_rows_data: list[dict[str, Any]],
    *,
    source_label: str,
) -> None:
    lookup_names = sorted({r["lookup_name"] for r in lookup_rows_data})
    referenced_lookups = sorted({r["lookup_name"] for r in rows if r["lookup_name"]})
    missing = [name for name in referenced_lookups if name not in lookup_names]
    lines = [
        "# PropTx/AMP Data Dictionary",
        "",
        f"Generated from {source_label}.",
        "",
        "No tokens, credentials, or listing payloads are included.",
        "",
        "## Files",
        "",
        "- `entities.md` - human-readable entity/field tables",
        "- `fields.csv` - complete field dictionary (all entities/fields)",
        "- `lookups.csv` - fetched lookup values",
        "- `lookup-coverage.md` - referenced lookup names and fetch coverage",
        "",
        "## Summary",
        "",
        f"- Entities: {len(entities)}",
        f"- Fields: {len(rows)}",
        f"- Lookup values fetched: {len(lookup_rows_data)}",
        f"- Lookup names fetched: {len(lookup_names)}",
        f"- Lookup names referenced by metadata: {len(referenced_lookups)}",
        f"- Referenced lookups missing fetched values: {len(missing)}",
        "",
        "## Regenerate",
        "",
        "Local JSON files:",
        "",
        "```bash",
        ".venv/bin/python scripts/generate_proptx_docs.py \\",
        "  --metadata /tmp/opencode/proptx_metadata.json \\",
        "  --lookups /tmp/opencode/proptx_lookups.json \\",
        "  --out docs/proptx",
        "```",
        "",
        "Database metadata/lookups:",
        "",
        "```bash",
        "./deploy/run_python.sh scripts/generate_proptx_docs.py --from-db --out docs/proptx-db",
        "```",
        "",
    ]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8")


def write_lookup_coverage(
    path: Path, rows: list[dict[str, Any]], lookup_rows_data: list[dict[str, Any]]
) -> None:
    lookups_by_name: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in lookup_rows_data:
        lookups_by_name[row["lookup_name"]].append(row)
    referenced: dict[str, set[str]] = defaultdict(set)
    for row in rows:
        if row["lookup_name"]:
            referenced[row["lookup_name"]].add(row["resource"])

    lines = [
        "# Lookup Coverage",
        "",
        "Lookup names referenced by `$metadata` fields. Values marked 'missing' were not in the fetched lookup file; rerun `scripts/fetch_proptx_lookups.py`, which discovers names from `$metadata` automatically.",
        "",
        "| Lookup Name | Fetched Values | Referenced By Resources |",
        "|---|---:|---|",
    ]
    for name in sorted(referenced):
        values = lookups_by_name.get(name, [])
        resources = ", ".join(sorted(referenced[name]))
        lines.append(f"| {name} | {len(values) if values else 'missing'} | {resources} |")
    lines.append("")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8")


def rows_from_db() -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    from sqlalchemy import select

    from app.core.db import SessionLocal
    from app.models.domain import ResoFieldMetadata, ResoLookup

    with SessionLocal() as session:
        fields = session.scalars(
            select(ResoFieldMetadata).order_by(
                ResoFieldMetadata.resource_name, ResoFieldMetadata.field_name
            )
        ).all()
        lookups = session.scalars(
            select(ResoLookup).order_by(
                ResoLookup.lookup_name, ResoLookup.lookup_value
            )
        ).all()

    rows = []
    for field in fields:
        rows.append(
            {
                "resource": field.resource_name,
                "field": field.field_name,
                "type": field.data_type or "",
                "nullable": field.is_nullable,
                "max_length": (field.field_metadata or {}).get("$MaxLength", ""),
                "precision": (field.field_metadata or {}).get("$Precision", ""),
                "scale": (field.field_metadata or {}).get("$Scale", ""),
                "is_key": field.is_key,
                "lookup_name": (field.field_metadata or {}).get(
                    "@RESO.OData.Metadata.LookupName", ""
                ),
                "annotations": json.dumps(
                    field.field_metadata or {}, ensure_ascii=False, sort_keys=True
                ),
            }
        )
    lrows = []
    for lookup in lookups:
        lrows.append(
            {
                "lookup_name": lookup.lookup_name,
                "lookup_value": lookup.lookup_value,
                "legacy_odata_value": lookup.display_name or "",
                "lookup_status": "Active" if lookup.active else "Inactive",
                "order": (lookup.attributes or {}).get("order", ""),
            }
        )
    return rows, lrows


def entity_summary_from_rows(rows: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    grouped: dict[str, dict[str, Any]] = defaultdict(lambda: {"$Key": []})
    for row in rows:
        entity = grouped[row["resource"]]
        if row["is_key"]:
            entity["$Key"].append(row["field"])
        entity[row["field"]] = {
            "$Type": row["type"],
            "$Nullable": row["nullable"],
            "$MaxLength": row["max_length"],
            "@RESO.OData.Metadata.LookupName": row["lookup_name"],
        }
    return dict(grouped)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--metadata", type=Path, default=DEFAULT_METADATA)
    parser.add_argument("--lookups", type=Path, default=DEFAULT_LOOKUPS)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument(
        "--from-db",
        action="store_true",
        help="read field metadata/lookups from PostgreSQL instead of local JSON files",
    )
    args = parser.parse_args()

    if args.from_db:
        rows, lrows = rows_from_db()
        entities = entity_summary_from_rows(rows)
    else:
        if not args.metadata.exists():
            print(
                f"metadata not found: {args.metadata}. "
                "Run fetch_proptx_metadata.py or pass --from-db.",
                file=sys.stderr,
            )
            return 2
        metadata = load_json(args.metadata)
        lookups = load_json(args.lookups) if args.lookups.exists() else {"value": []}
        entities = entity_types(metadata)
        rows = field_rows(entities)
        lrows = lookup_rows(lookups)
    lookups_by_name: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in lrows:
        lookups_by_name[row["lookup_name"]].append(row)

    if args.from_db:
        source_label = "database `reso_field_metadata` / `reso_lookups` tables"
    else:
        source_label = (
            f"local JSON files `{args.metadata}` and `{args.lookups}`"
        )

    out: Path = args.out
    out.mkdir(parents=True, exist_ok=True)
    write_csv(out / "fields.csv", rows, [
        "resource", "field", "type", "nullable", "max_length", "precision", "scale",
        "is_key", "lookup_name", "annotations",
    ])
    write_csv(out / "lookups.csv", lrows, [
        "lookup_name", "lookup_value", "legacy_odata_value", "lookup_status", "order",
    ])
    write_entities_md(out / "entities.md", entities, lookups_by_name, source_label=source_label)
    write_lookup_coverage(out / "lookup-coverage.md", rows, lrows)
    write_readme(out / "README.md", entities, rows, lrows, source_label=source_label)

    print(f"entities={len(entities)}")
    print(f"fields={len(rows)}")
    print(f"lookup_values={len(lrows)}")
    print(f"out={out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
