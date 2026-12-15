#!/usr/bin/env bash
# Run this yourself with sudo. It creates an isolated NEW test role/database
# and a root-owned test env file. It never reads the production env file, the
# PropTx token, MySQL, .NET services, or legacy data directories.
set -euo pipefail

DB_NAME="${YOUJU_TEST_DB_NAME:-youju_ai_test}"
DB_ROLE="${YOUJU_TEST_DB_ROLE:-youju_ai_test}"
ENV_FILE="${YOUJU_TEST_ENV_FILE:-/etc/youju-ai/youju-test.env}"
IMAGE_ROOT="${YOUJU_TEST_IMAGE_ROOT:-/home/dell/youju-ai-backend-dev/storage-test/images}"

if ! command -v sudo >/dev/null 2>&1; then
  echo "sudo is required" >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required" >&2
  exit 1
fi
if [[ ! "${DB_NAME}" == *_test || ! "${DB_ROLE}" == *_test ]]; then
  echo "refusing to bootstrap: test database and role names must end in _test" >&2
  exit 1
fi
if [[ ! "${DB_NAME}" =~ ^[A-Za-z0-9_]+$ || ! "${DB_ROLE}" =~ ^[A-Za-z0-9_]+$ ]]; then
  echo "invalid database or role name" >&2
  exit 1
fi

# PostgreSQL must already be installed by deploy/bootstrap_postgres.sh.
if ! sudo -u postgres psql -tAc "SELECT 1" >/dev/null 2>&1; then
  echo "PostgreSQL is unavailable; run ./deploy/bootstrap_postgres.sh first" >&2
  exit 1
fi

role_exists="$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='${DB_ROLE}'" | tr -d '[:space:]')"
db_exists="$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='${DB_NAME}'" | tr -d '[:space:]')"
env_exists="0"
if sudo test -e "${ENV_FILE}"; then
  env_exists="1"
fi

generated_password=""
if [[ "${role_exists}" == "1" && "${env_exists}" == "1" ]]; then
  echo "Test role ${DB_ROLE} and ${ENV_FILE} already exist; credentials left unchanged."
else
  generated_password="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
  if [[ "${role_exists}" == "1" ]]; then
    sudo -u postgres psql -v ON_ERROR_STOP=1 <<SQL
ALTER ROLE ${DB_ROLE} WITH LOGIN PASSWORD '${generated_password}';
SQL
    echo "Rotated password for isolated test role ${DB_ROLE}."
  else
    sudo -u postgres psql -v ON_ERROR_STOP=1 <<SQL
CREATE ROLE ${DB_ROLE} LOGIN PASSWORD '${generated_password}';
SQL
    echo "Created isolated test role ${DB_ROLE}."
  fi
fi

if [[ "${db_exists}" != "1" ]]; then
  sudo -u postgres createdb -O "${DB_ROLE}" "${DB_NAME}"
  echo "Created isolated test database ${DB_NAME}."
else
  echo "Test database ${DB_NAME} already exists."
fi

sudo -u postgres psql -v ON_ERROR_STOP=1 -d "${DB_NAME}" <<'SQL'
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
SQL

if [[ -n "${generated_password}" ]]; then
  sudo install -d -m 700 /etc/youju-ai
  sudo install -m 600 /dev/null "${ENV_FILE}"
  # Password is written through a heredoc, never to argv or stdout. No
  # PROPTX_API_KEY is written; test reads are backed by guarded fixtures only.
  sudo tee "${ENV_FILE}" >/dev/null <<EOF
DATABASE_URL=postgresql+psycopg://${DB_ROLE}:${generated_password}@127.0.0.1:5432/${DB_NAME}
APP_ENV=test
TEST_FIXTURES_ENABLED=true
CORS_ALLOW_ORIGINS=http://localhost:3000,http://127.0.0.1:3000
OPENAPI_PATH=/home/dell/youju-ai-backend-dev/contracts/openapi.yaml
IMAGE_STORAGE_ROOT=${IMAGE_ROOT}
EOF
  echo "Wrote isolated test env ${ENV_FILE} with mode 0600."
fi

if ! sudo grep -q '^IMAGE_STORAGE_ROOT=' "${ENV_FILE}"; then
  sudo tee -a "${ENV_FILE}" >/dev/null <<EOF
IMAGE_STORAGE_ROOT=${IMAGE_ROOT}
EOF
  echo "Added test-only image storage root to ${ENV_FILE}."
fi

echo "Test PostgreSQL bootstrap complete. No legacy or production data was touched."
