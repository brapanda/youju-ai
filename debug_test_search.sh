#!/usr/bin/env bash
# One-line diagnostics for the test listing search error.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/deploy/run_python_test.sh" scripts/debug_test_search.py
