#!/usr/bin/env bash
# Short entry point so you only need to type one line in the terminal.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/deploy/setup_everything_once.sh"
