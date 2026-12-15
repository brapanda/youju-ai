#!/usr/bin/env bash
# Build a single self-contained HTML API reference from the contract.
# The API itself keeps /docs and /openapi.json disabled; this file is built
# offline from contracts/openapi.yaml, the single source of truth.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
OUTPUT="$PROJECT_DIR/docs/api-docs.html"

cd "$PROJECT_DIR"

if [[ ! -f contracts/openapi.yaml ]]; then
  echo "contracts/openapi.yaml not found" >&2
  exit 1
fi
if ! command -v npx >/dev/null 2>&1; then
  echo "npx (Node.js) is required to build the HTML docs" >&2
  exit 1
fi

# Pin the builder so the output is reproducible. Compatibility warnings about
# OpenAPI 3.1 anyOf/allOf are non-fatal; the bundled HTML still renders.
npx --yes redoc-cli@0.13.21 bundle contracts/openapi.yaml -o "$OUTPUT"

chmod 644 "$OUTPUT"
echo "Wrote $OUTPUT"
