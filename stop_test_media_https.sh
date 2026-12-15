#!/usr/bin/env bash
# Stop the test-only HTTPS media server. The 5011 API is not affected.
set -euo pipefail

PIDFILE="/tmp/opencode/test-media-https.pid"
if [[ -f "$PIDFILE" ]]; then
  pid="$(cat "$PIDFILE" 2>/dev/null || true)"
  if [[ "$pid" =~ ^[0-9]+$ && -r "/proc/$pid/cmdline" ]] &&
     grep -Fzxq "$(dirname "$(realpath "$0")")/scripts/serve_media_https.py" "/proc/$pid/cmdline"; then
    kill "$pid" 2>/dev/null || true
  fi
  rm -f "$PIDFILE"
fi
echo "test media HTTPS stopped"
