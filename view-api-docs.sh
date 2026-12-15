#!/usr/bin/env bash
# Open the offline API reference in a browser.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
DOC="$PROJECT_DIR/docs/api-docs.html"

if [[ ! -f "$DOC" ]]; then
  "$PROJECT_DIR/scripts/build_api_docs.sh"
fi

if [[ -n "${DISPLAY:-}" ]] && command -v xdg-open >/dev/null 2>&1; then
  exec xdg-open "$DOC"
fi

echo "Open this file in a browser:"
echo "$DOC"
