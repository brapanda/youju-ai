#!/usr/bin/env bash
# Apply the additive image-link migration and refresh test-only image fixtures.
# Run this yourself; sudo may prompt for your own password.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
METADATA="/tmp/opencode/proptx_metadata.json"
LOOKUPS="/tmp/opencode/proptx_lookups.json"

cd "$PROJECT_DIR"

echo "[1/4] Ensuring the isolated test env has an image storage root..."
./deploy/bootstrap_test_postgres.sh

echo "[2/4] Applying additive image link migration..."
./deploy/run_alembic_test.sh upgrade head

echo "[3/4] Refreshing test-only image files and link metadata..."
SEED_ARGS=(scripts/seed_test_fixtures.py)
if [[ -r "$METADATA" && -r "$LOOKUPS" ]]; then
  # Re-import the dictionary only when the local schema files are present.
  SEED_ARGS+=(--metadata "$METADATA" --lookups "$LOOKUPS")
else
  # Keep the already-seeded dictionary; only refresh images and listings.
  echo "Schema JSON not found; keeping the existing dictionary (--skip-dictionary)."
  SEED_ARGS+=(--skip-dictionary)
fi
./deploy/run_python_test.sh "${SEED_ARGS[@]}"

echo "[4/4] Verifying test-only image assets and files..."
./deploy/run_python_test.sh scripts/verify_test_db.py

echo "Test image fixtures are ready. Restart the test API if it is running."
