#!/usr/bin/env bash
# Builds the phase 0 input method; "install" also copies it to ~/Library/Input Methods and registers it.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd ../../../.. && pwd)"
APP="$ROOT/build/spike.noindex/TinykeySpike.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj"
clang++ -std=c++17 -fobjc-arc -O1 -g -Wno-deprecated-declarations -mmacosx-version-min=13.0 -I../../engine \
  ../../engine/*.cpp main.mm -framework Cocoa -framework Carbon -framework InputMethodKit -o "$APP/Contents/MacOS/TinykeySpike"
cp Info.plist "$APP/Contents/"
cp ../ModernKey/Resources/{Icon.icns,Status.png,Status@2x.png} "$APP/Contents/Resources/"
echo '"io.github.frzzyone.inputmethod.tinykeyspike.vi" = "Tinykey 3 Spike";' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
codesign --force --sign "${SIGN_ID:--}" "$APP"
"$APP/Contents/MacOS/TinykeySpike" --check
if [ "${1:-}" = install ]; then
  DEST="$HOME/Library/Input Methods/TinykeySpike.app"
  pkill -x TinykeySpike || true
  rm -rf "$DEST" && ditto "$APP" "$DEST"
  "$DEST/Contents/MacOS/TinykeySpike" --register
fi
