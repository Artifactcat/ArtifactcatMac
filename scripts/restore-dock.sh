#!/usr/bin/env bash
set -euo pipefail

/usr/bin/defaults write com.apple.dock autohide -bool false
/usr/bin/killall Dock

echo "Restored the Dock and disabled Dock auto-hide."
