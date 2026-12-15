"""Fetch AMP/PropTx OData $metadata to a readable local file.

The token stays in the root-owned env file and is never printed or written to
this output. The metadata itself is schema documentation, not a secret.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

import httpx

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402

DEFAULT_OUTPUT = Path("/tmp/opencode/proptx_metadata.json")


def main() -> int:
    settings = get_settings()
    if not settings.proptx_api_key:
        print("proptx_api_key=missing")
        return 2

    output = Path(os.getenv("PROPTX_METADATA_OUTPUT", str(DEFAULT_OUTPUT)))
    base = settings.proptx_base_url.rstrip("/")
    if not base.startswith("https://"):
        print("proptx_base_url must use https")
        return 2

    try:
        response = httpx.get(
            f"{base}/$metadata",
            headers={
                "Authorization": f"Bearer {settings.proptx_api_key}",
                "Accept": "application/json",
            },
            timeout=30.0,
            follow_redirects=False,
        )
    except httpx.HTTPError as exc:
        print(f"metadata_status=network_error ({type(exc).__name__})")
        return 1

    print(f"metadata_status={response.status_code}")
    if response.status_code != 200:
        retry_after = response.headers.get("X-Rate-Limit-Retry-After-Seconds")
        if retry_after:
            print(f"rate_limit_retry_after_seconds={retry_after}")
        print("token was rejected or is not authorized for this endpoint")
        return 1

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(response.text, encoding="utf-8")
    os.chmod(output, 0o644)
    sudo_uid = os.getenv("SUDO_UID")
    sudo_gid = os.getenv("SUDO_GID")
    if sudo_uid and sudo_gid:
        os.chown(output, int(sudo_uid), int(sudo_gid))

    print(f"metadata_file={output}")
    print(f"metadata_content_type={response.headers.get('content-type', '')}")
    print(f"metadata_bytes={len(response.content)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
