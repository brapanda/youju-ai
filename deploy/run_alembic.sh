#!/usr/bin/env bash
# Run Alembic as root so /etc/youju-ai/youju.env (mode 0600, root-owned) can be
# read without changing ownership or printing secrets.
# Usage:
#   ./deploy/run_alembic.sh upgrade head
#   ./deploy/run_alembic.sh current
set -euo pipefail

PROJECT_DIR="/home/dell/youju-ai-backend-dev"
ENV_FILE="/etc/youju-ai/youju.env"

cd "$PROJECT_DIR"
exec sudo env \
  YOUJU_ENV_FILE="$ENV_FILE" \
  PYTHONPATH="$PROJECT_DIR" \
  PYTHONDONTWRITEBYTECODE=1 \
  "$PROJECT_DIR/.venv/bin/python" -m alembic "$@"
