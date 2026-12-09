#!/usr/bin/env bash
set -euo pipefail

# Build and install Artifactcat's patched JankyBorders through Homebrew.
#
# Upstream borders orders a window's border out whenever the window is
# hidden, including when its Space is left; on instant yabai Space switches
# the border then blinks each time the Space is shown again
# (FelixKratz/JankyBorders#79). This installs upstream v1.9.0 plus
# borders/patches as the formula artifactcat/local/borders, replacing
# felixkratz/formulae/borders. To go back to the stock build:
#   brew uninstall borders && brew install felixkratz/formulae/borders

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAP=artifactcat/local
FORMULA="$TAP/borders"

if ! brew tap | grep -Fxq "$TAP"; then
  brew tap-new --no-git "$TAP" >/dev/null
fi
TAP_DIR="$(brew --repository "$TAP")"
PATCH_DIR="$TAP_DIR/patches/borders"

# Copy the patches into the tap so the formula does not depend on where this
# checkout lives, then render the formula template.
rm -rf "$PATCH_DIR"
mkdir -p "$PATCH_DIR" "$TAP_DIR/Formula"
cp "$ROOT"/borders/patches/*.patch "$PATCH_DIR/"
sed "s#@@PATCH_DIR@@#$PATCH_DIR#" "$ROOT/borders/borders.rb" > "$TAP_DIR/Formula/borders.rb"

if brew trust --help >/dev/null 2>&1; then
  brew trust --formula "$FORMULA" >/dev/null
fi

# Only one formula can own the borders binary. The install receipt records
# which tap the installed keg came from.
RECEIPT="$(brew --prefix)/opt/borders/INSTALL_RECEIPT.json"
installed_tap=''
if [ -f "$RECEIPT" ]; then
  installed_tap="$(/usr/bin/jq -r '.source.tap // ""' "$RECEIPT" 2>/dev/null || printf '')"
fi
if [ -n "$installed_tap" ] && [ "$installed_tap" != "$TAP" ]; then
  brew services stop "$installed_tap/borders" >/dev/null 2>&1 || true
  brew uninstall --formula "$installed_tap/borders"
fi

if [ "$installed_tap" = "$TAP" ]; then
  brew reinstall --formula "$FORMULA"
else
  brew install --formula "$FORMULA"
fi

echo "Installed $FORMULA ($(brew list --versions "$FORMULA"))."
echo "Restart it with: brew services restart $FORMULA"
