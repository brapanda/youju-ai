#!/usr/bin/env bash
# Start the test API reachable from the Windows Codex/frontend machine.
# Still test-only: no PropTx token, explicit CORS origins only.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export YOUJU_TEST_API_HOST=0.0.0.0
exec "$SCRIPT_DIR/deploy/run_api_test.sh"
