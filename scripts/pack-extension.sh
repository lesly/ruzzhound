#!/bin/zsh
# Tests the Chrome extension and packs it for the Chrome Web Store, without its tests and notes.
set -euo pipefail
cd "$(dirname "$0")/.."

node --test chrome/tests/*.mjs >/dev/null || { echo "The tests fail: node --test chrome/tests/*.mjs"; exit 1; }
version=$(python3 -c 'import json; print(json.load(open("chrome/manifest.json"))["version"])')
mkdir -p .build
out="$PWD/.build/ruzzhound-chrome-$version.zip"
[[ ! -e $out ]] || mv "$out" "$out.old"
(cd chrome && zip -qr -X "$out" . -x 'tests/*' '*.md' '.*' '*/.*')
echo "$out"
