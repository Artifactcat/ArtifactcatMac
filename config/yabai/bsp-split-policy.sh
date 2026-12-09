#!/usr/bin/env bash
set -euo pipefail

# Artifactcat BSP policy: the next window splits the focused pane across the
# opposite axis of that pane's parent. A lone window on a Space (no parent)
# always splits left/right, even on a portrait display.
#
# yabai inserts new windows at the focused window and uses the global
# split_type for a fresh leaf, so keeping split_type in step with the focused
# pane makes every app - not only Ghostty - branch the same way. yabai calls
# this script from its focus, app-switch, close and Space signals; the Ghostty
# launcher and the window-move hotkeys call it directly.
#
# yabai naming: "vertical" = split along the y-axis (panes side by side),
# "horizontal" = split along the x-axis (panes stacked).

. "$(dirname "$0")/common.sh"

parent_split="$(yabai_msg query --windows --window 2>/dev/null \
  | "$JQ_BIN" -r 'if ."is-floating" then "none" else (."split-type" // "none") end' 2>/dev/null \
  || printf 'none')"

case "$parent_split" in
  vertical) wanted=horizontal ;;
  *) wanted=vertical ;;
esac

current="$(yabai_msg config split_type 2>/dev/null || printf '')"
if [ "$current" != "$wanted" ]; then
  yabai_msg config split_type "$wanted"
fi
