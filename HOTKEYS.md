# Artifactcat's macOS setup — hotkeys

Keep **Caps Lock** held while pressing the second key. Karabiner turns Caps
Lock into the Hyper modifier:

`Control + Option + Command`

yabai owns tiling, focus, and Spaces; skhd owns these bindings
(`~/.config/skhd/skhdrc`). Karabiner only provides the Caps Lock Hyper key,
the Caps+Tab layer, and the Caps+M macro. The native macOS menu bar remains
enabled. Raycast keeps its own **Caps + Space** binding.

Caps + M types `meow` with the English input source and `мяу` with the
standard Russian input source. Hold Caps first; the Tab/Shift layer is excluded.
Other input languages do not activate this text macro.

The separate **Globe/Fn** key remains a macOS input-source switch; it is not
part of the Caps Lock Hyper modifier.

Hold **Caps Lock first**, then hold **Tab**, then press the shortcut key for the
Tab layer. Normal Tab behavior is unchanged when Caps Lock is not held. The
original Caps+Shift combinations remain available as an alternate path.

## Window and app control

| Hotkey | Action |
|---|---|
| **Caps + W** | Close the focused window; quit the app if it was that app's last window |
| **Caps + Q** | Quit the application owning the focused window |
| **Caps + F** | yabai zoom-fullscreen with border clearance, without creating a separate macOS Space |
| **Caps + Tab + F** | Native macOS fullscreen; removes the title bar and fills the display |
| **Caps + Tab + E** | Toggle floating / tiled |
| **Caps + Enter** | Open a new Ghostty window with smart alternating BSP placement |
| **Caps + N** | Open a new Finder window at the home folder |
| **Caps + Space** | Open Raycast (Raycast-owned binding) |
| **Caps + M** | Type `meow` in English / `мяу` in Russian (Karabiner-owned; no Enter) |

W is the normal close action. When it targets an app's last window, the
close script quits that app instead, preventing headless terminal processes from
accumulating. Ghostty's close confirmation is disabled because this is an
intentional terminal-close workflow; running processes in that terminal are
terminated immediately. Q is the explicit whole-application quit action.
Background/menu-bar apps with no focused window are not targeted.

The float/tile toggle is on Caps+Tab+E; physical Caps+Shift+E remains an
alternate path for the same action.

## Focus and move windows

Mouse focus is disabled: moving the pointer over a tiled window does not make
it active.

| Hotkey | Action |
|---|---|
| **Caps + I** | Focus up |
| **Caps + J** | Focus left |
| **Caps + K** | Focus down |
| **Caps + L** | Focus right |
| **Caps + Tab + I/J/K/L** | Move the focused window up / left / down / right |

yabai runs a BSP layout. The first two windows on a Space create a
left/right root. After that, a new window is split inside whichever pane is
focused, using the opposite axis of that pane's parent. Therefore a focused
left or right pane gets its new window below it; the next window alternates
to the other axis inside the newly focused pane. Moving a window (Caps+Tab+
I/J/K/L) warps it to that side of the tree.

This policy applies to every app, not only Ghostty: yabai's focus signals keep
the next split direction in step with the focused pane. The Ghostty launcher
also sets it explicitly, and a lock plus a short window-appearance wait make
rapid Caps+Enter presses serialize instead of repeating the same split.
System Settings, Calculator, Karabiner-Elements, and Raycast remain
intentionally floating because they are utility panels rather than workspace
windows.

## Spaces and displays

yabai uses native macOS Spaces (Mission Control desktops), numbered 1–6
across all displays. With the scripting addition loaded, switching is instant
and missing Spaces are created automatically. On macOS 27 the addition (and
the patched yabai build) is required for switching and sending windows to
Spaces at all; on older macOS it only removes the slide animation and creates
the six Spaces.
The menu bar shows every Space: the current one as a filled tile, Spaces
with windows as their number, empty Spaces as a dot. Click it for a menu that
lists each Space with its apps; choose a Space to switch to it.

| Hotkey | Action |
|---|---|
| **Caps + 1…6** | Focus Space 1–6 |
| **Caps + Tab + 1…6** | Send the focused window to Space 1–6 |
| **Caps + P** | Switch to the previously focused Space |
| **Caps + D** | Move the focused window to the next display and focus it |
| **Caps + Tab + D** | Move the current Space to the next display (scripting addition; not available on macOS 27 yet) |

## Layout and resizing

| Hotkey | Action |
|---|---|
| **Caps + B** | Balance tile sizes |
| **Caps + T** | Flip the split axis of the focused pane's parent |
| **Caps + A** | Restore the BSP layout on the current Space |
| **Caps + S** | Enter resize mode |
| **I / K** in resize mode | Make the window shorter / taller |
| **J / L** in resize mode | Make the window narrower / wider |
| **S / B** in resize mode | Shrink / grow along the focused pane's split axis |
| **R** in resize mode | Return to normal mode |

Non-letter triggers are the workspace numbers, **Space** for Raycast, and
**Enter** for Ghostty.

## Chess.com: draw with Caps Lock

On a Chess.com tab (Chrome, Brave, Safari, Firefox, Arc or Edge; the
window title must contain "Chess.com"), Caps Lock also works as the right
mouse button for drawing on the board:

| Action | Result |
|---|---|
| **Hold Caps**, move to another square, **release Caps** | Draw an arrow |
| **Tap Caps** over a square | Highlight the square (right click) |

Hyper chords are unaffected: pressing any key or clicking while Caps is held
(Caps+1, Caps+Space, Caps+Tab, ...) cancels the drawing, and the pointer must
move a few points before an arrow starts. Typing in the game chat works
normally because Caps never types. Arrows use the default color, because the
drag is sent without modifier keys. Tapping Caps off the board right-clicks
there, which opens the browser's context menu. Everywhere else Caps is only
Hyper.

The `artifactcat-chess-draw` helper (`chess-draw/ArtifactcatChessDraw.swift`)
implements this, not skhd or Karabiner.

## If something feels wrong

1. Check that Karabiner's Hyper rule is enabled.
2. Check that **yabai** and **skhd** are enabled under **System Settings →
   Privacy & Security → System & App Protection Override** (called
   **Accessibility** before macOS 27). A yabai rebuild needs this again.
3. Check yabai's state and logs:

   ```bash
   yabai -m query --spaces
   yabai -m query --windows --space
   tail /tmp/yabai_$USER.err.log /tmp/skhd_$USER.err.log
   ```

4. Restart yabai, skhd, and borders together:

   ```bash
   bash ~/.config/yabai/restart-window-stack.sh
   ```
