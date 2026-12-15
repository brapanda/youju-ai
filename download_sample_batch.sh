#!/usr/bin/env bash
# One-click bounded sample export: Markham/Toronto listings + AMP media images.
# Writes only to the isolated test database and the test image store.
# Does not change the production DB, the .NET API, MySQL, or legacy images.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
cd "$PROJECT_DIR"

# Cache sudo once so the rest of the run does not prompt repeatedly.
sudo -v

echo "[1/3] Applying additive migrations to the isolated test database..."
./deploy/run_alembic_test.sh upgrade head

echo "[2/3] Exporting sample listings/media and downloading images..."
./deploy/run_sample_sync.sh scripts/download_sample_batch.py "$@"

echo "[3/3] Verifying the sample in the isolated test database..."
./deploy/run_python_test.sh scripts/verify_sample_db.py || true

echo
echo "Status written to /tmp/opencode/youju-sample-status.json"
echo "Restart the test API so /media and photo URLs are served:"
echo "  ./restart_test_api_lan.sh"
echo
echo "Then verify from Windows:"
echo "  POST http://10.0.0.82:5011/v1/listings/search (see docs/SAMPLE_BATCH.md)"
echo "  https://10.0.0.82:5443/media/... (use the complete photos[].url)"
