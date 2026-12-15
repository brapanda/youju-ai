#!/usr/bin/env bash
# One-step setup: complete Lookup coverage, then build the isolated test DB.
# Run this yourself; sudo may prompt for your own password. Never share it.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"

cd "$PROJECT_DIR"

echo "=== Step A: complete PropTx/AMP Lookup coverage ==="
./deploy/refresh_lookups_once.sh

echo "=== Step B: build isolated test database ==="
./deploy/setup_test_db_once.sh

echo "=== All setup steps finished successfully ==="
echo "Start the test API with: ./deploy/run_api_test.sh"
