#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist.noindex/LinkPicker.app"
DEST="${HOME}/Applications/LinkPicker.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ ! -d "$APP" ]]; then
  "$ROOT/scripts/build.sh"
fi

mkdir -p "${HOME}/Applications"
osascript -e 'tell application "LinkPicker" to quit' >/dev/null 2>&1 || true
sleep 0.4
rm -rf "$DEST"
ditto "$APP" "$DEST"
"$LSREGISTER" -f "$DEST"
open "$DEST"

cat <<EOF
Installed ${DEST}

Choose LinkPicker as the default browser in either of these places:

1. LinkPicker Settings → Set LinkPicker as Default Browser…
   macOS asks you to confirm. Cancelling leaves your current browser in place.
2. System Settings → Desktop & Dock → Default web browser.

LinkPicker does not change that setting by itself.
EOF
