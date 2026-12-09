#!/usr/bin/env bash
set -euo pipefail

# Move the focused window to the next display, wrapping around, and keep
# focus on it.

. "$(dirname "$0")/common.sh"

window_id="$(yabai_msg query --windows --window 2>/dev/null | "$JQ_BIN" -r '.id // empty' 2>/dev/null || printf '')"
[ -n "$window_id" ] || exit 0

display_count="$(yabai_msg query --displays 2>/dev/null | "$JQ_BIN" 'length' 2>/dev/null || printf '1')"
[ "$display_count" -gt 1 ] 2>/dev/null || exit 0

yabai_msg window "$window_id" --display next 2>/dev/null \
  || yabai_msg window "$window_id" --display first
yabai_msg window --focus "$window_id" 2>/dev/null || true
