#!/usr/bin/env bash
set -euo pipefail

# Build and install Artifactcat's patched yabai through Homebrew.
#
# Upstream yabai does not support the scripting addition on macOS 27 yet
# (asmvik/yabai#2832, #2853). This installs upstream commit b96339d plus the
# community macOS 27 patches in yabai/patches as the formula
# artifactcat/local/yabai, replacing asmvik/formulae/yabai. When upstream
# ships macOS 27 support, switch back with:
#   brew uninstall yabai && brew install asmvik/formulae/yabai
#
# Afterwards macOS sees a new binary: re-add yabai under Privacy & Security >
# System & App Protection Override and rerun scripts/install-yabai-sudoers.sh.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAP=artifactcat/local
FORMULA="$TAP/yabai"

if ! brew tap | grep -Fxq "$TAP"; then
  brew tap-new --no-git "$TAP" >/dev/null
fi
TAP_DIR="$(brew --repository "$TAP")"
PATCH_DIR="$TAP_DIR/patches/yabai"

# Copy the patches into the tap so the formula does not depend on where this
# checkout lives, then render the formula template.
rm -rf "$PATCH_DIR"
mkdir -p "$PATCH_DIR" "$TAP_DIR/Formula"
cp "$ROOT"/yabai/patches/*.patch "$PATCH_DIR/"
sed "s#@@PATCH_DIR@@#$PATCH_DIR#" "$ROOT/yabai/yabai.rb" > "$TAP_DIR/Formula/yabai.rb"

if brew trust --help >/dev/null 2>&1; then
  brew trust --formula "$FORMULA" >/dev/null
fi

# Only one formula can own the yabai binary. The install receipt records
# which tap the installed keg came from.
RECEIPT="$(brew --prefix)/opt/yabai/INSTALL_RECEIPT.json"
installed_tap=''
if [ -f "$RECEIPT" ]; then
  installed_tap="$(/usr/bin/jq -r '.source.tap // ""' "$RECEIPT" 2>/dev/null || printf '')"
fi
if [ -n "$installed_tap" ] && [ "$installed_tap" != "$TAP" ]; then
  brew uninstall --formula "$installed_tap/yabai"
fi

if [ "$installed_tap" = "$TAP" ]; then
  brew reinstall --formula "$FORMULA"
else
  brew install --formula "$FORMULA"
fi

yabai --version
echo "Installed $FORMULA ($(brew list --versions "$FORMULA"))."
echo "Next: re-add yabai under Privacy & Security > System & App Protection"
echo "Override, then run scripts/install-yabai-sudoers.sh and restart yabai."
