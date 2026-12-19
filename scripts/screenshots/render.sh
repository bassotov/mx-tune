#!/bin/bash
# Re-renders every screenshot: the README's (docs/screenshots/) and the Droppy Store's
# (Droplet/Assets/Screenshot-N.png, listed in Droplet/droplet.json).
#
#   scripts/screenshots/render.sh              build, capture, compose
#   scripts/screenshots/render.sh --compose    reuse the last captures (copy or layout changes only)
#   scripts/screenshots/render.sh --validate   then run `droppykit validate` on the droplet
#
# Nothing opens on screen and no mouse is needed: the tool renders offscreen with sample data.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SPEC="$HERE/scenes.json"
CACHE="$ROOT/.cache"
RAW="$CACHE/screens/raw"
WALLS="$CACHE/backgrounds"
OUT="$ROOT/docs/screenshots"

compose_only=0
validate=0
for arg in "$@"; do
    case "$arg" in
        --compose) compose_only=1 ;;
        --validate) validate=1 ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

pin() { # the DroppyKit version a Package.resolved pins
    [ -f "$1" ] && /usr/bin/plutil -extract pins.0.state.version raw -o - "$1" 2>/dev/null || echo "?"
}

echo "==> Building the screenshot tool"
swift build -c release --arch arm64 --package-path "$HERE" 2>&1 | grep -Ev '^\[[0-9]+/[0-9]+\]' || true
BIN="$(swift build -c release --arch arm64 --package-path "$HERE" --show-bin-path)/MXTuneShots"
[ -x "$BIN" ] || { echo "error: build failed" >&2; exit 1; }

droplet_pin="$(pin "$ROOT/Droplet/Package.resolved")"
shots_pin="$(pin "$HERE/Package.resolved")"
if [ "$droplet_pin" != "$shots_pin" ]; then
    echo "warning: the droplet pins DroppyKit $droplet_pin, the screenshot tool $shots_pin." >&2
    echo "         Run 'swift package update --package-path scripts/screenshots' to match." >&2
fi

echo "==> Backgrounds (cached in .cache/backgrounds)"
mkdir -p "$WALLS"
"$BIN" backgrounds "$SPEC" | while IFS=$'\t' read -r name url; do
    file="$WALLS/$name.png"
    if [ -s "$file" ]; then
        echo "  $name (cached)"
        continue
    fi
    echo "  $name <- $url"
    curl -fsSL --retry 2 -A "Mozilla/5.0 (Macintosh)" -o "$file.part" "$url"
    mv "$file.part" "$file"
done

if [ "$compose_only" = 0 ] || [ ! -f "$RAW/captures.json" ]; then
    echo "==> Capturing the UI offscreen"
    rm -rf "$RAW"
    "$BIN" capture "$RAW"
fi

echo "==> Composing"
"$BIN" compose "$SPEC" --raw "$RAW" --backgrounds "$WALLS" --out "$OUT" \
    --store-assets "$ROOT/Droplet/Assets" --manifest "$ROOT/Droplet/droplet.json"

if [ "$validate" = 1 ]; then
    echo "==> droppykit validate"
    DROPPYKIT="$(command -v droppykit || echo "$HOME/Documents/github/droppykit/Scripts/droppykit")"
    (cd "$ROOT/Droplet" && "$DROPPYKIT" validate)
fi

echo "Done: $OUT"
