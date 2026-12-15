#!/usr/bin/env bash
# Start/restart the test-only HTTPS media server on port 5443.
# Serves only downloaded photos below storage-test/images under /media/.
# No sudo is required; the image files are world-readable after download.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ROOT="${YOUJU_TEST_IMAGE_ROOT:-$PROJECT_DIR/storage-test/images}"
HOST="${YOUJU_TEST_MEDIA_HTTPS_HOST:-0.0.0.0}"
PORT="${YOUJU_TEST_MEDIA_HTTPS_PORT:-5443}"
PUBLIC_HOST="${YOUJU_TEST_MEDIA_PUBLIC_HOST:-10.0.0.82}"
TLS_DIR="${YOUJU_TEST_TLS_DIR:-$PROJECT_DIR/test-media-tls}"
CERT="$TLS_DIR/server.crt"
KEY="$TLS_DIR/server.key"
CA_CERT="$TLS_DIR/youju-test-ca.crt"
LOG="/tmp/opencode/test-media-https.log"
PIDFILE="/tmp/opencode/test-media-https.pid"

mkdir -p "$(dirname "$LOG")"
if [[ ! -d "$ROOT" ]]; then
  echo "warning: image root does not exist yet: $ROOT" >&2
fi

if [[ ! -s "$CERT" || ! -s "$KEY" || ! -s "$CA_CERT" ]]; then
  "$PROJECT_DIR/deploy/generate_test_media_cert.sh"
fi

# The test CA signs the leaf directly. Sending both identifies the issuer to
# chain builders but does not make it a trusted root on client devices.
host_check=-verify_hostname
if [[ "$PUBLIC_HOST" =~ ^[0-9.]+$ || "$PUBLIC_HOST" == *:* ]]; then
  host_check=-verify_ip
fi
openssl verify -purpose sslserver "$host_check" "$PUBLIC_HOST" -CAfile "$CA_CERT" "$CERT"
chain=$(mktemp "$TLS_DIR/server-chain.pem.XXXXXX")
trap 'rm -f "$chain"' EXIT
cat "$CERT" "$CA_CERT" > "$chain"
mv -f "$chain" "$TLS_DIR/server-chain.pem"

"$PROJECT_DIR/stop_test_media_https.sh"
sleep 0.5

if [[ ! -d "$ROOT" ]]; then
  echo "cannot start HTTPS media server: missing $ROOT" >&2
  exit 1
fi

nohup "$PROJECT_DIR/.venv/bin/python" "$PROJECT_DIR/scripts/serve_media_https.py" \
  --root "$ROOT" \
  --host "$HOST" \
  --port "$PORT" \
  --api-port "${YOUJU_TEST_API_PORT:-5011}" \
  --cert "$TLS_DIR/server-chain.pem" \
  --key "$KEY" \
  >"$LOG" 2>&1 &
pid=$!
echo "$pid" >"$PIDFILE"

sleep 1
if ! kill -0 "$pid" 2>/dev/null; then
  echo "HTTPS media server failed to start; log follows:" >&2
  tail -n 30 "$LOG" >&2 || true
  rm -f "$PIDFILE"
  exit 1
fi

echo "Test media HTTPS: https://${PUBLIC_HOST}:${PORT}/media/..."
echo "Health check:     https://${PUBLIC_HOST}:${PORT}/healthz"
echo "CA certificate:   $CA_CERT"
echo "Windows trust:    download http://${PUBLIC_HOST}:8123/youju-test-ca.crt"
echo "Log:              $LOG"
