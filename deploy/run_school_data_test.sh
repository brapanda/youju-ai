#!/usr/bin/env bash
# Import the verified Ontario school dataset into the isolated test database.
# Run this yourself; sudo may prompt for your own password. Never share it.
# The wrappers use env -i and the import script refuses non-*_test databases.
#
# Usage:
#   ./deploy/run_school_data_test.sh [dataset-dir]
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
DATASET_DIR="${1:-/tmp/opencode/school-data}"

if [[ ! -f "${DATASET_DIR}/schools.csv" ]]; then
  echo "school dataset not found: ${DATASET_DIR}/schools.csv" >&2
  echo "unzip youju-ontario-schools-2026-12-12.zip there first" >&2
  exit 1
fi

cd "$PROJECT_DIR"

echo "[1/3] Applying migrations to the isolated test database"
./deploy/run_alembic_test.sh upgrade head

echo "[2/3] Importing schools, EQAO ratings, and attendance areas"
./deploy/run_python_test.sh scripts/import_school_data.py \
  --dataset-dir "${DATASET_DIR}"

echo "[3/3] Verifying imported school data"
./deploy/run_python_test.sh scripts/verify_school_data.py
