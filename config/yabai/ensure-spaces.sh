#!/usr/bin/env bash
set -euo pipefail

# Make sure at least six native Spaces exist for Caps+1..6. Creating Spaces
# needs the yabai scripting addition (SIP partly disabled); without it this
# is a no-op and the Spaces must be added once in Mission Control.

. "$(dirname "$0")/common.sh"

WANTED_SPACES=6

space_count="$(yabai_msg query --spaces 2>/dev/null | "$JQ_BIN" 'length' 2>/dev/null || printf '0')"
case "$space_count" in
  ''|*[!0-9]*) exit 0 ;;
esac

while [ "$space_count" -lt "$WANTED_SPACES" ]; do
  yabai_msg space --create 2>/dev/null || exit 0
  space_count="$((space_count + 1))"
done
