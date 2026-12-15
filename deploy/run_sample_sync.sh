#!/usr/bin/env bash
# Run a bounded AMP sample export into the isolated test database.
# Reads both root-owned env files as root; the provider token stays in memory,
# never in argv, logs, the test env, or the database.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
TARGET_ENV="${YOUJU_TEST_ENV_FILE:-/etc/youju-ai/youju-test.env}"
TOKEN_ENV="${YOUJU_TOKEN_ENV_FILE:-/etc/youju-ai/youju.env}"

for file in "$TARGET_ENV" "$TOKEN_ENV"; do
  if ! sudo test -r "$file"; then
    echo "required root-owned env is not readable: $file" >&2
    exit 1
  fi
done

cd "$PROJECT_DIR"
exec sudo env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  YOUJU_SAMPLE_RUN=1 \
  "$PROJECT_DIR/.venv/bin/python" "$@"
