#!/bin/bash
# Launch a built Eyeline.app with --tour and save one full-screen PNG and one
# top-center crop for each state the app announces in /tmp/eyeline-tour/ready.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/Eyeline.app/Contents/MacOS/Eyeline"
OUT="$ROOT/dist/tour"
READY="/tmp/eyeline-tour/ready"

if [[ ! -x "$APP" ]]; then
  echo "Missing $APP. Build it with scripts/build-dmg.sh first." >&2
  exit 1
fi

rm -rf "$OUT" /tmp/eyeline-tour
mkdir -p "$OUT/notes"
rm -rf "$HOME/Library/Application Support/Eyeline"
defaults delete com.eyeline.app >/dev/null 2>&1 || true

log="$OUT/app.log"
EYELINE_CAPTURE_VISIBLE=1 "$APP" --tour >"$log" 2>&1 &
pid=$!

capture() {
  local id="$1"
  local full="$OUT/${id}-full.png"
  screencapture -x "$full"
  local width height crop_w crop_h offset_x
  width="$(sips -g pixelWidth "$full" | awk '/pixelWidth/{print $2}')"
  height="$(sips -g pixelHeight "$full" | awk '/pixelHeight/{print $2}')"
  crop_w=$(( width / 2 ))
  crop_h=$(( height * 32 / 100 ))
  if (( crop_w < 1 )); then crop_w=1; fi
  if (( crop_h < 1 )); then crop_h=1; fi
  offset_x=$(( (width - crop_w) / 2 ))
  cp "$full" "$OUT/${id}-top.png"
  sips --cropOffset 0 "$offset_x" --cropToHeightWidth "$crop_h" "$crop_w" "$OUT/${id}-top.png" >/dev/null
  echo "captured $id (${width}x${height})"
}

last=""
deadline=$((SECONDS + 150))
while kill -0 "$pid" 2>/dev/null || [[ -f "$READY" ]]; do
  if [[ -f "$READY" ]]; then
    state="$(tr -d '\n' < "$READY")"
    if [[ -n "$state" && "$state" != "$last" ]]; then
      sleep 0.3
      if [[ "$state" == "done" ]]; then
        last="$state"
        break
      fi
      if [[ "$state" == "notch-scrolling" ]]; then
        capture "notch-scrolling-1"
        sleep 1
        capture "notch-scrolling-2"
      elif [[ "$state" == "menu-bar" ]]; then
        capture "menu-bar"
        osascript <<'APPLESCRIPT' || true
tell application "System Events"
  if exists process "Eyeline" then
    tell process "Eyeline"
      set frontmost to true
      if (count of menu bars) > 1 then
        click menu bar item 1 of menu bar 2
      end if
    end tell
  end if
end tell
APPLESCRIPT
        sleep 0.5
        capture "menu-open"
      else
        capture "$state"
      fi
      if [[ -f "/tmp/eyeline-tour/${state}.txt" ]]; then
        cp "/tmp/eyeline-tour/${state}.txt" "$OUT/notes/${state}.txt"
      fi
      last="$state"
    fi
  fi
  if (( SECONDS > deadline )); then
    echo "Tour timed out. Last state: ${last:-none}" >&2
    cat "$log" >&2 || true
    exit 1
  fi
  sleep 0.15
done

wait "$pid" || true

required=(
  editor-first-launch
  countdown
  notch-idle
  notch-scrolling-1
  notch-scrolling-2
  voice-beam
  hover-controls
  floating
  editor-cues
  settings-prompter
  settings-voice
  settings-shortcuts
  settings-privacy
  menu-bar
)
missing=0
for id in "${required[@]}"; do
  for kind in full top; do
    if [[ ! -s "$OUT/${id}-${kind}.png" ]]; then
      echo "Missing $OUT/${id}-${kind}.png" >&2
      missing=1
    fi
  done
done
if (( missing != 0 )); then
  echo "Tour log:" >&2
  cat "$log" >&2 || true
  exit 1
fi

echo "Tour screenshots are in $OUT"
