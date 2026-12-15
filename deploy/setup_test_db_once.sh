#!/usr/bin/env bash
# Bootstrap, migrate, seed and verify the isolated test database in one step.
# Run this yourself; sudo may prompt for your own password. Never share it.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
METADATA="/tmp/opencode/proptx_metadata.json"
LOOKUPS="/tmp/opencode/proptx_lookups.json"

cd "$PROJECT_DIR"

echo "[1/5] Creating isolated test role/database/env..."
./deploy/bootstrap_test_postgres.sh

echo "[2/5] Applying migrations to youju_ai_test..."
./deploy/run_alembic_test.sh upgrade head

echo "[3/5] Verifying migrated schema..."
./deploy/run_python_test.sh scripts/verify_db.py

echo "[4/5] Seeding explicitly test-only fixtures..."
./deploy/run_python_test.sh scripts/seed_test_fixtures.py \
  --metadata "$METADATA" \
  --lookups "$LOOKUPS"

echo "[5/5] Verifying test database and guard conditions..."
./deploy/run_python_test.sh scripts/verify_test_db.py

echo "Test database is ready. Start the test API with: ./deploy/run_api_test.sh"
