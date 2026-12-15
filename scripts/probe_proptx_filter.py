"""Read-only probe of AMP/PropTx incremental filter syntax.

Prints only filter strings and OData error codes/messages. No token, headers,
or listing payloads are printed.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.services.proptx_client import ProptxClient, ProptxError  # noqa: E402

STAMP = "1970-01-01T00:00:00Z"
FILTERS = [
    None,
    "true",
    f"ModificationTimestamp gt {STAMP}",
    f"ModificationTimestamp ge {STAMP}",
    f"ModificationTimestamp gt {STAMP.replace('Z', '')}",
    f"(ModificationTimestamp gt {STAMP}) or (ModificationTimestamp eq {STAMP} and ListingKey gt '0')",
    f"ModificationTimestamp gt {STAMP} or (ModificationTimestamp eq {STAMP} and ListingKey gt '0')",
    "ListingKey gt '0'",
    f"ModificationTimestamp eq {STAMP}",
    "ListingKey eq '0'",
    "ModificationTimestamp gt datetime'1970-01-01T00:00:00'",
    "ModificationTimestamp gt datetimeoffset'1970-01-01T00:00:00Z'",
    f"cast(ModificationTimestamp,Edm.DateTimeOffset) gt {STAMP}",
    f"ModificationTimestamp gt cast('{STAMP}',Edm.DateTimeOffset)",
]


def main() -> int:
    client = ProptxClient()
    for index, expression in enumerate(FILTERS, start=1):
        params = {"$select": "ListingKey,ModificationTimestamp", "$top": "1"}
        if expression is not None:
            params["$filter"] = expression
        label = expression or "<no filter>"
        try:
            payload = client.collection("Property", params)
            rows = payload.get("value", [])
            print(f"probe_{index}_status=200 rows={len(rows) if isinstance(rows, list) else '?'} filter={label}")
        except ProptxError as exc:
            print(f"probe_{index}_status=error filter={label}")
            print(f"  {exc}")

    extra = [
        {
            "$select": "ListingKey,ModificationTimestamp",
            "$filter": f"ModificationTimestamp gt {STAMP}",
            "$orderby": "ModificationTimestamp,ListingKey",
            "$top": "1",
        },
        {
            "$select": "ListingKey,ModificationTimestamp",
            "$orderby": "ModificationTimestamp,ListingKey",
            "$top": "1",
        },
        {
            "$select": "ListingKey,ModificationTimestamp",
            "$orderby": "ModificationTimestamp desc,ListingKey desc",
            "$top": "1",
        },
    ]
    for index, params in enumerate(extra, start=len(FILTERS) + 1):
        try:
            payload = client.collection("Property", params)
            rows = payload.get("value", [])
            print(
                f"probe_{index}_status=200 rows={len(rows) if isinstance(rows, list) else '?'} "
                f"params={json.dumps(params, sort_keys=True)}"
            )
        except ProptxError as exc:
            print(f"probe_{index}_status=error params={json.dumps(params, sort_keys=True)}")
            print(f"  {exc}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
