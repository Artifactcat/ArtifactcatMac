#!/usr/bin/env bash
set -euo pipefail

. "$(dirname "$0")/common.sh"

app_name="$(yabai_msg query --windows --window 2>/dev/null | "$JQ_BIN" -r '.app // ""' 2>/dev/null || printf '')"

# Do not send quit to desktop/background processes if focus briefly reports a
# system window while the user is switching Spaces or displays.
is_protected_app "$app_name" && exit 0

quit_app_by_name "$app_name"
