#!/usr/bin/env bash
# Builds Tinykey for download and attaches Tinykey.zip to a DRAFT GitHub release vX.Y.Z.
# Download and test it, then press "Publish release": update-tap.yml then updates the Homebrew cask.
#
# Works on a locked Mac and without an Apple login in Xcode. Needs a Developer ID Application certificate
# and an App Store Connect API key for the notarization:
#   API_KEY=<AuthKey_….p8> API_KEY_ID=… API_ISSUER=… scripts/release.sh
# If the certificate is in a keychain of its own, unlock that first and name it with KEYCHAIN=…
# "release.sh Tinykey3" builds the input method the same way but stops before GitHub: attach it by hand to a
# release tagged v3.… and never marked "Latest": Tinykey 2 offers its users whatever is latest.
# Before running: bump MARKETING_VERSION and CURRENT_PROJECT_VERSION. Safe to re-run.
set -euo pipefail
: "${API_KEY:?}" "${API_KEY_ID:?}" "${API_ISSUER:?}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
PROJECT="$ROOT/Sources/OpenKey/macOS/OpenKey.xcodeproj"
REPO=frzzyone/tinykey
SCHEME="${1:-OpenKey}"
NAME=Tinykey; [ "$SCHEME" = Tinykey3 ] && NAME=Tinykey3
WORK="$ROOT/build/release.noindex"   # *.noindex: keeps the app copies out of Spotlight
rm -rf "$WORK" && mkdir -p "$WORK"

# Xcode's own settings stay out of reach: on a locked Mac xcodebuild can't read the Apple login in them and drops it.
CFFIXED_USER_HOME="$WORK/home" xcodebuild archive -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$WORK/Tinykey.xcarchive" \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGNING_ALLOWED=NO HOME="$HOME" -quiet

APP="$WORK/$NAME.app"
ditto "$WORK/Tinykey.xcarchive/Products/Applications/$NAME.app" "$APP"
codesign --force --options runtime --timestamp ${KEYCHAIN:+--keychain "$KEYCHAIN"} --sign "Developer ID Application" "$APP"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
TAG="v$VERSION"

ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
xcrun notarytool submit "$WORK/notarize.zip" --key "$API_KEY" --key-id "$API_KEY_ID" --issuer "$API_ISSUER" --wait
xcrun stapler staple "$APP"
spctl -a -vv "$APP"
ZIP="$WORK/$NAME.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

if [ "$NAME" = Tinykey3 ]; then echo "Built $ZIP (nothing uploaded to GitHub)."; exit 0; fi

cd "$ROOT"
if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  gh release upload -R "$REPO" "$TAG" "$ZIP" --clobber
else
  gh release create -R "$REPO" "$TAG" "$ZIP" --draft --target "$(git rev-parse HEAD)" --title "Tinykey $VERSION" --generate-notes
fi
echo "Draft $TAG ready: test $ZIP, then publish it on GitHub."
