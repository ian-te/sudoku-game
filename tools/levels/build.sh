#!/usr/bin/env bash
# Regenerates the level packs in assets/levels/ (one puzzle per line, easiest first).
# Needs Godot 4.5 as $GODOT (default: godot). The seeds are fixed, so a rerun gives
# the same levels unless scripts/sudoku.gd changed.
#   tools/levels/build.sh [levels per difficulty, default 300]
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
N=${1:-300}
NAMES=(easy medium hard expert)
for d in 0 1 2 3; do
  "$GODOT" --headless --path . -s tools/levels/generate.gd -- "$d" "$N" "$((1000 + d))" 2>/dev/null \
    | grep -E '^[0-9]+ [0-9]+ [0-9]{81}$' | sort -n -k1,1 -s | awk '!seen[$3]++ {print $3}' \
    > "assets/levels/${NAMES[$d]}.txt" &
done
wait
wc -l assets/levels/*.txt
