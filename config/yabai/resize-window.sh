#!/usr/bin/env bash
set -euo pipefail

# Usage: resize-window.sh width|height|smart <signed pixels>
# Grows or shrinks the focused window. yabai resizes by moving one edge, which
# only works where a neighbour (or free space) exists, so each step tries the
# right/bottom edge first and falls back to the left/top edge.
# "smart" resizes along the axis of the focused pane's parent split.

. "$(dirname "$0")/common.sh"

axis="${1:-}"
delta="${2:-}"
case "$delta" in
  -[0-9]*|+[0-9]*|[0-9]*) ;;
  *) exit 1 ;;
esac
delta="${delta#+}"
opposite="$((-delta))"

if [ "$axis" = "smart" ]; then
  parent_split="$(yabai_msg query --windows --window 2>/dev/null | "$JQ_BIN" -r '."split-type" // "none"' 2>/dev/null || printf 'none')"
  case "$parent_split" in
    vertical) axis=width ;;
    horizontal) axis=height ;;
    *) exit 0 ;;
  esac
fi

case "$axis" in
  width)
    yabai_msg window --resize "right:${delta}:0" 2>/dev/null \
      || yabai_msg window --resize "left:${opposite}:0" 2>/dev/null \
      || true
    ;;
  height)
    yabai_msg window --resize "bottom:0:${delta}" 2>/dev/null \
      || yabai_msg window --resize "top:0:${opposite}" 2>/dev/null \
      || true
    ;;
  *)
    exit 1
    ;;
esac
