"""Read-only probe: which AMP filters work for a Markham/Toronto sample batch.

Prints only HTTP outcomes, row counts, and OData error codes/messages. It never
prints the token, request headers, raw listing payloads, or media URLs.

Run with the root-owned env:
    ./deploy/run_python.sh scripts/probe_sample_filters.py
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.services.proptx_client import ProptxClient, ProptxError  # noqa: E402

PROPERTY_FILTERS = [
    None,
    "City eq 'Markham'",
    "City eq 'Toronto'",
    "City eq 'Markham' or City eq 'Toronto'",
    "StandardStatus eq 'Active'",
    "StandardStatus ne 'Active'",
    "StandardStatus eq 'Closed'",
    "StandardStatus eq 'Expired' or StandardStatus eq 'Withdrawn'",
    "City eq 'Markham' and StandardStatus eq 'Active'",
    "(City eq 'Markham' or City eq 'Toronto') and StandardStatus ne 'Active'",
    "TransactionType eq 'For Sale'",
    "contains(City,'Markham')",
    "startswith(City,'Mark')",
]

MEDIA_FILTERS = [
    None,
    "ResourceRecordKey eq '0'",
    "MediaKey eq '0'",
    "MediaType eq 'image/jpeg'",
    "ResourceName eq 'Property'",
]


def _probe(client: ProptxClient, resource: str, expression: str | None) -> None:
    params: dict[str, str] = {
        "$select": "ListingKey,City,StandardStatus" if resource == "Property" else "MediaKey",
        "$top": "1",
        "$orderby": (
            "ModificationTimestamp desc,ListingKey desc"
            if resource == "Property"
            else "ModificationTimestamp desc,MediaKey desc"
        ),
    }
    if expression is not None:
        params["$filter"] = expression
    label = expression or "<no filter>"
    try:
        payload = client.collection(resource, params)
        rows = payload.get("value", [])
        count = len(rows) if isinstance(rows, list) else -1
        print(f"{resource}: status=200 rows={count} filter={label}")
    except ProptxError as exc:
        print(f"{resource}: status=error filter={label}")
        print(f"  {type(exc).__name__}: {str(exc)[:240]}")


def main() -> int:
    try:
        client = ProptxClient()
    except ProptxError as exc:
        print(str(exc), file=sys.stderr)
        return 2

    for expression in PROPERTY_FILTERS:
        _probe(client, "Property", expression)
    for expression in MEDIA_FILTERS:
        _probe(client, "Media", expression)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
