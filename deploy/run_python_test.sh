#!/usr/bin/env bash
# Run a project Python script against the isolated test database only.
# Uses env -i so no production/PropTx credential can be inherited.
# Usage: ./deploy/run_python_test.sh scripts/verify_test_db.py
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ENV_FILE="${YOUJU_TEST_ENV_FILE:-/etc/youju-ai/youju-test.env}"

if [[ ! -r "${ENV_FILE}" ]] && ! sudo test -r "${ENV_FILE}"; then
  echo "test env file not found: ${ENV_FILE}" >&2
  echo "run ./deploy/bootstrap_test_postgres.sh first" >&2
  exit 1
fi

cd "$PROJECT_DIR"
exec sudo env -i \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  HOME=/root \
  YOUJU_ENV_FILE="$ENV_FILE" \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  APP_ENV=test \
  TEST_FIXTURES_ENABLED=true \
  PROPTX_API_KEY= \
  "$PROJECT_DIR/.venv/bin/python" "$@"
