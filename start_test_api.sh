#!/usr/bin/env bash
# Short entry point: start the API against the isolated test database.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/deploy/run_api_test.sh"
