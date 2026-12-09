#!/usr/bin/env bash
set -euo pipefail

# Undo the yabai/skhd migration on this Mac and reinstall the last AeroSpace
# setup, exactly as it was at the git tag "aerospace-baseline".
#
# The tagged installer already stops and removes yabai, skhd and their launch
# agents, uninstalls both formulae, installs AeroSpace and restores its config.
# This script additionally removes the yabai/skhd config folders, which the
# tagged installer does not know about.
#
# It does not touch the git checkout. To bring the project files back too:
#   git restore --source=aerospace-baseline --staged --worktree -- .
#   git clean -fd -- config/yabai config/skhd   (only if left untracked)
# or revert the yabai commit(s) if they were committed.
#
# Steps that need you (printed again at the end): remove the sudoers rule,
# clear the arm64e boot argument, re-enable SIP from Recovery.

BASELINE_TAG="${BASELINE_TAG:-aerospace-baseline}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.config/artifactcat-macos-setup-backup-$STAMP-yabai"
UID_VALUE="$(id -u)"

if ! git -C "$ROOT" rev-parse --verify --quiet "$BASELINE_TAG^{commit}" >/dev/null; then
  echo "Git tag $BASELINE_TAG was not found in $ROOT; cannot revert." >&2
  exit 1
fi

mkdir -p "$BACKUP"
echo "Backing up the yabai setup to $BACKUP"

for command_name in yabai skhd; do
  if command -v "$command_name" >/dev/null 2>&1; then
    "$command_name" --stop-service >/dev/null 2>&1 || true
    "$command_name" --uninstall-service >/dev/null 2>&1 || true
  fi
done
launchctl bootout "gui/$UID_VALUE/com.asmvik.yabai" >/dev/null 2>&1 || true
launchctl bootout "gui/$UID_VALUE/com.koekeishiya.skhd" >/dev/null 2>&1 || true

# The menu bar Space indicator only works with yabai.
launchctl bootout "gui/$UID_VALUE/com.artifactcat.space-indicator" >/dev/null 2>&1 || true
for path in "$HOME/Library/LaunchAgents/com.artifactcat.space-indicator.plist" \
            "$HOME/.local/bin/artifactcat-spaces" \
            "$HOME/.local/share/artifactcat/space-indicator.source.sha256"; do
  if [ -e "$path" ]; then
    mv "$path" "$BACKUP/$(basename "$path")"
  fi
done

# Swap the patched borders (artifactcat/local) back to the stock build: the
# baseline Brewfile installs felixkratz/formulae/borders.
BORDERS_RECEIPT="$(brew --prefix)/opt/borders/INSTALL_RECEIPT.json"
if [ -f "$BORDERS_RECEIPT" ] && [ "$(/usr/bin/jq -r '.source.tap // ""' "$BORDERS_RECEIPT" 2>/dev/null)" = "artifactcat/local" ]; then
  brew services stop artifactcat/local/borders >/dev/null 2>&1 || true
  brew uninstall --formula artifactcat/local/borders || true
fi

for path in "$HOME/.config/yabai" "$HOME/.config/skhd"; do
  if [ -e "$path" ]; then
    mv "$path" "$BACKUP/$(basename "$path")"
  fi
done

# Run the AeroSpace-era installer from a pristine export of the tag.
EXPORT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/artifactcat-aerospace-baseline.XXXXXX")"
cleanup() {
  rm -rf "$EXPORT_DIR"
}
trap cleanup EXIT
git -C "$ROOT" archive "$BASELINE_TAG" | tar -x -C "$EXPORT_DIR"
bash "$EXPORT_DIR/install.sh"

# AGENTS.md is local-only (git-ignored), so git cannot restore it. Put back
# the AeroSpace-era copy saved before the migration, when it exists.
PRE_YABAI_BACKUP="${PRE_YABAI_BACKUP:-$HOME/.config/artifactcat-pre-yabai-backup-20261209}"
if [ -f "$PRE_YABAI_BACKUP/AGENTS.md" ]; then
  if [ -f "$ROOT/AGENTS.md" ]; then
    cp "$ROOT/AGENTS.md" "$BACKUP/AGENTS.md"
  fi
  cp "$PRE_YABAI_BACKUP/AGENTS.md" "$ROOT/AGENTS.md"
fi

# The baseline installer uninstalls yabai and untaps asmvik/formulae; drop
# the formula trust and the local tap that held the patched yabai and
# borders formulas.
brew untrust --formula asmvik/formulae/yabai >/dev/null 2>&1 || true
brew untrust --formula asmvik/formulae/skhd >/dev/null 2>&1 || true
brew untrust --formula artifactcat/local/yabai >/dev/null 2>&1 || true
brew untrust --formula artifactcat/local/borders >/dev/null 2>&1 || true
if brew tap | grep -Fxq 'artifactcat/local'; then
  brew untap artifactcat/local >/dev/null 2>&1 || true
fi

cat <<EOF

AeroSpace is back. The yabai/skhd configs were saved in:
  $BACKUP

Finish the revert yourself (these need your password or Recovery):
  1. sudo rm -f /private/etc/sudoers.d/yabai
  2. sudo nvram -d boot-args        (there were no boot-args before yabai)
  3. Restart into Recovery, open Terminal, run: csrutil enable
  4. Optional: remove the extra Spaces in Mission Control.
EOF
