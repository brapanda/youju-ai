#!/usr/bin/env bash
# Read-only AMP filter probe for Markham/Toronto sample batches.
# The output file contains no token, headers, payloads, or media URLs.
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUT="/tmp/opencode/sample_filter_probe.txt"
mkdir -p /tmp/opencode
"$SCRIPT_DIR/deploy/run_python.sh" scripts/probe_sample_filters.py | tee "$OUT"
chmod 644 "$OUT"
echo
echo "Saved to $OUT"
