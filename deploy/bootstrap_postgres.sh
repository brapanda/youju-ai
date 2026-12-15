#!/usr/bin/env bash
# Run this script yourself with sudo. It only creates a NEW role, NEW database,
# and controlled env file. It never connects to MySQL or legacy .NET assets.
set -euo pipefail

DB_NAME="youju_ai"
DB_ROLE="youju_ai"
ENV_FILE="/etc/youju-ai/youju.env"

if ! command -v sudo >/dev/null 2>&1; then
  echo "sudo is required" >&2
  exit 1
fi

echo "Installing PostgreSQL and PostGIS (new service only)..."
sudo apt-get update
sudo apt-get install -y postgresql postgresql-16-postgis-3

role_exists="$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='${DB_ROLE}'" | tr -d '[:space:]')"
db_exists="$(sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='${DB_NAME}'" | tr -d '[:space:]')"

generated_password=""
if [[ "${role_exists}" != "1" ]]; then
  generated_password="$(python3 -c 'import secrets; print(secrets.token_hex(24))')"
  sudo -u postgres psql -v ON_ERROR_STOP=1 <<SQL
CREATE ROLE ${DB_ROLE} LOGIN PASSWORD '${generated_password}';
SQL
  echo "Created PostgreSQL role ${DB_ROLE}."
else
  echo "Role ${DB_ROLE} already exists; password left unchanged."
fi

if [[ "${db_exists}" != "1" ]]; then
  sudo -u postgres createdb -O "${DB_ROLE}" "${DB_NAME}"
  echo "Created database ${DB_NAME}."
else
  echo "Database ${DB_NAME} already exists."
fi

sudo -u postgres psql -v ON_ERROR_STOP=1 -d "${DB_NAME}" <<'SQL'
CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
SQL

sudo install -d -m 700 /etc/youju-ai
if [[ -n "${generated_password}" ]]; then
  sudo install -m 600 /dev/null "${ENV_FILE}"
  sudo bash -c "cat > '${ENV_FILE}' <<EOF
DATABASE_URL=postgresql+psycopg://${DB_ROLE}:${generated_password}@127.0.0.1:5432/${DB_NAME}
EOF"
  echo "Wrote ${ENV_FILE} with mode 0600."
elif [[ ! -e "${ENV_FILE}" ]]; then
  sudo install -m 600 /dev/null "${ENV_FILE}"
  sudo bash -c "cat > '${ENV_FILE}' <<EOF
DATABASE_URL=postgresql+psycopg://${DB_ROLE}:CHANGE_ME@127.0.0.1:5432/${DB_NAME}
EOF"
  echo "Wrote placeholder ${ENV_FILE}; set DATABASE_URL if the existing role password is unknown."
else
  echo "${ENV_FILE} already exists; left unchanged."
fi

echo "PostgreSQL bootstrap complete. No legacy data was touched."
