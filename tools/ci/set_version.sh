#!/usr/bin/env bash
# One version everywhere: works out the version of this CI run and writes it into the
# project (the game shows it in its settings), the Android and iOS export presets,
# and $GITHUB_ENV as VERSION and BUILD for the release and TestFlight steps.
#
#   a manual run with "release" 1.2.3, or a pushed tag v1.2.3  ->  1.2.3
#   anything else                                              ->  <series>.<run number>
#
# The series (major.minor) is application/config/version in project.godot. BUILD is the
# run number: it only grows, as Android's version code and TestFlight's build need.
set -euo pipefail
cd "$(dirname "$0")/../.."

SERIES=$(sed -n 's/^config\/version="\([0-9]*\.[0-9]*\)".*/\1/p' project.godot)
[ -n "$SERIES" ] || { echo "::error::no config/version=\"X.Y\" in project.godot"; exit 1; }
BUILD=${GITHUB_RUN_NUMBER:-0}

VERSION=""
if [ -n "${REL:-}" ]; then
  VERSION=$REL
elif [[ "${GITHUB_REF:-}" == refs/tags/v* ]]; then
  VERSION=${GITHUB_REF_NAME#v}
else
  VERSION="$SERIES.$BUILD"
fi
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "::error::version must look like 1.2.3, got '$VERSION'"; exit 1; }

# portable in-place sed (GNU on Linux, BSD on the Mac runner)
edit() { sed -i.bak "$1" "$2" && rm -f "$2.bak"; }
edit "s/^config\/version=.*/config\/version=\"$VERSION\"/" project.godot
edit "s/^version\/name=.*/version\/name=\"$VERSION\"/" export_presets.cfg
edit "s/^version\/code=.*/version\/code=$BUILD/" export_presets.cfg
edit "s/^application\/short_version=.*/application\/short_version=\"$VERSION\"/" export_presets.cfg
edit "s/^application\/version=.*/application\/version=\"$BUILD\"/" export_presets.cfg

echo "version $VERSION, build $BUILD"
if [ -n "${GITHUB_ENV:-}" ]; then
  echo "VERSION=$VERSION" >> "$GITHUB_ENV"
  echo "BUILD=$BUILD" >> "$GITHUB_ENV"
fi
