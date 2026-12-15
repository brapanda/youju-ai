"""Generate response/request models from the single GitHub API contract.

Do not hand-edit generated output. If the contract changes, regenerate and
update the recorded commit SHA.
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402

MODEL_CONFIG = ROOT / "scripts" / "datamodel-codegen.json"


def main() -> int:
    settings = get_settings()
    contract = settings.openapi_path
    if not contract.is_absolute():
        contract = ROOT / contract
    if not contract.exists():
        print(f"contract not found: {contract}", file=sys.stderr)
        return 2

    output = ROOT / "app" / "schemas" / "generated.py"
    output.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        sys.executable,
        "-m",
        "datamodel_code_generator",
        "--input",
        str(contract),
        "--input-file-type",
        "openapi",
        "--output",
        str(output),
        "--output-model-type",
        "pydantic_v2.BaseModel",
        "--target-python-version",
        "3.12",
        "--use-schema-description",
    ]
    if MODEL_CONFIG.exists():
        cmd.extend(["--config", str(MODEL_CONFIG)])
    return subprocess.call(cmd, cwd=ROOT)


if __name__ == "__main__":
    raise SystemExit(main())
