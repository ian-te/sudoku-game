#!/usr/bin/env bash
# Makes the App Store screenshots from the game itself: renders the screens at the
# iPhone and iPad sizes in both languages (scripts/shots.gd), then frames them
# (tools/store/frame.py). Needs Godot 4.5 as $GODOT, a display (on Linux without one:
# xvfb-run -a -s "-screen 0 2200x2900x24" tools/store/shots.sh) and Python with Pillow.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
RAW=${RAW:-build/store-raw}
mkdir -p "$RAW"
shot() {  # size, screen, file, language, extra flags
  "$GODOT" --path . --rendering-driver opengl3 --resolution "$1" -- --shot="$2" --out="$RAW/$3.png" --lang="$4" ${5:-} >/dev/null 2>&1
}
for dev in "1206x2622 p" "2048x2732 t"; do
  set -- $dev
  for l in en ru; do
    shot "$1" game       "$2_${l}_1_game"   "$l"
    shot "$1" game_hint  "$2_${l}_2_hint"   "$l"
    shot "$1" levels     "$2_${l}_3_levels" "$l"
    shot "$1" lesson     "$2_${l}_4_lesson" "$l"
    shot "$1" game_notes "$2_${l}_5_dark"   "$l" --dark
    shot "$1" game       "$2_${l}_6_plain"  "$l" --mono
  done
done
python3 tools/store/frame.py "$RAW"
