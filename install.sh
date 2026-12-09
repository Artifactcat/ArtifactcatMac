#!/usr/bin/env bash
set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "This setup is for macOS only."
  exit 1
fi

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew is required. Install it from https://brew.sh and rerun this script."
  exit 1
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.config/artifactcat-macos-setup-backup-$STAMP"
UID_VALUE="$(id -u)"
mkdir -p "$BACKUP"

backup_and_copy_dir() {
  local name="$1"
  local src="$ROOT/config/$name"
  local dst="$HOME/.config/$name"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "Backing up $dst -> $BACKUP/$name"
    mv "$dst" "$BACKUP/$name"
  fi
  mkdir -p "$(dirname "$dst")"
  cp -R "$src" "$dst"
}

backup_and_copy_file() {
  local src="$1"
  local dst="$2"
  local backup_name="$3"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "Backing up $dst -> $BACKUP/$backup_name"
    mv "$dst" "$BACKUP/$backup_name"
  fi
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
}

backup_and_remove() {
  local path="$1"
  local backup_name="$2"
  if [ -e "$path" ] || [ -L "$path" ]; then
    echo "Removing legacy path after backup: $path"
    mv "$path" "$BACKUP/$backup_name"
  fi
}

echo "Switching to yabai + skhd and removing the AeroSpace stack..."

# Quit AeroSpace and the retired custom menu-bar item before replacing their
# files. Existing paths are moved into this run's backup directory so a failed
# migration is recoverable (scripts/revert-to-aerospace.sh restores AeroSpace).
if /usr/bin/pgrep -x AeroSpace >/dev/null 2>&1; then
  /usr/bin/osascript -e 'tell application "AeroSpace" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 60); do
    /usr/bin/pgrep -x AeroSpace >/dev/null 2>&1 || break
    /bin/sleep 0.05
  done
  /usr/bin/killall AeroSpace >/dev/null 2>&1 || true
fi
launchctl bootout "gui/$UID_VALUE/com.artifactdog.macos-setup.space-indicator" >/dev/null 2>&1 || true

backup_and_remove "$HOME/.config/aerospace" aerospace
backup_and_remove "$HOME/.aerospace.toml" aerospace.toml
backup_and_remove "$HOME/.yabairc" yabairc
backup_and_remove "$HOME/.skhdrc" skhdrc
backup_and_remove "$HOME/.local/bin/artifactdog-space-indicator" artifactdog-space-indicator
backup_and_remove "$HOME/Library/LaunchAgents/com.artifactdog.macos-setup.space-indicator.plist" com.artifactdog.macos-setup.space-indicator.plist
backup_and_remove "$HOME/Library/Caches/artifactdog-space-indicator-swift" artifactdog-space-indicator-swift

if brew list --cask aerospace >/dev/null 2>&1; then
  brew uninstall --cask aerospace
fi
if brew tap | grep -Fxq 'nikitabobko/tap'; then
  brew untap nikitabobko/tap >/dev/null 2>&1 || true
fi

# Migrate an install made under the old Artifactdog name: the helper folder,
# banner, Karabiner asset, enabled Karabiner rules and .zshrc blocks now use
# Artifactcat. Each changed file is backed up first.
if [ -d "$HOME/.config/artifactdog" ]; then
  if [ -e "$HOME/.config/artifactcat" ]; then
    backup_and_remove "$HOME/.config/artifactdog" artifactdog-config
  else
    echo "Moving $HOME/.config/artifactdog -> $HOME/.config/artifactcat"
    mv "$HOME/.config/artifactdog" "$HOME/.config/artifactcat"
  fi
fi
backup_and_remove "$HOME/.local/bin/artifactdog-terminal-banner" artifactdog-terminal-banner
backup_and_remove "$HOME/.config/karabiner/assets/complex_modifications/artifactdog-hyper.json" artifactdog-hyper.json
if [ -f "$HOME/.config/karabiner/karabiner.json" ] \
  && grep -Fq 'artifactdog_caps_held' "$HOME/.config/karabiner/karabiner.json"; then
  cp "$HOME/.config/karabiner/karabiner.json" "$BACKUP/karabiner.json"
  sed -i '' 's/artifactdog_caps_held/artifactcat_caps_held/g' "$HOME/.config/karabiner/karabiner.json"
fi
if [ -f "$HOME/.zshrc" ] && grep -Fq '# >>> Artifactdog ' "$HOME/.zshrc"; then
  cp "$HOME/.zshrc" "$BACKUP/zshrc"
  sed -i '' \
    -e 's/^# >>> Artifactdog /# >>> Artifactcat /' \
    -e 's/^# <<< Artifactdog /# <<< Artifactcat /' \
    -e 's#\.local/bin/artifactdog-terminal-banner#.local/bin/artifactcat-terminal-banner#' \
    -e 's#\.config/artifactdog/terminal-equalizer\.zsh#.config/artifactcat/terminal-equalizer.zsh#' \
    "$HOME/.zshrc"
fi

# skhd comes from its author's tap. Homebrew refuses formulae from a
# third-party tap until they are trusted; trust exactly this one.
brew tap asmvik/formulae
if brew trust --help >/dev/null 2>&1; then
  brew trust --formula asmvik/formulae/skhd
fi

echo "Installing the dependencies listed in Brewfile..."
bash -n \
  "$ROOT/install.sh" \
  "$ROOT"/config/yabai/*.sh \
  "$ROOT/config/yabai/yabairc" \
  "$ROOT"/scripts/*.sh
zsh -n "$ROOT/config/zsh/artifactcat-terminal-equalizer.zsh"
brew bundle --file="$ROOT/Brewfile"

# yabai: pinned upstream commit plus the macOS 27 scripting-addition patches,
# built through the local Homebrew tap artifactcat/local.
bash "$ROOT/scripts/install-patched-yabai.sh"

# borders: upstream v1.9.0 plus the Space-switch blink fix in borders/patches,
# built through the same local tap.
bash "$ROOT/scripts/install-patched-borders.sh"

if [ "$(uname -m)" = "arm64" ]; then
  if ! brew list --cask raycast >/dev/null 2>&1; then
    brew install --cask raycast
  fi
else
  echo "Skipping Raycast Homebrew install on Intel. Install a compatible Raycast build manually if desired."
fi

backup_and_copy_dir yabai
backup_and_copy_dir skhd
backup_and_copy_dir borders
backup_and_copy_dir cava
backup_and_copy_dir ghostty
backup_and_copy_file \
  "$ROOT/karabiner/artifactcat-hyper.json" \
  "$HOME/.config/karabiner/assets/complex_modifications/artifactcat-hyper.json" \
  artifactcat-hyper.json

bash "$ROOT/scripts/install-terminal-banner.sh"
bash "$ROOT/scripts/install-allow-helper.sh"
bash "$ROOT/scripts/install-space-indicator.sh"
bash "$ROOT/scripts/install-chess-draw.sh"

# Keep the separate Globe/Fn key available for language switching. This does
# not change the Caps Lock -> Hyper mapping used by skhd.
defaults write com.apple.HIToolbox AppleFnUsageType -int 1

chmod +x \
  "$HOME/.config/borders/bordersrc" \
  "$HOME/.config/yabai/yabairc" \
  "$HOME"/.config/yabai/*.sh

# Fully qualified: a stock felixkratz/formulae/borders may also be tapped.
brew services restart artifactcat/local/borders
yabai --restart-service >/dev/null 2>&1 || yabai --start-service
skhd --restart-service >/dev/null 2>&1 || skhd --start-service
open -a Karabiner-Elements || true

echo
echo "yabai and skhd are active. Existing configs (if any) were moved to: $BACKUP"
echo "Now read POST-INSTALL.md: grant permissions, partly disable SIP and run"
echo "scripts/install-yabai-sudoers.sh for the scripting addition (Spaces on macOS 27)."
