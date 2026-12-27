#!/usr/bin/env bash
# Builds Tinykey for download and attaches Tinykey.zip to a DRAFT GitHub release vX.Y.Z.
# Download and test it, then press "Publish release": update-tap.yml then updates the Homebrew cask.
#
# Signing uses the account's cloud-managed Developer ID certificate through Xcode, so none is
# installed and this runs on a Mac signed in to the team in Xcode, not in CI.
# Notarizes with the "tinyfin" notarytool profile (same Apple account); to make one:
#   xcrun notarytool store-credentials tinyfin --apple-id <Apple ID> --team-id Y9NZ58HM2S
# "release.sh Tinykey3" builds the input method the same way but stops before GitHub: attach it by hand to a
# release marked as a pre-release.
# Before running: bump MARKETING_VERSION and CURRENT_PROJECT_VERSION. Safe to re-run.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
PROJECT="$ROOT/Sources/OpenKey/macOS/OpenKey.xcodeproj"
REPO=frzzyone/tinykey
PROFILE="${NOTARY_PROFILE:-tinyfin}"
SCHEME="${1:-OpenKey}"
NAME=Tinykey; [ "$SCHEME" = Tinykey3 ] && NAME=Tinykey3
WORK="$ROOT/build/release.noindex"   # *.noindex: keeps the app copies out of Spotlight
rm -rf "$WORK" && mkdir -p "$WORK"

xcodebuild archive -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$WORK/Tinykey.xcarchive" \
  -derivedDataPath "$WORK/DerivedData" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  -allowProvisioningUpdates -quiet

cat > "$WORK/export.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>destination</key><string>export</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>Y9NZ58HM2S</string>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath "$WORK/Tinykey.xcarchive" -exportOptionsPlist "$WORK/export.plist" \
  -exportPath "$WORK/export" -allowProvisioningUpdates -quiet
APP="$WORK/export/$NAME.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
TAG="v$VERSION"

ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
xcrun notarytool submit "$WORK/notarize.zip" --keychain-profile "$PROFILE" --wait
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
