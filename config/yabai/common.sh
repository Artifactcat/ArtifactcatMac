#!/usr/bin/env bash
# Shared helpers sourced by the Artifactcat yabai scripts.

if command -v yabai >/dev/null 2>&1; then
  YABAI_BIN="$(command -v yabai)"
elif [ -x /opt/homebrew/bin/yabai ]; then
  YABAI_BIN=/opt/homebrew/bin/yabai
elif [ -x /usr/local/bin/yabai ]; then
  YABAI_BIN=/usr/local/bin/yabai
else
  exit 1
fi

if [ -x /usr/bin/jq ]; then
  JQ_BIN=/usr/bin/jq
elif command -v jq >/dev/null 2>&1; then
  JQ_BIN="$(command -v jq)"
else
  exit 1
fi

YABAI_CONFIG_DIR="$HOME/.config/yabai"

yabai_msg() {
  "$YABAI_BIN" -m "$@"
}

# Background, system and window-manager processes must never be closed or
# quit, even when focus briefly reports one of them while switching Spaces.
is_protected_app() {
  case "$1" in
    ""|yabai|skhd|Dock|SystemUIServer|ControlCenter|NotificationCenter|WindowManager|loginwindow|Finder-Desktop)
      return 0
      ;;
  esac
  return 1
}

quit_app_by_name() {
  /usr/bin/osascript - "$1" <<'APPLESCRIPT'
on run argv
  set appName to item 1 of argv
  tell application appName to quit
end run
APPLESCRIPT
}
