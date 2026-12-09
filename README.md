# Artifactcat's macOS setup

A reproducible Linux-style macOS rice built around yabai, skhd, JankyBorders,
Ghostty, Karabiner-Elements, and the native macOS menu bar.

## Install

Prerequisite: macOS and [Homebrew](https://brew.sh). Then run one command from
the checkout:

```bash
./install.sh
```

The installer installs the required packages (yabai is built from source),
backs up existing managed configuration, copies this repository's
configuration into `~/.config`, and starts yabai, skhd, and JankyBorders. It
also quits and uninstalls AeroSpace and removes the old custom Space-indicator
files when they are present.

Afterward, follow the short manual checklist in
[POST-INSTALL.md](POST-INSTALL.md). The most important steps are granting
macOS permissions, enabling the Karabiner Hyper-key rule, and (optionally)
partly disabling SIP for yabai's scripting addition.

## Read next

- [HOTKEYS.md](HOTKEYS.md) — the everyday shortcut cheat sheet.
- [POST-INSTALL.md](POST-INSTALL.md) — permissions, verification, and known
  behavior.
- `config/` — the source-of-truth configuration copied by the installer.
- `scripts/install-terminal-banner.sh` — installs the neofetch wrapper and
  live CAVA equalizer used by new interactive zsh sessions.
- `scripts/install-allow-helper.sh` — installs the `allow` zsh alias for
  removing the download quarantine marker from a trusted app.
- `scripts/restore-dock.sh` — restores a visible Dock if auto-hide has made it
  appear missing.
- `scripts/install-yabai-sudoers.sh` — lets yabai load its scripting addition
  without a password; rerun after every yabai rebuild.
- `scripts/install-patched-yabai.sh` — builds the patched yabai (see
  `yabai/yabai.rb` and `yabai/patches`).
- `scripts/install-patched-borders.sh` — builds the patched JankyBorders
  (see `borders/borders.rb` and `borders/patches`).
- `scripts/install-space-indicator.sh` — builds and starts the menu bar
  Space indicator (`~/.local/bin/artifactcat-spaces`, LaunchAgent
  `com.artifactcat.space-indicator`).
- `scripts/install-chess-draw.sh` — builds and starts the Chess.com draw
  helper (hold Caps Lock to draw arrows; `~/.local/bin/artifactcat-chess-draw`,
  LaunchAgent `com.artifactcat.chess-draw`).
- `scripts/check-yabai-sa.sh` — reports which scripting-addition features
  work on the current macOS build.
- `scripts/revert-to-aerospace.sh` — undoes the yabai migration and reinstalls
  the AeroSpace setup from the `aerospace-baseline` git tag.
- `Brewfile` — the Homebrew dependencies used by `install.sh`.

## Design choices

- yabai provides BSP tiling, focus, and native Spaces; skhd provides the
  window hotkeys. Karabiner only supplies the Caps Lock Hyper key, the
  Caps+Tab layer, and the Caps+M macro, which skhd cannot do.
- JankyBorders provides the focused/inactive colored window outlines; it is a
  visual layer, not another window manager. It is a patched build (upstream
  v1.9.0 plus `borders/patches`) that keeps borders steady on instant Space
  switches instead of blinking (upstream issue #79).
- Ghostty is transparent and uses native macOS blur.
- New interactive zsh sessions keep the neofetch banner and add a monochrome
  three-row audio-reactive equalizer with 21 wider columns
  and gaps between them, inset two characters from neofetch's left edge while
  Spotify is open, followed by a now-playing artist/title line and spacing
  before the prompt. The bars keep animating in place (up to 60 FPS) while you
  type, pause while commands run, and stop once output scrolls the banner away.
  Neither the equalizer nor the now-playing line is attached to the command
  prompt: they are repainted into their own rows by zle file-descriptor
  handlers that verify the screen position with cursor-position reports.
- CAVA reads the macOS system-output mix through CoreAudio tap support; the
  bars are driven by audio levels, not Spotify track metadata.
- The native menu bar stays enabled. Workspaces are native macOS Spaces.
- On macOS 27, SIP must be partly disabled: yabai can only switch Spaces and
  move windows between them through its scripting addition there (Apple
  rejects the SIP-enabled routes on 27.3). On older macOS the addition is an
  extra: instant switching and automatic creation of the six Spaces.
- yabai is a patched build until upstream supports macOS 27: upstream commit
  `b96339d` plus the community macOS 27 scripting-addition patches in
  `yabai/patches` (asmvik/yabai#2832, #2853), built by
  `scripts/install-patched-yabai.sh` as the Homebrew formula
  `artifactcat/local/yabai`. Moving a Space to another display is not
  available on macOS 27 yet. After any rebuild, rerun
  `scripts/install-yabai-sudoers.sh` and re-add yabai in System Settings.
- A small native menu bar item (`space-indicator/`, built by
  `scripts/install-space-indicator.sh`) shows all Spaces: the current one as a
  filled tile, Spaces with windows as numbers, empty ones as dots. Clicking it
  opens a menu of Spaces and their apps; choose one to switch. yabai signals redraw it instantly, and it needs no permissions.
- The `allow` helper only removes `com.apple.quarantine` from an explicitly
  supplied path; it does not bypass malware detection or privacy permissions.
- The current layout uses 12px inner/side/bottom gaps, a 7px top gap, and 7px
  borders.

## Going back to AeroSpace

The last AeroSpace version of this project is tagged `aerospace-baseline`.
`bash scripts/revert-to-aerospace.sh` restores the live setup from that tag;
the script prints the few steps that need your password or Recovery mode.

## Useful links

- [yabai wiki](https://github.com/asmvik/yabai/wiki)
- [yabai repository](https://github.com/asmvik/yabai)
- [skhd repository](https://github.com/asmvik/skhd)
- [JankyBorders repository](https://github.com/FelixKratz/JankyBorders)
- [Ghostty documentation](https://ghostty.org/docs)
- [Karabiner-Elements documentation](https://karabiner-elements.pqrs.org/docs/)
- [Homebrew](https://brew.sh)
