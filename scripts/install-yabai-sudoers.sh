#!/usr/bin/env bash
set -euo pipefail

# Allow yabai to load its scripting addition without a password prompt.
# The rule is pinned to the SHA-256 of the current yabai binary, so it must be
# rerun after every yabai rebuild or upgrade (brew upgrade --fetch-HEAD yabai).
#
# This only takes effect once System Integrity Protection is partly disabled;
# see POST-INSTALL.md. It asks for your administrator password via sudo.

SUDOERS_FILE=/private/etc/sudoers.d/yabai

YABAI_BIN="$(command -v yabai || true)"
if [ -z "$YABAI_BIN" ]; then
  echo "yabai is not installed." >&2
  exit 1
fi

hash="$(shasum -a 256 "$YABAI_BIN" | cut -d ' ' -f 1)"
rule="$(id -un) ALL=(root) NOPASSWD: sha256:$hash $YABAI_BIN --load-sa"

temp_file="$(mktemp "${TMPDIR:-/tmp}/artifactcat-yabai-sudoers.XXXXXX")"
cleanup() {
  rm -f "$temp_file"
}
trap cleanup EXIT
printf '%s\n' "$rule" > "$temp_file"

echo "Installing $SUDOERS_FILE:"
echo "  $rule"
sudo /usr/sbin/visudo -cf "$temp_file"
sudo /usr/bin/install -m 0440 -o root -g wheel "$temp_file" "$SUDOERS_FILE"

if sudo -n "$YABAI_BIN" --load-sa 2>/dev/null; then
  echo "Scripting addition loaded."
else
  echo "Rule installed, but the scripting addition did not load yet."
  echo "Check that SIP is partly disabled (csrutil status) and that the"
  echo "arm64e boot argument is set on Apple Silicon; see POST-INSTALL.md."
fi
