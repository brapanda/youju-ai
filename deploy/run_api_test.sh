#!/usr/bin/env bash
# Start the API against the isolated test database for frontend integration.
# Listens on 127.0.0.1:5011 by default; production 5010 is not touched.
# No PropTx credential is inherited or exposed to the frontend.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ENV_FILE="${YOUJU_TEST_ENV_FILE:-/etc/youju-ai/youju-test.env}"
API_HOST="${YOUJU_TEST_API_HOST:-127.0.0.1}"
API_PORT="${YOUJU_TEST_API_PORT:-5011}"
# The contract requires Photo.url to start with https://. The test images are
# served by the separate test-only HTTPS media server on 5443, not by this
# plain-HTTP API process. Override YOUJU_TEST_IMAGE_BASE_URL if using a tunnel.
MEDIA_PORT="${YOUJU_TEST_MEDIA_HTTPS_PORT:-5443}"
if [[ "${API_HOST}" == "0.0.0.0" ]]; then
  MEDIA_HOST="${YOUJU_TEST_MEDIA_PUBLIC_HOST:-10.0.0.82}"
else
  MEDIA_HOST="${YOUJU_TEST_MEDIA_PUBLIC_HOST:-127.0.0.1}"
fi
IMAGE_BASE_URL="${YOUJU_TEST_IMAGE_BASE_URL:-https://${MEDIA_HOST}:${MEDIA_PORT}}"

if [[ ! -r "${ENV_FILE}" ]] && ! sudo test -r "${ENV_FILE}"; then
  echo "test env file not found: ${ENV_FILE}" >&2
  echo "run ./deploy/bootstrap_test_postgres.sh first" >&2
  exit 1
fi

cd "$PROJECT_DIR"
if [[ "$IMAGE_BASE_URL" != https://* ]]; then
  echo "Test photo URLs require an https:// base URL." >&2
  exit 1
fi
if [[ -z "${YOUJU_TEST_IMAGE_BASE_URL:-}" ]]; then
  YOUJU_TEST_MEDIA_HTTPS_HOST="$API_HOST" YOUJU_TEST_MEDIA_PUBLIC_HOST="$MEDIA_HOST" \
    "$PROJECT_DIR/restart_test_media_https.sh"
fi
exec sudo env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  YOUJU_ENV_FILE="$ENV_FILE" \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  APP_ENV=test \
  TEST_FIXTURES_ENABLED=true \
  PROPTX_API_KEY= \
  ALLOW_DB_LISTINGS=true \
  IMAGE_EXPOSE_PENDING_LICENSE=true \
  IMAGE_PUBLIC_BASE_URL="$IMAGE_BASE_URL" \
  "$PROJECT_DIR/.venv/bin/python" -m uvicorn app.main:app \
    --host "$API_HOST" --port "$API_PORT"
