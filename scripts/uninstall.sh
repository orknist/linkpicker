#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

unregister_bundle() {
  local app="$1"
  if [[ ! -d "$app" ]]; then
    return
  fi
  if [[ -x "$app/Contents/MacOS/LinkPicker" ]]; then
    "$app/Contents/MacOS/LinkPicker" --unregister-login-item >/dev/null 2>&1 || true
  fi
  osascript -e 'tell application "LinkPicker" to quit' >/dev/null 2>&1 || true
  sleep 0.4
  "$LSREGISTER" -u "$app" >/dev/null 2>&1 || true
  rm -rf "$app"
}

unregister_bundle "${HOME}/Applications/LinkPicker.app"
unregister_bundle "/Applications/LinkPicker.app"
if [[ -d "$ROOT/dist.noindex/LinkPicker.app" ]]; then
  "$LSREGISTER" -u "$ROOT/dist.noindex/LinkPicker.app" >/dev/null 2>&1 || true
fi

defaults delete app.linkpicker.macos.settings >/dev/null 2>&1 || true
defaults delete app.linkpicker.macos >/dev/null 2>&1 || true
rm -f "${HOME}/Library/Preferences/app.linkpicker.macos.settings.plist"
rm -f "${HOME}/Library/Preferences/app.linkpicker.macos.plist"

cat <<EOF
LinkPicker was removed.

No launch agent, helper, or background service was installed.
Your system default browser was not changed. If LinkPicker is still selected,
pick another browser in System Settings → Desktop & Dock → Default web browser.
EOF
