#!/bin/zsh
# Downloads fresh country lists into the app, so a new install starts with recent data. Run before a release.
set -euo pipefail
cd "$(dirname "$0")/.."

lists=Core/Sources/RuzzhoundCore/Resources/Lists
fresh="$(mktemp -d)"
for code in ru by ir kp; do
  curl -fsS -o "$fresh/$code-4.zone" "https://www.ipdeny.com/ipblocks/data/aggregated/$code-aggregated.zone"
  sleep 1
  # North Korea has no IPv6 list.
  [[ $code == kp ]] || curl -fsS -o "$fresh/$code-6.zone" "https://www.ipdeny.com/ipv6/ipaddresses/aggregated/$code-aggregated.zone"
  sleep 1
done
curl -fsS -o "$fresh/Copyrights.txt" https://www.ipdeny.com/ipblocks/data/aggregated/Copyrights.txt
scripts/make-extra-lists.py "$fresh/db-ip.txt"
scripts/make-sites.py "$fresh/sites.txt" $lists/sites.txt
# The app needs one of the propaganda files, the extension another.
scripts/earlier-propaganda.sh "$fresh/earlier.json"
scripts/make-propaganda.py "$fresh/propaganda" "$fresh/earlier.json"
rm "$fresh/earlier.json"
mv "$fresh/propaganda/propaganda.txt" "$fresh/"
cp "$fresh/propaganda/propaganda.json" data/publishers.json chrome/lists/
rm -r "$fresh/propaganda"
cp "$fresh"/* $lists/
sed -i '' -E "s|timeIntervalSince1970: [0-9_]+\).*|timeIntervalSince1970: $(date +%s))  // $(date +%F)|" \
  Core/Sources/RuzzhoundCore/BuiltInLists.swift
# The tests refuse a malformed or dangerous list.
cd Core && swift test --scratch-path ../.build/core -j 2
