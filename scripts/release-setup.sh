#!/bin/zsh
# One-time setup for releases. Run it yourself in Terminal: it asks for secrets, and none is printed or saved in this repo.
#   1. Creates Ruzzhound's own signing keychain and copies the team's Developer ID certificate into it.
#   2. Saves the notarization login in that keychain as "ruzzhound-notary".
# Each finished step is skipped, so it is safe to run again.
set -euo pipefail

keychain="$HOME/Library/Keychains/ruzzhound-signing.keychain-db"
password_file="$HOME/Library/Keychains/.ruzzhound-signing-pass"
identity=3C0307D9CFE03FA57020E0F44308E9C48636E42B
team=8YHJ6KMT8P

if [[ ! -f "$keychain" ]]; then
  (umask 077; openssl rand -base64 32 > "$password_file")
  security create-keychain -p "$(cat "$password_file")" "$keychain"
  security set-keychain-settings "$keychain"
fi
security unlock-keychain -p "$(cat "$password_file")" "$keychain"

echo "1. Developer ID certificate"
if security find-identity -v -p codesigning "$keychain" | grep -q $identity; then
  echo "   Already there."
else
  read -r "p12?   Path of the .p12 file with the Developer ID certificate: "
  [[ -f "$p12" ]] || { echo "   Not found: $p12"; exit 1; }
  read -rs "p12_password?   Its password: "; echo
  security import "$p12" -k "$keychain" -P "$p12_password" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
  unset p12_password
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$(cat "$password_file")" "$keychain" >/dev/null
  security find-identity -v -p codesigning "$keychain" | grep -q $identity || { echo "   This file does not hold identity $identity."; exit 1; }
  echo "   Imported."
fi

echo "2. Notarization login"
if xcrun notarytool history --keychain-profile ruzzhound-notary --keychain "$keychain" >/dev/null 2>&1; then
  echo "   Already saved and working."
else
  read -r "apple_id?   Apple ID email: "
  xcrun notarytool store-credentials ruzzhound-notary --apple-id "$apple_id" --team-id $team --keychain "$keychain"
fi
echo "Done. Next: scripts/build-release.sh <version>"
