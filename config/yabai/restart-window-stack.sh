#!/usr/bin/env bash
set -euo pipefail

# Restart the whole window stack deterministically: yabai (which reruns
# yabairc), skhd (which rereads skhdrc) and the JankyBorders service.

. "$(dirname "$0")/common.sh"

"$YABAI_BIN" --restart-service >/dev/null 2>&1 || "$YABAI_BIN" --start-service >/dev/null 2>&1 || true

# Wait until the new yabai accepts messages before touching the rest.
for _ in $(seq 1 80); do
  if "$YABAI_BIN" -m query --spaces --space >/dev/null 2>&1; then
    break
  fi
  /bin/sleep 0.1
done

if command -v skhd >/dev/null 2>&1; then
  skhd --restart-service >/dev/null 2>&1 || skhd --start-service >/dev/null 2>&1 || true
fi

bash "$YABAI_CONFIG_DIR/reload-borders.sh" >/dev/null 2>&1 || true
