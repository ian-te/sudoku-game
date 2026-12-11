#!/usr/bin/env bash
# Compile the game's own iOS plugins (ios/plugins/*/*.mm) into the static libraries their
# .gdip files name, for arm64 iPhones. Run on a Mac before exporting the iOS preset:
# Godot's export links a plugin only when its library is there. tools/ios/build.sh and
# CI do it themselves.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MIN_IOS=$(sed -n 's/^application\/min_ios_version="\(.*\)"/\1/p' "$ROOT/export_presets.cfg" | head -1)
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
for dir in "$ROOT"/ios/plugins/*/; do
  name=$(basename "$dir")
  # Objective-C++: Godot's generated dummy.cpp declares the plugin's init and deinit as
  # C++ functions, so they must carry C++ names to link
  src="$dir$name.mm"
  [ -f "$src" ] || continue
  obj=$(mktemp -d)/"$name.o"
  xcrun --sdk iphoneos clang -arch arm64 -isysroot "$SDK" -miphoneos-version-min="${MIN_IOS:-15.0}" \
    -std=c++17 -fobjc-arc -O2 -Wall -Werror -Wno-deprecated-declarations -c "$src" -o "$obj"
  rm -f "$dir$name.a"
  xcrun libtool -static -o "$dir$name.a" "$obj"
  echo "built ios/plugins/$name/$name.a"
done
