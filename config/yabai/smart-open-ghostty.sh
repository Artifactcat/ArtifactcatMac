#!/usr/bin/env bash
set -euo pipefail

. "$(dirname "$0")/common.sh"

LOCK_DIR="${TMPDIR:-/tmp}/artifactcat-yabai-ghostty.lock"
deadline="$(($(date +%s) + 3))"

# A rapid Caps+Enter burst must not let multiple launches observe the same
# old window count. mkdir is an atomic lock on macOS filesystems.
while ! mkdir "$LOCK_DIR" 2>/dev/null; do
  if [ "$(date +%s)" -ge "$deadline" ]; then
    exit 1
  fi
  sleep 0.03
done
cleanup() {
  rmdir "$LOCK_DIR" 2>/dev/null || true
}
trap cleanup EXIT

space_window_count() {
  local count
  count="$(yabai_msg query --windows --space 2>/dev/null \
    | "$JQ_BIN" '[.[] | select(."is-minimized" | not)] | length' 2>/dev/null || printf '0')"
  case "$count" in
    ''|*[!0-9]*) count=0 ;;
  esac
  printf '%s' "$count"
}

before_count="$(space_window_count)"

# Preselect the split for the focused pane: left/right for the first split,
# then the opposite axis of the focused pane's parent. Doing this here (not
# only from the focus signal) keeps a burst deterministic.
bash "$YABAI_CONFIG_DIR/bsp-split-policy.sh" || true

/usr/bin/open -na Ghostty

# Keep the lock until the new window is visible, so the next rapid launch sees
# the updated tree and chooses the next orientation instead of repeating the
# same split.
deadline="$(($(date +%s) + 3))"
while [ "$(date +%s)" -lt "$deadline" ]; do
  if [ "$(space_window_count)" -gt "$before_count" ]; then
    # The new window is focused now; prepare the split for the next launch.
    sleep 0.05
    bash "$YABAI_CONFIG_DIR/bsp-split-policy.sh" || true
    exit 0
  fi
  sleep 0.03
done
