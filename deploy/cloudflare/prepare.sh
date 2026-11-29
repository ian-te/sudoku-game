#!/usr/bin/env bash
# Turn a Godot web export into deploy/cloudflare/public/: drop editor .import
# files, gzip every *.wasm (the Worker serves it back as application/wasm), and
# check that no file is over Cloudflare's 25 MiB per-file limit.
#   ./prepare.sh [web-build-dir]      (default: ../../build/web)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$(cd "${1:-$HERE/../../build/web}" && pwd)"
OUT="$HERE/public"
[ -s "$SRC/index.html" ] || { echo "no Godot web build in $SRC (export the \"Web\" preset first)" >&2; exit 1; }
rm -rf "$OUT" && mkdir -p "$OUT"
( cd "$SRC" && tar cf - --exclude='*.import' . ) | ( cd "$OUT" && tar xf - )
for w in "$OUT"/*.wasm; do
  gzip -9 -n -f "$w"       # index.wasm -> index.wasm.gz
done
LIMIT=$((25 * 1024 * 1024))
fail=0
while IFS= read -r -d '' f; do
  size=$(stat -c %s "$f" 2>/dev/null || stat -f %z "$f")
  if [ "$size" -gt "$LIMIT" ]; then
    echo "too big for Cloudflare (25 MiB max): ${f#$OUT/} is $size bytes" >&2
    fail=1
  fi
done < <(find "$OUT" -type f -print0)
[ "$fail" = 0 ] || exit 1
echo "ready in $OUT:"
( cd "$OUT" && ls -la )
