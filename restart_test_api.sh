#!/usr/bin/env bash
# Restart only the test API on 5011 so it reloads code changes.
# Production 5010 is never matched or stopped.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

sudo pkill -f 'uvicorn app.main:app --host 127.0.0.1 --port 5011' 2>/dev/null || true
sleep 1

exec "$SCRIPT_DIR/deploy/run_api_test.sh"
