#!/usr/bin/env bash
# Refresh PropTx/AMP metadata + Lookup dictionaries and regenerate docs.
# Run this yourself; it needs sudo only to read the root-owned production env.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
METADATA="/tmp/opencode/proptx_metadata.json"
LOOKUPS="/tmp/opencode/proptx_lookups.json"

cd "$PROJECT_DIR"

echo "[1/3] Refreshing OData \$metadata..."
./deploy/run_python.sh scripts/fetch_proptx_metadata.py

echo "[2/3] Refreshing all metadata-referenced LookupName values..."
./deploy/run_python.sh scripts/fetch_proptx_lookups.py

echo "[3/3] Regenerating docs/proptx from local JSON..."
.venv/bin/python scripts/generate_proptx_docs.py \
  --metadata "$METADATA" \
  --lookups "$LOOKUPS" \
  --out docs/proptx

sed -n '1,22p' docs/proptx/README.md
echo "Lookup refresh complete."
