"""Atomically set one KEY=VALUE in a controlled env file without echoing it.

Used by deploy/set_env_secret.sh. The secret is read from stdin, never from
argv, and is never printed. The target file is replaced atomically with mode
0600; no backup containing the secret is left behind.
"""
from __future__ import annotations

import os
import re
import sys
import tempfile
from pathlib import Path

_KEY_RE = re.compile(r"^[A-Z][A-Z0-9_]*$")


def update_env_file(path: Path, key: str, value: str) -> None:
    if not _KEY_RE.fullmatch(key):
        raise ValueError("environment variable name is not valid")
    if "\n" in value or "\r" in value:
        raise ValueError("secret must be a single line")

    path.parent.mkdir(parents=True, exist_ok=True)
    existing = path.read_text(encoding="utf-8").splitlines() if path.exists() else []
    prefix = f"{key}="
    updated: list[str] = []
    found = False
    for line in existing:
        if line.startswith(prefix):
            if not found:
                updated.append(prefix + value)
                found = True
            continue
        updated.append(line)
    if not found:
        updated.append(prefix + value)

    fd, tmp_name = tempfile.mkstemp(
        dir=str(path.parent), prefix=f".{path.name}.", suffix=".tmp", text=True
    )
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write("\n".join(updated) + "\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp_name, path)
        os.chmod(path, 0o600)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except FileNotFoundError:
            pass
        raise


def main() -> int:
    path = Path(os.environ.get("YOUJU_ENV_FILE", "/etc/youju-ai/youju.env"))
    key = os.environ.get("YOUJU_SECRET_NAME", "")
    value = sys.stdin.read().rstrip("\r\n")
    try:
        update_env_file(path, key, value)
    except (ValueError, OSError) as exc:
        print(f"failed to update env file: {exc}", file=sys.stderr)
        return 2
    print(f"updated {key} in {path} (value hidden)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
