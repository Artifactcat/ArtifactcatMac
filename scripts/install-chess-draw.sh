#!/usr/bin/env bash
set -euo pipefail

# Build the Artifactcat Chess.com draw helper (hold Caps Lock on a Chess.com
# tab to draw arrows; see chess-draw/ArtifactcatChessDraw.swift) and start it
# at login as a LaunchAgent. Needs the Xcode command-line tools for swiftc.
#
# The helper needs the System & App Protection Override permission
# (Accessibility before macOS 27). It is signed ad hoc, so macOS treats every
# rebuild as a new app: this script only rebuilds when the source changed (or
# with --force), and after a rebuild the old permission entry must be removed
# and the new binary added again.
#
# Usage: scripts/install-chess-draw.sh [--force]

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/chess-draw/ArtifactcatChessDraw.swift"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/artifactcat-chess-draw"
STATE_DIR="$HOME/.local/share/artifactcat"
SHA_FILE="$STATE_DIR/chess-draw.source.sha256"
LABEL=com.artifactcat.chess-draw
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

mkdir -p "$BIN_DIR" "$STATE_DIR" "$(dirname "$PLIST")"

source_sha="$(shasum -a 256 "$SRC" | cut -d ' ' -f 1)"
rebuild=1
if [[ "${1:-}" != "--force" && -x "$BIN" && -f "$SHA_FILE" \
  && "$(cat "$SHA_FILE")" == "$source_sha" ]]; then
  rebuild=0
fi

# Build first, so a failed build leaves the running helper alone.
if (( rebuild )); then
  temp_bin="$(mktemp "${TMPDIR:-/tmp}/artifactcat-chess-draw.XXXXXX")"
  trap 'rm -f "$temp_bin"' EXIT
  xcrun swiftc -O -swift-version 5 "$SRC" -o "$temp_bin"
  # A fixed identifier instead of the random temp-file name.
  codesign --force --sign - --identifier "$LABEL" "$temp_bin" 2>/dev/null
fi

launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true

if (( rebuild )); then
  mv "$temp_bin" "$BIN"
  chmod 755 "$BIN"
  echo "$source_sha" > "$SHA_FILE"
  echo "Built $BIN."
  echo "Grant it System & App Protection Override again (see POST-INSTALL.md)."
else
  echo "$BIN is up to date; not rebuilding (keeps its permission)."
fi

sed "s#@@BIN@@#$BIN#" "$ROOT/chess-draw/$LABEL.plist" > "$PLIST"
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"

echo "Started the Chess.com draw helper as $LABEL."
