#!/usr/bin/env bash
# Securely set one secret in the root-owned env file.
#
# Usage:
#   read -rsp 'PROPTX_API_KEY: ' SECRET; echo
#   printf '%s' "$SECRET" | ./deploy/set_env_secret.sh PROPTX_API_KEY
#   unset SECRET
#
# The secret is read from stdin, never from argv, and never printed.
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ENV_FILE="/etc/youju-ai/youju.env"
NAME="${1:-}"

if [[ ! "$NAME" =~ ^[A-Z][A-Z0-9_]*$ ]]; then
  echo "usage: printf '%s' \"\$SECRET\" | $0 ENV_VAR_NAME" >&2
  exit 2
fi
if [[ -t 0 ]]; then
  echo "refusing to read a secret from an interactive terminal; pipe it via stdin" >&2
  exit 2
fi

exec sudo env \
  YOUJU_ENV_FILE="$ENV_FILE" \
  YOUJU_SECRET_NAME="$NAME" \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  "$PROJECT_DIR/.venv/bin/python" \
  "$PROJECT_DIR/scripts/set_env_secret.py"
