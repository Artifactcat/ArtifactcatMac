#!/usr/bin/env bash
set -euo pipefail

# Close the focused window. When it is the application's last window, quit the
# application instead, so headless terminal processes do not accumulate.

. "$(dirname "$0")/common.sh"

window_json="$(yabai_msg query --windows --window 2>/dev/null || printf '')"
[ -n "$window_json" ] || exit 0

app_name="$(printf '%s' "$window_json" | "$JQ_BIN" -r '.app // ""')"
app_pid="$(printf '%s' "$window_json" | "$JQ_BIN" -r '.pid // 0')"
window_id="$(printf '%s' "$window_json" | "$JQ_BIN" -r '.id // 0')"

is_protected_app "$app_name" && exit 0

# Count only real windows (ones yabai can reach through Accessibility). Some
# apps, Claude for one, also own an invisible helper window with no AX
# reference; counting it would close the last real window and leave the app
# running in the background.
app_window_count="$(yabai_msg query --windows 2>/dev/null \
  | "$JQ_BIN" --argjson pid "$app_pid" \
    '[.[] | select(.pid == $pid and ."has-ax-reference")] | length' 2>/dev/null \
  || printf '0')"
case "$app_window_count" in
  ''|*[!0-9]*) app_window_count=0 ;;
esac

if [ "$app_window_count" -le 1 ]; then
  quit_app_by_name "$app_name"
else
  yabai_msg window "$window_id" --close
fi
