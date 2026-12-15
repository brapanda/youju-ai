#!/usr/bin/env bash
# Short entry point: migrate and refresh test-only image link fixtures.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/deploy/update_test_images_once.sh"
