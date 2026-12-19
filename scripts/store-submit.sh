#!/bin/bash
# Stage the droplet for the Droppy Store and run droppykit there.
#
# Droplet/Sources/Mxtune/ links the app's shared files (relative symlinks). The Store repository
# gets a plain copy of the folder (`droppykit submit` uses `rsync -a`), so links would land there
# broken. This copies Droplet/ with every link resolved into .build/store/mxtune and runs
# droppykit from that copy.
#
#   scripts/store-submit.sh            # stage and validate
#   scripts/store-submit.sh submit     # stage, validate, then open the merge request
set -euo pipefail
cd "$(dirname "$0")/.."

DROPPYKIT="${DROPPYKIT:-$(command -v droppykit || echo "$HOME/Documents/github/droppykit/Scripts/droppykit")}"
STAGE=".build/store/mxtune"

rm -rf "$STAGE"
mkdir -p "$STAGE"
# -L copies what each link points at. Build output and local agent files stay behind.
rsync -aL --delete \
  --exclude '.build/' --exclude 'shots/' --exclude '.swiftpm/' --exclude '.DS_Store' \
  --exclude '.mcp.json' --exclude '.cursor/' --exclude '.claude/' \
  Droplet/ "$STAGE/"

if find "$STAGE" -type l | grep -q .; then
  echo "error: links survived staging:" >&2
  find "$STAGE" -type l >&2
  exit 1
fi
echo "Staged: $STAGE"

cd "$STAGE"
"$DROPPYKIT" validate
if [ "${1:-}" = "submit" ]; then
  "$DROPPYKIT" submit
fi
