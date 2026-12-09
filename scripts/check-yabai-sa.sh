#!/usr/bin/env bash
set -euo pipefail

# Ask the loaded yabai scripting addition which features work on this macOS
# build. The addition can load into Dock.app yet support nothing when Apple's
# Dock changes faster than yabai's patterns (as on macOS 27.3 with unpatched
# yabai HEAD-b96339d, where every feature reports MISSING). With the patched
# build, macOS 27 reports 0x4D: everything except window placement (dppm),
# moving Spaces between displays and set-front-window, which do not exist in
# the macOS 27 Dock.

SOCKET="/tmp/yabai-sa_$(id -un).socket"

echo "SIP:        $(csrutil status | head -n 1)"
echo "boot-args:  $(nvram boot-args 2>/dev/null | cut -f 2- || printf 'none')"
echo "yabai:      $(yabai --version 2>/dev/null || printf 'not installed') ($(brew list --versions yabai 2>/dev/null || true))"

if [ ! -S "$SOCKET" ]; then
  echo "Scripting addition: not loaded (no $SOCKET)."
  exit 1
fi

/usr/bin/python3 -I - "$SOCKET" <<'PY'
import socket, struct, sys

sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.settimeout(2)
sock.connect(sys.argv[1])
sock.send(bytes([1, 0, 1]))  # length 1, SA_OPCODE_HANDSHAKE
reply = sock.recv(4096)
sock.close()

version, _, rest = reply.partition(b"\0")
attrib = struct.unpack("<I", rest[:4])[0]
features = {
    0x01: "Space list access (needed by everything below)",
    0x02: "Window placement on Spaces",
    0x04: "Create Spaces",
    0x08: "Destroy Spaces",
    0x10: "Move Spaces between displays",
    0x20: "Set front window",
    0x40: "Disable Space animation",
}
print(f"Scripting addition payload v{version.decode()} (attrib {attrib:#04x})")
for bit, name in features.items():
    print(f"  {'ok     ' if attrib & bit else 'MISSING'} {name}")
import platform
major = int(platform.mac_ver()[0].split(".")[0] or 0)
needed = (0x01 | 0x04 | 0x08 | 0x40) if major == 27 else 0x7F
sys.exit(0 if attrib & needed == needed else 2)
PY
