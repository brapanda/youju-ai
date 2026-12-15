#!/usr/bin/env bash
# Serve a clean handoff zip for the Windows Codex session. No sudo required.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
PORT="${YOUJU_HANDOFF_PORT:-8123}"
SERVE_DIR="/tmp/opencode/codex-handoff"
ZIP_PATH="/tmp/opencode/youju-codex-handoff.zip"

cd "$PROJECT_DIR"
.venv/bin/python scripts/build_codex_handoff.py

mkdir -p "$SERVE_DIR"
cp "$ZIP_PATH" "$SERVE_DIR/youju-codex-handoff.zip"
cp "$PROJECT_DIR/docs/CODEX_LISTING_AUDIT_PROMPT.md" "$SERVE_DIR/CODEX_LISTING_AUDIT_PROMPT.md"
cp "$PROJECT_DIR/docs/proptx/LISTING_DETAIL_FIELDS.md" "$SERVE_DIR/LISTING_DETAIL_FIELDS.md"
cp "$PROJECT_DIR/docs/proptx/listing-detail-example.json" "$SERVE_DIR/listing-detail-example.json"
if [[ -f "$PROJECT_DIR/docs/api-docs.html" ]]; then
  cp "$PROJECT_DIR/docs/api-docs.html" "$SERVE_DIR/api-docs.html"
fi
if [[ -f "/tmp/opencode/youju-sample-status.json" ]]; then
  cp "/tmp/opencode/youju-sample-status.json" "$SERVE_DIR/sample-batch-status.json"
fi
# Share only the public CA certificate for the HTTPS media server.
if [[ -f "$PROJECT_DIR/test-media-tls/youju-test-ca.crt" ]]; then
  cp "$PROJECT_DIR/test-media-tls/youju-test-ca.crt" "$SERVE_DIR/youju-test-ca.crt"
fi

IP="$(hostname -I | awk '{print $1}')"
echo "Ubuntu/LAN URL (zip):       http://${IP}:${PORT}/youju-codex-handoff.zip"
echo "Ubuntu/LAN URL (docs):      http://${IP}:${PORT}/api-docs.html"
echo "Windows via router (docs):  http://10.0.0.82:${PORT}/api-docs.html"
echo "Windows via router (zip):   http://10.0.0.82:${PORT}/youju-codex-handoff.zip"
echo "Test media CA (Windows):    http://10.0.0.82:${PORT}/youju-test-ca.crt"
echo "Stop this server with Ctrl+C after downloading."

cd "$SERVE_DIR"
exec "$PROJECT_DIR/.venv/bin/python" -m http.server "$PORT" --bind 0.0.0.0
