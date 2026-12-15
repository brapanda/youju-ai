#!/usr/bin/env bash
# Remove only the temporary Youju test UPnP mappings.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
exec "$SCRIPT_DIR/.venv/bin/python" scripts/manage_upnp_ports.py --delete
