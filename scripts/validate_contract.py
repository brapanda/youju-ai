"""Validate that the vendored contract exists and report its immutable version."""
from __future__ import annotations

import hashlib
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402


def main() -> int:
    settings = get_settings()
    contract = settings.openapi_path
    if not contract.is_absolute():
        contract = Path(__file__).resolve().parent.parent / contract
    if not contract.exists():
        print(f"contract not found: {contract}", file=sys.stderr)
        return 2

    raw = contract.read_bytes()
    doc = yaml.safe_load(raw)
    if not isinstance(doc, dict) or "openapi" not in doc:
        print("contract is not an OpenAPI document", file=sys.stderr)
        return 3

    digest = hashlib.sha256(raw).hexdigest()
    print(f"path={contract}")
    print(f"openapi={doc['openapi']}")
    print(f"version={doc.get('info', {}).get('version')}")
    print(f"upstream_base_commit={settings.openapi_commit}")
    print(f"sha256={digest}")
    if settings.openapi_sha256 and settings.openapi_sha256 != "CHANGE_ME":
        if digest != settings.openapi_sha256:
            print("contract sha256 does not match the recorded version", file=sys.stderr)
            return 4
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
