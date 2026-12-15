"""Run one bounded AMP/PropTx sync batch per selected resource.

Uses the root-owned env token via deploy/run_python.sh. Prints only counters;
never prints the token, Authorization headers, or raw listing payloads.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.db import SessionLocal  # noqa: E402
from app.services.proptx_adapter import (  # noqa: E402
    RESOURCE_FIELDS,
    active_resources,
    import_metadata,
    sync_resource,
)
from app.services.proptx_client import ProptxClient, ProptxError, ProptxRateLimited  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--resources", default=None)
    parser.add_argument("--batch-size", type=int, default=100)
    parser.add_argument("--max-batches", type=int, default=1)
    parser.add_argument("--source", default="proptx-on")
    parser.add_argument("--region", default="ON")
    parser.add_argument("--skip-metadata", action="store_true")
    parser.add_argument(
        "--backfill",
        action="store_true",
        help="walk older history with a separate cursor; live incremental cursor is unchanged",
    )
    args = parser.parse_args()

    try:
        client = ProptxClient()
    except ProptxError as exc:
        print(str(exc), file=sys.stderr)
        return 2

    try:
        with SessionLocal() as session:
            if args.resources:
                resources = [
                    name.strip() for name in args.resources.split(",") if name.strip()
                ]
            else:
                resources = active_resources(session)
            unknown = [name for name in resources if name not in RESOURCE_FIELDS]
            if unknown:
                print(f"unknown resources: {','.join(unknown)}", file=sys.stderr)
                return 2

            if not args.skip_metadata:
                fields = import_metadata(
                    session, client, source_code=args.source, region_code=args.region
                )
                print(f"metadata_fields={fields}")
            for resource in resources:
                stats = sync_resource(
                    session,
                    client,
                    resource,
                    batch_size=args.batch_size,
                    max_batches=args.max_batches,
                    source_code=args.source,
                    region_code=args.region,
                    backfill=args.backfill,
                )
                print(json.dumps(stats, ensure_ascii=False, sort_keys=True))
    except ProptxRateLimited as exc:
        print(f"provider_rate_limited retry_after_seconds={exc.retry_after}", file=sys.stderr)
        return 3
    except ProptxError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    except RuntimeError as exc:
        print(str(exc), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
