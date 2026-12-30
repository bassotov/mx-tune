#!/bin/bash
# Mid-press handover test: one copy of MX Tune is switched off while a mouse button is held, and a
# second copy has to take over without a stuck, lost or doubled press. Someone has to be at the mouse:
# it says what to press. Turn MX Tune off in Droppy and quit the menu bar app first.
set -euo pipefail
cd "$(dirname "$0")"

LOCK="$HOME/Library/Application Support/MX Tune/mouse.lock"
if [ -e "$LOCK" ] && lsof -t "$LOCK" >/dev/null 2>&1; then
  echo "error: MX Tune is using the mouse ($(cat "$LOCK")). Switch it off first." >&2
  exit 2
fi

swift build -c release
# A throwaway home, so your own config is neither read nor written.
FAKE_HOME="$(mktemp -d)"
trap 'rm -rf "$FAKE_HOME"' EXIT
mkdir -p "$FAKE_HOME/Library/Application Support/MX Tune"
cat > "$FAKE_HOME/Library/Application Support/MX Tune/config.json" <<'JSON'
{"appOverrides":{},"buttons":{
  "back":{"shortcut":{"_0":{"display":"F18","keyCode":79,"modifiers":0}}},
  "forward":{"shortcut":{"_0":{"display":"F17","keyCode":64,"modifiers":0}}},
  "hapticPanel":{"shortcut":{"_0":{"display":"F19","keyCode":80,"modifiers":0}}},
  "gesture":{"shortcut":{"_0":{"display":"F20","keyCode":90,"modifiers":0}}}}}
JSON
CFFIXED_USER_HOME="$FAKE_HOME" "$(swift build -c release --show-bin-path)/HandoverTest" "$@"
