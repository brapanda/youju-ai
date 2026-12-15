"""Run only on IPv4 loopback, with local synthetic credentials, never on the business port."""
import argparse
import json
import os
from pathlib import Path
import secrets
import tempfile

import uvicorn

from .api import create_app


def credentials(directory):
    path = directory / "subjects.json"
    if not path.exists():
        data = {owner: secrets.token_urlsafe(32) for owner in ("A", "B", "not-admitted")}
        with tempfile.NamedTemporaryFile(mode="w", dir=directory) as tmp:
            json.dump(data, tmp)
            tmp.flush()
            os.fsync(tmp.fileno())
            try:
                os.link(tmp.name, path)
            except FileExistsError:
                pass
    data = json.loads(path.read_bytes())
    if set(data) != {"A", "B", "not-admitted"} or len(set(data.values())) != 3:
        raise ValueError("Invalid fixture subject configuration")
    return {token: (None if owner == "not-admitted" else owner) for owner, token in data.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--state-dir", required=True, type=Path, help="Private local fixture directory")
    parser.add_argument("--port", type=int, default=0, help="0 selects a free loopback port")
    args = parser.parse_args()
    if args.port == 5011:
        parser.error("Port 5011 belongs to the existing service")
    args.state_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    if args.state_dir.stat().st_mode & 0o077:
        parser.error("--state-dir must be private (mode 0700)")
    app = create_app(credentials(args.state_dir), database=args.state_dir / "mortgage-fixture.sqlite3")
    uvicorn.run(app, host="127.0.0.1", port=args.port, proxy_headers=False, access_log=False)


if __name__ == "__main__":
    main()
