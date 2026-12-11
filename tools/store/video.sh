#!/usr/bin/env bash
# Record the App Store app preview (tools/store/video.gd) and convert it to what Apple
# takes for iPhone previews: 886x1920, 30 fps, H.264 High, stereo AAC, 15-30 seconds.
# Writes docs/store/previews/<locale>/preview.mp4 for every store language whose game
# language is <lang> (en: en-US, en-GB, es-MX; ru: ru).
#
#   tools/store/video.sh en      needs Godot 4.5.1 (GODOT=...), xvfb-run and ffmpeg
set -euo pipefail
lang=${1:-en}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT=${GODOT:-godot}
tmp=$(mktemp -d)
xvfb-run -a -s "-screen 0 1000x2000x24" "$GODOT" --rendering-driver opengl3 --path "$ROOT" \
  --resolution 886x1920 --fixed-fps 30 --write-movie "$tmp/raw.avi" -s tools/store/video.gd -- "$lang"
case $lang in
  en) locales="en-US en-GB es-MX" ;;
  *) locales=$lang ;;
esac
first=""
for loc in $locales; do
  out="$ROOT/docs/store/previews/$loc/preview.mp4"
  mkdir -p "$(dirname "$out")"
  if [ -n "$first" ]; then cp "$first" "$out"; continue; fi
  ffmpeg -y -loglevel error -i "$tmp/raw.avi" -t 29.5 \
    -vf "scale=886:1920:flags=lanczos,fps=30,format=yuv420p" \
    -c:v libx264 -profile:v high -level 4.0 -preset slow -crf 18 -r 30 \
    -c:a aac -b:a 256k -ac 2 -ar 44100 -movflags +faststart "$out"
  first=$out
  echo "preview: $out ($(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out") s)"
done
rm -rf "$tmp"
