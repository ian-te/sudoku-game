#!/usr/bin/env bash
# Build Sudoku for iPhone or iPad on a Mac and put it on the phone plugged in by cable.
#
#   tools/ios/build.sh            export, build, install and launch on the iPhone
#   tools/ios/build.sh --xcode    export and open the project in Xcode instead
#
# Once per Mac:
#   1. Install Xcode from the App Store and open it once (it installs its tools).
#   2. Xcode > Settings > Accounts: add your Apple ID (a free one is fine).
#   3. Install Godot 4.5.1 in /Applications (or set GODOT=/path/to/Godot).
# Once per iPhone (iOS 16+): plug it in, trust this Mac, and turn on
#   Settings > Privacy & Security > Developer Mode. After the first install,
#   Settings > General > VPN & Device Management > your Apple ID > Trust.
#
# With a free Apple ID the app stops opening after 7 days: run this again.
set -euo pipefail

GODOT_VERSION=4.5.1
BUNDLE_ID=xyz.iante.sudoku
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/build/ios"

die() { echo "error: $*" >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

[ "$(uname)" = "Darwin" ] || die "this needs a Mac"
xcode-select -p >/dev/null 2>&1 || die "Xcode is not installed (App Store), or run: sudo xcode-select -s /Applications/Xcode.app"
xcodebuild -version >/dev/null 2>&1 || die "Xcode tools are not set up: open Xcode once, or run: sudo xcode-select -s /Applications/Xcode.app"

# --- Godot and its iOS template ---------------------------------------------
GODOT=${GODOT:-}
if [ -z "$GODOT" ]; then
  for c in "/Applications/Godot.app/Contents/MacOS/Godot" "/Applications/Godot_mono.app/Contents/MacOS/Godot" "$(command -v godot || true)"; do
    if [ -n "$c" ] && [ -x "$c" ]; then GODOT=$c; break; fi
  done
fi
[ -n "$GODOT" ] || die "Godot not found: install Godot $GODOT_VERSION in /Applications or set GODOT=/path/to/Godot"
"$GODOT" --version 2>/dev/null | grep -q "^$GODOT_VERSION" || echo "warning: Godot is $("$GODOT" --version 2>/dev/null), the project is built with $GODOT_VERSION" >&2

TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/$GODOT_VERSION.stable"
if [ ! -f "$TEMPLATES/ios.zip" ]; then
  say "Downloading the Godot $GODOT_VERSION export templates (about 1.3 GB, once)"
  tmp=$(mktemp -d)
  curl -fL --progress-bar -o "$tmp/t.tpz" \
    "https://github.com/godotengine/godot/releases/download/$GODOT_VERSION-stable/Godot_v$GODOT_VERSION-stable_export_templates.tpz"
  mkdir -p "$TEMPLATES"
  unzip -q -o "$tmp/t.tpz" 'templates/ios.zip' 'templates/version.txt' -d "$tmp"
  cp "$tmp/templates/"* "$TEMPLATES/"
  rm -rf "$tmp"
fi

# --- team id: from the signing certificate Xcode made for your Apple ID -----
TEAM=${IOS_TEAM_ID:-}
if [ -z "$TEAM" ]; then
  TEAM=$(security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | openssl x509 -noout -subject 2>/dev/null \
    | sed -n 's/.*OU *= *\([A-Z0-9]\{10\}\).*/\1/p' | head -1 || true)
fi
if [ -z "$TEAM" ]; then
  die "no Apple Development certificate yet. In Xcode > Settings > Accounts select your
Apple ID > Manage Certificates > + > Apple Development, then run this again
(or set IOS_TEAM_ID to the Team ID shown there)."
fi
say "Team ID: $TEAM"
# the team id is not a secret (it is inside every app you sign); keep it in the preset
sed -i '' "s/^application\/app_store_team_id=.*/application\/app_store_team_id=\"$TEAM\"/" "$ROOT/export_presets.cfg"

# --- export the Xcode project -------------------------------------------------
say "Building the game's iOS plugins (the rating prompt)"
"$ROOT/tools/ios/build_plugins.sh"

say "Exporting the Xcode project"
rm -rf "$OUT" && mkdir -p "$OUT"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$ROOT" --export-debug "iOS" "$OUT/sudoku.ipa"
[ -d "$OUT/sudoku.xcodeproj" ] || die "Godot did not write $OUT/sudoku.xcodeproj"

if [ "${1:-}" = "--xcode" ]; then
  open "$OUT/sudoku.xcodeproj"
  echo "In Xcode: pick your iPhone at the top, then Product > Run (Cmd+R)."
  exit 0
fi

# --- build, install, launch ---------------------------------------------------
say "Looking for an iPhone"
DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone|iPad/ && /connected|available/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/) {print $i; exit}}')
[ -n "$DEVICE" ] || die "no iPhone found: plug it in, unlock it, tap Trust; then check: xcrun devicectl list devices
(or run with --xcode and use Xcode)"
echo "  device $DEVICE"

say "Building (signing with your Apple ID)"
xcodebuild -project "$OUT/sudoku.xcodeproj" -scheme sudoku -configuration Debug \
  -destination "id=$DEVICE" -derivedDataPath "$OUT/dd" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build | grep -E "error|warning: .*sign|BUILD" || true
APP=$(find "$OUT/dd/Build/Products" -maxdepth 2 -name "*.app" -type d | head -1)
[ -n "$APP" ] || die "the build failed (run with --xcode to see the errors in Xcode)"

say "Installing on the iPhone"
xcrun devicectl device install app --device "$DEVICE" "$APP"
xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE_ID" \
  || echo "Installed. If it does not open: Settings > General > VPN & Device Management > trust your Apple ID."
say "Done"
