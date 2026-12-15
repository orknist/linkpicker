#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

"$ROOT/scripts/build.sh" --skip-tests

APP="$ROOT/dist.noindex/LinkPicker.app"
ZIP="$ROOT/dist.noindex/LinkPicker.zip"
rm -f "$ZIP"
# Skip Finder AppleDouble files so the Homebrew zip stays a plain app bundle.
COPYFILE_DISABLE=1 ditto -c -k --norsrc --keepParent "$APP" "$ZIP"

echo "Wrote $ZIP"
shasum -a 256 "$ZIP"
