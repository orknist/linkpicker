#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist.noindex/LinkPicker.app"
TRACE="$(mktemp)"
OUT="$(mktemp)"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

cleanup() {
  osascript -e 'tell application "LinkPicker" to quit' >/dev/null 2>&1 || true
  "$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
  rm -f "$TRACE" "$OUT"
}
trap cleanup EXIT

if [[ ! -d "$APP" ]]; then
  "$ROOT/scripts/build.sh" --skip-tests
fi

"$LSREGISTER" -f "$APP"
osascript -e 'tell application "LinkPicker" to quit' >/dev/null 2>&1 || true
sleep 0.4

BEFORE="$(swift "$ROOT/scripts/handlers.swift")"
LINKPICKER_TRACE_PATH="$TRACE" LINKPICKER_TIMEOUT_SECONDS=8 \
  "$APP/Contents/MacOS/LinkPicker" --preview >"$OUT" 2>&1 &
APP_PID=$!

for _ in {1..40}; do
  if [[ -f "$TRACE" ]] && grep -q "received https://example.com" "$TRACE"; then
    break
  fi
  if ! kill -0 "$APP_PID" 2>/dev/null; then
    echo "LinkPicker exited during preview" >&2
    cat "$OUT" >&2 || true
    exit 1
  fi
  sleep 0.25
done

PREVIEW_COUNT="$(grep -c "received https://example.com" "$TRACE" || true)"
if [[ "$PREVIEW_COUNT" -lt 1 ]]; then
  echo "Preview link was not delivered" >&2
  cat "$TRACE" >&2 || true
  exit 1
fi

open -a "$APP" "https://example.com/from-launch-services?q=1#section"
for _ in {1..20}; do
  NOW="$(grep -c "received https://example.com" "$TRACE" || true)"
  if [[ "$NOW" -gt "$PREVIEW_COUNT" ]]; then
    break
  fi
  sleep 0.25
done
AFTER_COUNT="$(grep -c "received https://example.com" "$TRACE" || true)"
if [[ "$AFTER_COUNT" -le "$PREVIEW_COUNT" ]]; then
  echo "Launch Services link was not delivered" >&2
  cat "$TRACE" >&2
  exit 1
fi

AFTER="$(swift "$ROOT/scripts/handlers.swift")"
if [[ "$BEFORE" != "$AFTER" ]]; then
  echo "Default browser registration changed during the test" >&2
  echo "Before:" >&2
  echo "$BEFORE" >&2
  echo "After:" >&2
  echo "$AFTER" >&2
  exit 1
fi

if ! printf '%s\n' "$AFTER" | grep -q $'app.linkpicker.macos\t'; then
  echo "LinkPicker is not an HTTPS handler" >&2
  echo "$AFTER" >&2
  exit 1
fi

echo "Integration checks passed"
