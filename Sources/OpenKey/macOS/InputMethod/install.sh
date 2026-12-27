#!/usr/bin/env bash
# Builds Tinykey 3 and checks its typing; "install" also puts it in ~/Library/Input Methods and registers it.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd ../../.. && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
BUILD="$ROOT/build/ime.noindex"
mkdir -p "$BUILD"
clang++ -std=c++17 -fobjc-arc -fsanitize=address -Wno-deprecated-declarations -I../engine -IInputMethod ../engine/*.cpp \
  InputMethod/Typing.mm InputMethodCheck/main.mm -framework Cocoa -framework Carbon -o "$BUILD/check" && "$BUILD/check"
# On a locked Mac xcodebuild can't read Xcode's Apple login, and Xcode then forgets the account.
if ioreg -n Root -d1 | grep -q '"CGSSessionScreenIsLocked"=Yes'; then echo "Unlock the Mac first."; exit 1; fi
rm -rf "$BUILD/DerivedData/Build/Products"   # leftovers of an earlier build break the signature
xcodebuild -project OpenKey.xcodeproj -scheme Tinykey3 -configuration Release -derivedDataPath "$BUILD/DerivedData" -quiet build
APP="$BUILD/DerivedData/Build/Products/Release/Tinykey3.app"
codesign --verify --strict "$APP"
echo "Built $APP"
if [ "${1:-}" = install ]; then
  DEST="$HOME/Library/Input Methods/Tinykey3.app"
  pkill -x Tinykey3 || true
  rm -rf "$DEST" && ditto "$APP" "$DEST"
  "$DEST/Contents/MacOS/Tinykey3" --register
fi
