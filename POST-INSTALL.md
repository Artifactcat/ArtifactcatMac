# Artifactcat's macOS setup — install and finish

For the compact everyday reference, see [HOTKEYS.md](HOTKEYS.md). For the
one-command install, see [README.md](README.md).

## 1. Run the installer

From this folder:

```bash
./install.sh
```

The installer installs dependencies from `Brewfile` (yabai is built from
source, which needs the Xcode command-line tools), backs up existing managed
files to the printed backup folder, applies the repository config, starts
yabai and skhd as login services, and keeps the native macOS menu bar. It quits
and uninstalls AeroSpace and removes the old custom Space-indicator files when
they are present.

## 2. Complete the required macOS steps

### Enable the Hyper key

Open **Karabiner-Elements → Complex Modifications → Add predefined rule** and
enable:

**Caps Lock → Hyper (Control + Option + Command)**

Caps is now the Linux-style **Super/Hyper** key. Grant Karabiner any
permissions macOS asks for, including its Accessibility/Input Monitoring or
driver prompts. skhd turns Caps + key into yabai commands; Karabiner keeps
only the Hyper key itself, the Caps+Tab layer, and the Caps+M macro.

### Give yabai, skhd and JankyBorders permission

Open **System Settings → Privacy & Security → System & App Protection
Override** (called **Accessibility** before macOS 27; on macOS 27 the
Accessibility panel only lists assistive apps such as screen readers). Click
**+**, choose **yabai** and **skhd** under **Recently Requested** (they ask
for access each time their service starts), or use **Choose App…** with
**Command + Shift + G** and these paths:

```text
/opt/homebrew/bin/yabai
/opt/homebrew/bin/skhd
```

Allow each to control your entire Mac, then restart them:

```bash
bash ~/.config/yabai/restart-window-stack.sh
```

yabai is built locally and signed ad hoc, so every rebuild
(`scripts/install-patched-yabai.sh`) is a new binary to macOS: remove the old
yabai entry and re-add it in this list afterwards. If macOS names a different permission for
JankyBorders, approve that one as well.

### Give the Chess.com draw helper permission

The Caps Lock drawing on Chess.com (see HOTKEYS.md) runs as
`artifactcat-chess-draw`. In the same **System & App Protection Override**
list, click **+**, press **Command + Shift + G**, and add:

```text
~/.local/bin/artifactcat-chess-draw
```

The helper retries every 10 seconds, so it starts on its own once allowed.
It is built locally and signed ad hoc: `scripts/install-chess-draw.sh` only
rebuilds it when its source changed (or with `--force`), and after a rebuild
remove the old entry and add it again. To see what it decides, add
`ARTIFACTCAT_CHESS_DEBUG=1` under `EnvironmentVariables` in
`~/Library/LaunchAgents/com.artifactcat.chess-draw.plist`, reload the agent,
and read `/tmp/artifactcat-chess-draw.err.log`.

### Partly disable SIP for the scripting addition

Required on macOS 27: there, Space switching (Caps+1…6, Caps+P) and sending
windows to Spaces (Caps+Tab+1…6) only work through yabai's scripting
addition, because macOS 27.3 ignores yabai's SIP-enabled routes. On older
macOS this step is optional: it adds instant Space switching, creates the six
Spaces automatically, and lets Caps+Tab+D move a Space to another display (not
available on macOS 27 yet).

1. Shut down. Hold the power button until **Loading startup options** appears,
   choose **Options → Continue**, then **Utilities → Terminal**, and run:

   ```text
   csrutil enable --without fs --without debug --without nvram
   ```

2. Restart into macOS normally, then (Apple Silicon only) run and restart again:

   ```bash
   sudo nvram boot-args=-arm64e_preview_abi
   ```

3. Allow yabai to load the addition without a password prompt:

   ```bash
   bash scripts/install-yabai-sudoers.sh
   bash ~/.config/yabai/restart-window-stack.sh
   ```

Rerun `scripts/install-yabai-sudoers.sh` after every yabai rebuild: the rule
is pinned to the binary's checksum. To undo all of this, see
`scripts/revert-to-aerospace.sh`.

Check what the addition can actually do on this macOS build:

```bash
bash scripts/check-yabai-sa.sh
```

Unpatched yabai (`HEAD-b96339d`) reports every feature as MISSING on macOS
27.3. The patched build from `scripts/install-patched-yabai.sh` should report
Space list access, create/destroy Spaces and animation removal (attrib 0x4D);
the other three do not exist in the macOS 27 Dock. When upstream ships macOS 27
support, switch back with `brew uninstall yabai && brew install
asmvik/formulae/yabai`, then rerun the sudoers script and this check.

### Keep Globe for language switching

The installer sets the separate **Globe/Fn** key to **Change Input Source**.
If it still shows Emoji & Symbols or does nothing, open **System Settings →
Keyboard → Press Globe key to** and choose **Change Input Source**, then log
out and back in if macOS has not applied the change yet. This setting is
independent of the Caps Lock Hyper mapping.

## 3. Prepare Spaces and displays

yabai uses native macOS Spaces for Caps+1…6. With the scripting addition they
are created automatically; otherwise open Mission Control once and add
desktops until there are six. Keep **Displays have separate Spaces** enabled
and **Automatically rearrange Spaces based on most recent use** disabled
(System Settings → Desktop & Dock), so Space numbers stay stable.

The native macOS menu bar remains enabled. The Artifactcat Space indicator
sits in it, showing Spaces 1–6: the current one as a filled tile, Spaces with
windows as numbers, empty Spaces as dots. Click it for a menu listing each
Space with its apps; choose one to switch. If it
shows `–`, yabai is not running. To see what it currently displays:

```bash
cat /tmp/artifactcat-spaces-$(id -u).state
```

## 4. Transparent terminal

Ghostty is configured with 86% background opacity, native blur, and a
transparent macOS titlebar. Its close confirmation is disabled because the
configured Caps+W action intentionally closes the last terminal and quits
Ghostty. Fully quit and reopen Ghostty after installation so the setting is
applied to new windows.

When Spotify is open, new interactive shells show the three-row audio
equalizer with 21 wider columns and gaps directly below the neofetch banner,
inset two characters from its left edge, followed by the monochrome
now-playing artist/title line (refreshed every few seconds) and a blank spacer
before the normal prompt. CAVA reads the macOS system-output mix and the bars
keep animating in place while you type at the prompt. They are painted from the
background into their own rows, so the prompt is never blocked and the bars do
not follow the command line. They pause while a command runs and resume at the
next prompt. Once command output scrolls the banner up, or the terminal is
cleared or resized, the bars stop and their last frame stays behind with the
banner; open a new Ghostty window or tab to get a live one again.
Grant
Ghostty access under **System Settings
→ Privacy & Security → Screen & System Audio Recording → System Audio
Recording Only**. Open a new Ghostty window after granting permission.

### Approve a trusted downloaded app

The installer adds an `allow` alias to `~/.zshrc` for apps obtained from a
source you trust:

```bash
allow "/Applications/App Name.app"
```

This removes only macOS's `com.apple.quarantine` download marker, recursively
for that app bundle. It does not make an untrusted, damaged, unsigned, or
malicious app safe, and it does not grant Accessibility, Automation, Full Disk
Access, or other Privacy & Security permissions.

### Restore a hidden Dock

The Dock is a native macOS service. If it appears missing because auto-hide is
enabled, run:

```bash
bash scripts/restore-dock.sh
```

This changes only Dock auto-hide and restarts the Dock process. `Dock Extra
(Ghostty.app)` in Activity Monitor is a normal Ghostty helper and is not the
Dock itself.

## 5. Verify the setup

```bash
yabai --version
skhd --version
borders --version
csrutil status
yabai -m query --spaces
yabai -m query --windows --space
bash ~/.config/yabai/restart-window-stack.sh
```

Open Ghostty with **Caps + Enter** several times. The first two windows should
be side by side; each later window should split the currently focused pane on
the opposite axis, producing the alternating BSP/grid effect. The launcher
serializes rapid presses so a burst does not repeat the same orientation.
Other apps follow the same split policy through yabai's focus signals.

**Caps + Tab + E** toggles floating/tiled layout; physical **Caps + Shift + E**
is an alternate path for that toggle. The separate Globe/Fn key remains
available for the macOS input-source and emoji behavior configured in System
Settings.

Apps opened from Finder, the Dock, or their own menus are tiled by yabai and
split the focused pane by the same rule. Dialogs and other non-standard
windows stay floating (yabai's default), and System Settings, Calculator,
Karabiner-Elements, and Raycast stay floating by design.

Equal 12px inner and side/bottom gaps and a 7px top gap remain in effect.
JankyBorders draws the colored 7px active/inactive outlines. It is a patched
build (scripts/install-patched-borders.sh) so the outlines do not blink on
Space switches; `brew list --versions borders` shows `1.9.0-artifactcat.2`.

## Config locations

The installer applies these project files to the live setup:

```text
~/.config/yabai/yabairc
~/.config/yabai/*.sh          (split policy, launcher, close/quit, resize, ...)
~/.config/skhd/skhdrc
~/.config/borders/bordersrc
~/.config/cava/config
~/.config/ghostty/config
~/.config/karabiner/assets/complex_modifications/artifactcat-hyper.json
~/.config/artifactcat/terminal-equalizer.zsh
~/.local/bin/artifactcat-terminal-banner
~/.zshrc (Artifactcat allow helper section)
~/.local/bin/artifactcat-spaces                        (built from space-indicator/)
~/Library/LaunchAgents/com.artifactcat.space-indicator.plist
~/.local/bin/artifactcat-chess-draw                    (built from chess-draw/)
~/Library/LaunchAgents/com.artifactcat.chess-draw.plist
```

yabai handles tiling, focus, and Spaces; skhd handles the hotkeys.
JankyBorders is a separate visual layer for the colored borders. Ghostty
supplies the transparent terminal styling.

## Going back to AeroSpace

```bash
bash scripts/revert-to-aerospace.sh
```

It reinstalls the AeroSpace setup from the `aerospace-baseline` git tag and
then lists the manual steps: removing the sudoers rule and boot argument and
re-enabling SIP from Recovery with `csrutil enable`.
