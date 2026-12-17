#!/bin/zsh
# Builds and publishes Ruzzhound for everyone: universal, Developer ID, hardened runtime, notarized, stapled.
#
#   scripts/build-release.sh <x.y.z>            Build into .build/release/<x.y.z>/. Only Apple's notary gets a copy.
#   scripts/build-release.sh <x.y.z> --publish  Check that build again, scan it on VirusTotal and put it on GitHub
#                                               Releases. Installed copies see the update within a day.
#
# Needs a clean commit, release-notes/<x.y.z>.md with a title, an intro and "- " lines, and on this Mac:
#   - a keychain with the Developer ID identity and the notary login (RUZZHOUND_KEYCHAIN, RUZZHOUND_NOTARY)
#   - the update key in ~/Library/Keychains/.ruzzhound-sparkle-key
#   - signing/app.provisionprofile and signing/filter.provisionprofile (Developer ID, Network Extensions)
#   - a free VirusTotal key, see scripts/virus-scan.sh
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "release: $*" >&2; exit 1; }

version="${1:-}"
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || fail "usage: scripts/build-release.sh <x.y.z> [--publish]"

repo=lesly/ruzzhound
team=8YHJ6KMT8P
identity=3C0307D9CFE03FA57020E0F44308E9C48636E42B
keychain="${RUZZHOUND_KEYCHAIN:-$HOME/Library/Keychains/ruzzhound-signing.keychain-db}"
password_file="${RUZZHOUND_KEYCHAIN_PASSWORD_FILE:-$HOME/Library/Keychains/.ruzzhound-signing-pass}"
notary="${RUZZHOUND_NOTARY:-ruzzhound-notary}"
update_key="$HOME/Library/Keychains/.ruzzhound-sparkle-key"
notes="release-notes/$version.md"
out=".build/release/$version"
app="$out/Ruzzhound.app"
dmg="$out/Ruzzhound.dmg"
sparkle_version=2.10.0
sparkle_sha256=c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c
tools=".build/sparkle-tools/$sparkle_version"

[[ -f "$update_key" ]] || fail "the update key is missing: $update_key"
if [[ ! -x $tools/bin/sign_update ]]; then
  mkdir -p $tools
  curl -fsSL -o $tools/Sparkle.tar.xz "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz"
  echo "$sparkle_sha256  $tools/Sparkle.tar.xz" | shasum -a 256 -c --quiet || fail "the Sparkle download does not match its checksum"
  tar -xJf $tools/Sparkle.tar.xz -C $tools bin
fi

check_build() {
  xcrun stapler validate -q "$app" && xcrun stapler validate -q "$dmg" || fail "notarization is not stapled"
  spctl --assess --type execute "$app" || fail "Gatekeeper refuses the app"
  spctl --assess --type open --context context:primary-signature "$dmg" || fail "Gatekeeper refuses the DMG"
  $tools/bin/sign_update --verify --ed-key-file "$update_key" "$out/appcast.xml" || fail "the update feed signature is wrong"
}

if [[ "${2:-}" == --publish ]]; then
  [[ -f "$out/commit" ]] || fail "build it first: scripts/build-release.sh $version"
  check_build
  commit="$(cat "$out/commit")"
  gh api "repos/$repo/commits/$commit" --silent || fail "push commit $commit first"
  gh release view "v$version" --repo $repo >/dev/null 2>&1 && fail "v$version is already published"
  # Before publishing, because GitHub locks a published release: its files cannot be changed or deleted any more.
  if [[ "${RUZZHOUND_ALERTS_OK:-}" == "$version" ]]; then
    scripts/virus-scan.sh "$dmg" || echo "release: publishing anyway, RUZZHOUND_ALERTS_OK is set" >&2
  else
    scripts/virus-scan.sh "$dmg" || fail "not published. Only if it is a false alarm: RUZZHOUND_ALERTS_OK=$version"
  fi
  gh release create "v$version" "$dmg" "$out/Ruzzhound.dmg.sha256" "$out/appcast.xml" --repo $repo --target "$commit" \
    --title "Ruzzhound $version" --notes-file "$notes"
  gh workflow run pages.yml --repo $repo || echo "release: start the Website workflow by hand, or the changelog misses $version" >&2
  exit 0
fi

[[ -z "$(git status --porcelain)" ]] || fail "commit your changes first: a release is built from a commit"
grep -q '^- ' "$notes" 2>/dev/null || fail "write $notes first"
for name in title intro; do grep -q "^<!-- $name: ..* -->" "$notes" || fail "$notes needs <!-- $name: ... -->, for the changelog"; done
for name in app filter; do [[ -f signing/$name.provisionprofile ]] || fail "signing/$name.provisionprofile is missing"; done
[[ ! -e "$out" ]] || fail "$out already exists: move it away first"
security unlock-keychain -p "$(cat "$password_file")" "$keychain"
security find-identity -v -p codesigning "$keychain" | grep -q $identity || fail "the Developer ID identity is not in $keychain"
mkdir -p "$out"

(cd Core && swift test --scratch-path ../.build/core -j 2) > "$out/tests.log" 2>&1 || fail "tests failed, see $out/tests.log"

# 1. Built unsigned, then signed by hand: Xcode cannot swap the development entitlement for the Developer ID one.
build=$((100 + $(git rev-list --count HEAD)))
echo "Ruzzhound $version (build $build)"
xcodegen generate --quiet
xcodebuild -project Ruzzhound.xcodeproj -scheme Ruzzhound -configuration Release -derivedDataPath .build/dd-release -jobs 2 \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build \
  > "$out/build.log" 2>&1 || fail "the build failed, see $out/build.log"
ditto .build/dd-release/Build/Products/Release/Ruzzhound.app "$app"
# The app has no text notes of its own. Any that lie in a source folder on the build Mac stay out.
find "$app" -name '*.md' -delete
filter="$app/Contents/Library/SystemExtensions/com.leslygarreau.ruzzhound.filter.systemextension"
# An unsigned build leaves the team out of the service name that the app uses to reach the filter.
/usr/libexec/PlistBuddy -c "Set :NetworkExtension:NEMachServiceName $team.com.leslygarreau.ruzzhound.filter" "$filter/Contents/Info.plist"
# Names of functions that only a debugger uses. They are more than half of the program.
strip -x "$app/Contents/MacOS/Ruzzhound" "$filter/Contents/MacOS/com.leslygarreau.ruzzhound.filter"

# 2. Sign from the inside out.
sign() { codesign --force --sign $identity --keychain "$keychain" --options runtime --timestamp "$@" 2>> "$out/sign.log"; }
sparkle="$app/Contents/Frameworks/Sparkle.framework"
sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
sign_with_profile() {  # bundle, profile name, development entitlements
  local entitlements="$out/$2.entitlements" id
  id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$1/Contents/Info.plist")"
  sed "s/\$(TeamIdentifierPrefix)/$team./" "$3" > "$entitlements"
  /usr/libexec/PlistBuddy \
    -c "Set :com.apple.developer.networking.networkextension:0 content-filter-provider-systemextension" \
    -c "Add :com.apple.application-identifier string $team.$id" \
    -c "Add :com.apple.developer.team-identifier string $team" "$entitlements"
  cp "signing/$2.provisionprofile" "$1/Contents/embedded.provisionprofile"
  sign --entitlements "$entitlements" "$1"
}
sign_with_profile "$filter" filter Config/Extension.entitlements
sign_with_profile "$app" app Config/App.entitlements
codesign --verify --deep --strict "$app" || fail "the signature does not verify"
[[ "$(lipo -archs "$app/Contents/MacOS/Ruzzhound")" == *x86_64*arm64* || "$(lipo -archs "$app/Contents/MacOS/Ruzzhound")" == *arm64*x86_64* ]] || fail "not universal"
codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q get-task-allow && fail "the app allows debugging"

# 3. Notarize and staple the app, then the DMG.
notarize() {
  local result="$out/notary-$(basename "$1").json"
  xcrun notarytool submit "$1" --keychain-profile "$notary" --keychain "$keychain" --wait --output-format json > "$result"
  [[ "$(plutil -extract status raw -o - "$result")" == Accepted ]] && return
  xcrun notarytool log "$(plutil -extract id raw -o - "$result")" --keychain-profile "$notary" --keychain "$keychain" "$out/notary-log.json" || true
  fail "Apple did not accept $(basename "$1"), see $out/notary-log.json"
}
echo "Notarizing the app..."
ditto -c -k --keepParent "$app" "$out/app.zip"
notarize "$out/app.zip"
xcrun stapler staple -q "$app"

if [[ ! -x .build/dmgbuild/bin/dmgbuild ]]; then
  python3 -m venv .build/dmgbuild
  .build/dmgbuild/bin/pip install -q --disable-pip-version-check --only-binary=:all: --require-hashes -r scripts/dmg/requirements.txt
fi
.build/dmgbuild/bin/dmgbuild -s scripts/dmg/settings.py -D app="$app" -D background=scripts/dmg/background.tiff Ruzzhound "$dmg" \
  > "$out/dmgbuild.log" 2>&1 || fail "the DMG was not made, see $out/dmgbuild.log"
codesign --sign $identity --keychain "$keychain" --timestamp "$dmg"
echo "Notarizing the DMG..."
notarize "$dmg"
xcrun stapler staple -q "$dmg"
(cd "$out" && shasum -a 256 Ruzzhound.dmg > Ruzzhound.dmg.sha256)

# 4. The update feed: one item, with a signed download, in a signed file. The app refuses anything else.
python3 -I - "$out/appcast.xml" "$version" "$build" "https://github.com/$repo/releases/download/v$version/Ruzzhound.dmg" \
  "$($tools/bin/sign_update --ed-key-file "$update_key" "$dmg")" "$notes" <<'PY'
import email.utils, html, re, sys
path, version, build, url, enclosure, notes = sys.argv[1:]
items = [html.escape(line[2:].strip()) for line in open(notes, encoding="utf-8") if line.startswith("- ")]
signature = re.fullmatch(r'sparkle:edSignature="([^"]+)" length="(\d+)"', enclosure.strip())
assert items and signature, "release notes or signature missing"
open(path, "w", encoding="utf-8").write(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Ruzzhound</title>
    <item>
      <title>Ruzzhound {version}</title>
      <pubDate>{email.utils.formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <description><![CDATA[<ul>{"".join(f"<li>{item}</li>" for item in items)}</ul>]]></description>
      <enclosure url="{url}" type="application/octet-stream" sparkle:edSignature="{signature[1]}" length="{signature[2]}"/>
    </item>
  </channel>
</rss>
''')
PY
$tools/bin/sign_update --ed-key-file "$update_key" "$out/appcast.xml"
check_build
git rev-parse HEAD > "$out/commit"
echo "Ready: $dmg. To publish: scripts/build-release.sh $version --publish"
