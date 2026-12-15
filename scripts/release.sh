#!/bin/zsh
# Builds Ruzzhound.app and Ruzzhound.dmg for distribution: universal, Developer ID, hardened runtime, notarized, stapled.
# Usage: scripts/release.sh <x.y.z>. Nothing is published. Only the notarization upload to Apple leaves this Mac.
#
# Needs scripts/release-setup.sh once, a clean commit, and two Developer ID provisioning profiles from
# developer.apple.com (Profiles > Developer ID), saved as:
#   signing/app.provisionprofile     for com.leslygarreau.ruzzhound
#   signing/filter.provisionprofile  for com.leslygarreau.ruzzhound.filter
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "release: $*" >&2; exit 1; }

version="${1:-}"
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || fail "usage: scripts/release.sh <x.y.z>"
[[ -z "$(git status --porcelain)" ]] || fail "commit your changes first: a release is built from a commit"

keychain="$HOME/Library/Keychains/ruzzhound-signing.keychain-db"
identity=3C0307D9CFE03FA57020E0F44308E9C48636E42B
[[ -f "$keychain" ]] || fail "run scripts/release-setup.sh first"
for name in app filter; do [[ -f signing/$name.provisionprofile ]] || fail "signing/$name.provisionprofile is missing"; done
security unlock-keychain -p "$(cat "$HOME/Library/Keychains/.ruzzhound-signing-pass")" "$keychain"

(cd Core && swift test --scratch-path ../.build/core -j 2)

out=".build/release/$version"
[[ -e "$out" ]] && fail "$out already exists: move it away first"
mkdir -p "$out/dmg"
xcodegen generate --quiet
# Built unsigned, then signed by hand: Xcode cannot swap the development entitlement for the Developer ID one.
xcodebuild -project Ruzzhound.xcodeproj -scheme Ruzzhound -configuration Release -derivedDataPath .build/dd-release -jobs 2 \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO build > "$out/build.log" || fail "the build failed, see $out/build.log"
app="$out/dmg/Ruzzhound.app"
ditto .build/dd-release/Build/Products/Release/Ruzzhound.app "$app"

filter="$app/Contents/Library/SystemExtensions/com.leslygarreau.ruzzhound.filter.systemextension"
# An unsigned build leaves the team prefix out of the mach service name.
/usr/libexec/PlistBuddy -c "Set :NetworkExtension:NEMachServiceName 8YHJ6KMT8P.com.leslygarreau.ruzzhound.filter" "$filter/Contents/Info.plist"

sign() {  # bundle, profile, development entitlements
  local entitlements="$out/$2.entitlements" id
  id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$1/Contents/Info.plist")"
  sed 's/\$(TeamIdentifierPrefix)/8YHJ6KMT8P./' "$3" > "$entitlements"
  /usr/libexec/PlistBuddy \
    -c "Set :com.apple.developer.networking.networkextension:0 content-filter-provider-systemextension" \
    -c "Add :com.apple.application-identifier string 8YHJ6KMT8P.$id" \
    -c "Add :com.apple.developer.team-identifier string 8YHJ6KMT8P" "$entitlements"
  cp "signing/$2.provisionprofile" "$1/Contents/embedded.provisionprofile"
  codesign --force --timestamp --options runtime --keychain "$keychain" --sign $identity --entitlements "$entitlements" "$1"
}
sign "$filter" filter Config/Extension.entitlements
sign "$app" app Config/App.entitlements
codesign --verify --deep --strict "$app"

notarize() {
  xcrun notarytool submit "$1" --keychain-profile ruzzhound-notary --keychain "$keychain" --wait | tee "$out/notary.log"
  grep -q "status: Accepted" "$out/notary.log" || fail "Apple refused $1, see $out/notary.log"
}
ditto -c -k --keepParent "$app" "$out/Ruzzhound.zip"
notarize "$out/Ruzzhound.zip"
xcrun stapler staple "$app"
spctl --assess --type execute "$app" || fail "Gatekeeper refuses the app"

ln -s /Applications "$out/dmg/Applications"
hdiutil create -quiet -volname Ruzzhound -srcfolder "$out/dmg" -format UDZO "$out/Ruzzhound.dmg"
codesign --timestamp --keychain "$keychain" --sign $identity "$out/Ruzzhound.dmg"
notarize "$out/Ruzzhound.dmg"
xcrun stapler staple "$out/Ruzzhound.dmg"

(cd "$out" && shasum -a 256 Ruzzhound.dmg | tee Ruzzhound.dmg.sha256)
echo "Ready: $out/Ruzzhound.dmg"
