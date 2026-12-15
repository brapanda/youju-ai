#!/usr/bin/env bash
# Restart only the 5011 test API in LAN-reachable mode.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

sudo pkill -f 'uvicorn app.main:app --host 0.0.0.0 --port 5011' 2>/dev/null || true
sudo pkill -f 'uvicorn app.main:app --host 127.0.0.1 --port 5011' 2>/dev/null || true
sleep 1

export YOUJU_TEST_API_HOST=0.0.0.0
exec "$SCRIPT_DIR/deploy/run_api_test.sh"
