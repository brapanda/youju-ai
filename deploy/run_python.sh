#!/usr/bin/env bash
# Run a project Python script with the root-owned controlled env file.
# Usage: ./deploy/run_python.sh scripts/verify_db.py
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ENV_FILE="/etc/youju-ai/youju.env"

cd "$PROJECT_DIR"
exec sudo env \
  YOUJU_ENV_FILE="$ENV_FILE" \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  "$PROJECT_DIR/.venv/bin/python" "$@"
