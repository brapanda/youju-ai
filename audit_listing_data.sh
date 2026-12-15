#!/usr/bin/env bash
# Read-only: how much property data is actually populated for the API.
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/deploy/run_python.sh" scripts/audit_listing_coverage.py
