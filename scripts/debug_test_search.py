"""Diagnose the test listing search endpoint without printing credentials.

Run through deploy/run_python_test.sh. The report is redacted and written to a
normal-user-readable file so it can be inspected locally.
"""
from __future__ import annotations

import os
import re
import traceback
from pathlib import Path

from app.schemas.generated import ListingSearchRequest
from app.services.listing_service import search_listings

OUTPUT = Path("/tmp/opencode/test_search_debug.txt")
_DSN_RE = re.compile(r"://[^\s/@]+@")


def _redact(value: str) -> str:
    return _DSN_RE.sub("://***@", value)


def main() -> int:
    try:
        request = ListingSearchRequest.model_validate(
            {"selection": {"kind": "filters", "filters": {"transaction": "sale"}}}
        )
        result = search_listings(
            request.selection.root, subject=None, limit=20, cursor=None
        )
        report = "STATUS=ok\n" + result.model_dump_json(indent=2, warnings=False)
        status = "ok"
    except Exception as exc:  # diagnostic only; report is redacted
        report = "\n".join(
            [
                "STATUS=error",
                f"TYPE={type(exc).__name__}",
                f"MESSAGE={_redact(str(exc))}",
                "TRACEBACK_BEGIN",
                _redact(traceback.format_exc()),
                "TRACEBACK_END",
            ]
        )
        status = "error"

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(report, encoding="utf-8")
    os.chmod(OUTPUT, 0o644)
    sudo_uid = os.getenv("SUDO_UID")
    sudo_gid = os.getenv("SUDO_GID")
    if sudo_uid and sudo_gid:
        os.chown(OUTPUT, int(sudo_uid), int(sudo_gid))

    print(f"debug_status={status}")
    print(f"debug_file={OUTPUT}")
    return 0 if status == "ok" else 1


if __name__ == "__main__":
    raise SystemExit(main())
