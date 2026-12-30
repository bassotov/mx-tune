#!/bin/bash
# Build MX Tune, sign it with a stable identity (so the Accessibility grant survives rebuilds),
# and install it to ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

APP=".build/MX Tune.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN/MXTune" "$APP/Contents/MacOS/MXTune"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# One icon for both products: the droplet's Icon Composer document, compiled the way
# `droppykit build` compiles it, so Finder and Privacy & Security show the same mark.
# Absolute: actool hands the work to a background process that outlives it, and resolves a relative
# path from whatever folder that process was started in (Droplet/, after `droppykit build`).
ICON_SOURCE="$PWD/Droplet/.droppykit/Mxtune.icon"
if [ -d "$ICON_SOURCE" ] && xcrun --find actool >/dev/null 2>&1; then
  mkdir -p "$APP/Contents/Resources"
  ICON_BUILD="$(mktemp -d)"
  if xcrun actool --output-format human-readable-text --app-icon Mxtune \
      --output-partial-info-plist "$ICON_BUILD/icon.plist" --platform macosx --target-device mac \
      --minimum-deployment-target 26.0 --compile "$ICON_BUILD" "$ICON_SOURCE" >"$ICON_BUILD/actool.log" 2>&1; then
    for artifact in "$ICON_BUILD/Mxtune.icns" "$ICON_BUILD/Assets.car"; do
      [ -f "$artifact" ] && cp "$artifact" "$APP/Contents/Resources/"
    done
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string Mxtune" "$APP/Contents/Info.plist" >/dev/null 2>&1 || true
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string Mxtune" "$APP/Contents/Info.plist" >/dev/null 2>&1 || true
  else
    # Fail loudly: a quiet note here once shipped an app with no icon at all.
    cat "$ICON_BUILD/actool.log" >&2
    echo "error: actool could not compile $ICON_SOURCE" >&2
    exit 1
  fi
  rm -rf "$ICON_BUILD"
fi

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Signed with: ${IDENTITY:-ad-hoc (Accessibility must be re-granted after each rebuild)}"

DEST="$HOME/Applications/MX Tune.app"
if pgrep -x MXTune >/dev/null; then
  osascript -e 'quit app "MX Tune"' || true
  sleep 1
fi
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
open "$DEST"
echo "Installed: $DEST"
