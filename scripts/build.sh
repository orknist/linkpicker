#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ "${1:-}" != "--skip-tests" ]]; then
  swift test --disable-sandbox
fi

swift build -c release --product LinkPicker --disable-sandbox
BIN_DIR="$(swift build -c release --product LinkPicker --show-bin-path --disable-sandbox)"
APP="$ROOT/dist/LinkPicker.app"
ICONSET="$ROOT/Packaging/AppIcon.iconset"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ROOT/dist"
cp "$BIN_DIR/LinkPicker" "$APP/Contents/MacOS/LinkPicker"
cp "$ROOT/Packaging/Info.plist" "$APP/Contents/Info.plist"
chmod +x "$APP/Contents/MacOS/LinkPicker"

iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
"$LSREGISTER" -f "$APP"
echo "Built $APP"
