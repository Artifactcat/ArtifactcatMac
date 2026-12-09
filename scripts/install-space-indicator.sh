#!/usr/bin/env bash
set -euo pipefail

# Build the Artifactcat Space indicator (a native menu bar item showing yabai
# Spaces) and start it at login as a LaunchAgent. Needs the Xcode
# command-line tools for swiftc. It needs no privacy permissions: it only runs
# `yabai -m query --spaces` and `yabai -m space --focus`.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/space-indicator/ArtifactcatSpaces.swift"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/artifactcat-spaces"
STATE_DIR="$HOME/.local/share/artifactcat"
LABEL=com.artifactcat.space-indicator
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

mkdir -p "$BIN_DIR" "$STATE_DIR" "$(dirname "$PLIST")"

temp_bin="$(mktemp "${TMPDIR:-/tmp}/artifactcat-spaces.XXXXXX")"
cleanup() {
  rm -f "$temp_bin"
}
trap cleanup EXIT

xcrun swiftc -O -swift-version 5 "$SRC" -o "$temp_bin"

launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
mv "$temp_bin" "$BIN"
chmod 755 "$BIN"
# Record which source the installed binary was built from (parity checks).
shasum -a 256 "$SRC" | cut -d ' ' -f 1 > "$STATE_DIR/space-indicator.source.sha256"

sed "s#@@BIN@@#$BIN#" "$ROOT/space-indicator/$LABEL.plist" > "$PLIST"
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"

echo "Installed the Space indicator ($BIN) as $LABEL."
