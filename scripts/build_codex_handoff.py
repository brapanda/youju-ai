"""Build a clean zip for the Windows Codex frontend session.

Contains only the contract, version record, handoff notes, and generated
schema models. No env files, tokens, database URLs, or listing payloads.
"""
from __future__ import annotations

import os
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = Path("/tmp/opencode/youju-codex-handoff.zip")

FILES = [
    ("contracts/openapi.yaml", "contracts/openapi.yaml"),
    ("contracts/CONTRACT_VERSION.md", "contracts/CONTRACT_VERSION.md"),
    ("docs/CODEX_HANDOFF.md", "docs/CODEX_HANDOFF.md"),
    ("docs/CODEX_LISTING_AUDIT_PROMPT.md", "docs/CODEX_LISTING_AUDIT_PROMPT.md"),
    ("docs/proptx/LISTING_DETAIL_FIELDS.md", "docs/proptx/LISTING_DETAIL_FIELDS.md"),
    ("docs/proptx/listing-detail-example.json", "docs/proptx/listing-detail-example.json"),
    ("docs/SAMPLE_BATCH.md", "docs/SAMPLE_BATCH.md"),
    ("docs/api-docs.html", "docs/api-docs.html"),
    ("app/schemas/generated.py", "app/schemas/generated.py"),
]

README = """Youju AI backend handoff for Codex frontend integration

1. contracts/openapi.yaml is the ONLY API contract.
2. docs/CODEX_HANDOFF.md explains the local test backend and rules.
3. docs/api-docs.html is a self-contained browsable copy of the contract.
4. docs/SAMPLE_BATCH.md explains the bounded Markham/Toronto test data run.
5. Generate client/types from the contract; do not infer fields.
6. API base URL when Codex runs on Windows:
   - Direct LAN: http://192.168.50.166:5011
   - Through upstream router 10.0.0.82: http://10.0.0.82:5011
   The Ubuntu test API must be started with restart_test_api_lan.sh.
   If Codex runs on the Ubuntu machine itself, use http://127.0.0.1:5011.
7. Never call PropTx/AMP from the frontend or handle provider credentials.

No secrets are included in this zip.
"""


def main() -> int:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(OUTPUT, "w", ZIP_DEFLATED) as archive:
        for source, arcname in FILES:
            path = ROOT / source
            if not path.exists():
                raise SystemExit(f"missing handoff file: {path}")
            archive.write(path, arcname=arcname)
        archive.writestr("README.txt", README)
    os.chmod(OUTPUT, 0o644)
    sudo_uid = os.getenv("SUDO_UID")
    sudo_gid = os.getenv("SUDO_GID")
    if sudo_uid and sudo_gid:
        os.chown(OUTPUT, int(sudo_uid), int(sudo_gid))

    print(f"handoff_zip={OUTPUT}")
    print(f"handoff_files={len(FILES) + 1}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
