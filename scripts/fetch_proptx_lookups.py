"""Fetch AMP/PropTx Lookup values to a readable local file.

Tries a selective query first, then falls back to simpler OData queries if the
server rejects $select/$orderby. No token is written to disk or stdout; only
dictionary/schema values and safe OData error messages are printed.
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path
from typing import Any

import httpx

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402

DEFAULT_METADATA = Path("/tmp/opencode/proptx_metadata.json")
DEFAULT_OUTPUT = Path("/tmp/opencode/proptx_lookups.json")
MAX_PAGES = 200


def discover_lookup_names(metadata_path: Path) -> set[str] | None:
    if not metadata_path.exists():
        return None
    try:
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    except Exception:
        return None
    names: set[str] = set()

    def walk(x: Any) -> None:
        if isinstance(x, dict):
            for k, v in x.items():
                if k == "@RESO.OData.Metadata.LookupName" and isinstance(v, str):
                    names.add(v)
                walk(v)
        elif isinstance(x, list):
            for i in x:
                walk(i)

    walk(metadata)
    return names or None


def _print_error(response: httpx.Response) -> None:
    try:
        body: Any = response.json()
        error = body.get("error", {}) if isinstance(body, dict) else {}
        code = str(error.get("code", ""))[:120]
        message = str(error.get("message", ""))[:300]
        if code or message:
            print(f"odata_error_code={code}")
            print(f"odata_error_message={message}")
    except ValueError:
        pass
    retry_after = response.headers.get("X-Rate-Limit-Retry-After-Seconds")
    if retry_after:
        print(f"rate_limit_retry_after_seconds={retry_after}")


def main() -> int:
    settings = get_settings()
    if not settings.proptx_api_key:
        print("proptx_api_key=missing")
        return 2

    output = Path(os.getenv("PROPTX_LOOKUPS_OUTPUT", str(DEFAULT_OUTPUT)))
    metadata_path = Path(os.getenv("PROPTX_METADATA_OUTPUT", str(DEFAULT_METADATA)))
    requested_names = os.getenv("PROPTX_LOOKUP_NAMES", "").strip()
    if requested_names:
        allowed_names: set[str] | None = {n.strip() for n in requested_names.split(",") if n.strip()}
    else:
        allowed_names = None
    referenced_names = discover_lookup_names(metadata_path) or set()

    base = settings.proptx_base_url.rstrip("/")
    if not base.startswith("https://"):
        print("proptx_base_url must use https")
        return 2

    if allowed_names is None:
        print("lookup_name_filter=disabled (fetching all lookups)")
    else:
        print(f"lookup_name_filter_count={len(allowed_names)}")

    headers = {
        "Authorization": f"Bearer {settings.proptx_api_key}",
        "Accept": "application/json",
    }
    attempts: list[dict[str, str] | None] = [
        None,
        {"$top": "1000"},
    ]

    start_url = f"{base}/Lookup"
    params: dict[str, str] | None = None
    for index, attempt in enumerate(attempts, start=1):
        try:
            response = httpx.get(
                start_url,
                params=attempt,
                headers=headers,
                timeout=30.0,
                follow_redirects=False,
            )
        except httpx.HTTPError as exc:
            print(f"lookup_attempt_{index}_status=network_error ({type(exc).__name__})")
            return 1

        print(f"lookup_attempt_{index}_status={response.status_code}")
        if response.status_code == 200:
            params = attempt
            break
        if response.status_code == 400:
            _print_error(response)
            continue
        return 1
    else:
        print("lookup_query_failed")
        return 1

    selected: list[dict[str, object]] = []
    url: str | None = start_url
    pages = 0
    try:
        while url and pages < MAX_PAGES:
            response = httpx.get(
                url,
                params=params,
                headers=headers,
                timeout=30.0,
                follow_redirects=False,
            )
            pages += 1
            print(f"lookup_page_{pages}_status={response.status_code}")
            if response.status_code != 200:
                _print_error(response)
                return 1

            payload = response.json()
            if not isinstance(payload, dict):
                print("unexpected Lookup response shape")
                return 1
            for row in payload.get("value", []):
                if not isinstance(row, dict):
                    continue
                if allowed_names is None or row.get("LookupName") in allowed_names:
                    selected.append(row)

            next_link = payload.get("@odata.nextLink")
            if not next_link:
                break
            if not isinstance(next_link, str) or not next_link.startswith(f"{base}/"):
                print("lookup_next_link_outside_provider")
                return 1
            url = str(next_link)
            params = None
        else:
            print("lookup_page_limit_reached")
            return 1
    except httpx.HTTPError as exc:
        print(f"lookup_status=network_error ({type(exc).__name__})")
        return 1

    selected_names = {
        str(row.get("LookupName")) for row in selected if row.get("LookupName")
    }
    result: dict[str, Any] = {"@odata.count": len(selected), "value": selected}
    expected_names = referenced_names if allowed_names is None else allowed_names
    if expected_names:
        missing_names = sorted(expected_names - selected_names)
        result["lookupNamesRequested"] = sorted(expected_names)
        result["lookupNamesWithValues"] = sorted(selected_names)
        result["lookupNamesMissing"] = missing_names
        print(f"lookup_names_discovered={len(expected_names)}")
        print(f"lookup_names_with_values={len(selected_names)}")
        print(f"lookup_names_missing={len(missing_names)}")

    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    os.chmod(output, 0o644)
    sudo_uid = os.getenv("SUDO_UID")
    sudo_gid = os.getenv("SUDO_GID")
    if sudo_uid and sudo_gid:
        os.chown(output, int(sudo_uid), int(sudo_gid))

    print(f"lookup_file={output}")
    print(f"lookup_count={len(selected)}")
    print(f"lookup_pages={pages}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
