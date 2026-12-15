"""Read-only AMP/PropTx token check. Prints no token, headers, or listing data."""
from __future__ import annotations

import sys
from pathlib import Path

import httpx

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402


def main() -> int:
    settings = get_settings()
    if not settings.proptx_api_key:
        print("proptx_api_key=missing")
        print("hint: printf '%s' \"$SECRET\" | ./deploy/set_env_secret.sh PROPTX_API_KEY")
        return 2

    base = settings.proptx_base_url.rstrip("/")
    if not base.startswith("https://"):
        print("proptx_base_url must use https")
        return 2

    print("proptx_api_key=configured")
    print(f"proptx_base_url={base}")
    try:
        response = httpx.get(
            f"{base}/$metadata",
            headers={
                "Authorization": f"Bearer {settings.proptx_api_key}",
                "Accept": "application/json",
            },
            timeout=20.0,
            follow_redirects=False,
        )
    except httpx.HTTPError as exc:
        print(f"metadata_status=network_error ({type(exc).__name__})")
        return 1

    print(f"metadata_status={response.status_code}")
    retry_after = response.headers.get("X-Rate-Limit-Retry-After-Seconds")
    if retry_after:
        print(f"rate_limit_retry_after_seconds={retry_after}")
    if response.status_code == 200:
        print(f"metadata_content_type={response.headers.get('content-type', '')}")
        print(f"metadata_bytes={len(response.content)}")
        return 0

    # Deliberately do not print response text: it may reflect the token scope.
    print("token was rejected or is not authorized for this endpoint")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
