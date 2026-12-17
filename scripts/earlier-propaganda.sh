#!/bin/bash
# Fetches the propaganda list that is online now, because it remembers which sites were taken off.
#     scripts/earlier-propaganda.sh <output file>
# Only when the website has none yet, the one in the extension is used. Without an answer it fails: an older list would
# bring sites back that the weekly check took off.
set -euo pipefail
cd "$(dirname "$0")/.."
status=$(curl -sS --retry 5 --max-time 60 -o "$1" -w '%{http_code}' https://ruzzhound.com/lists/propaganda.json) || status=none
case $status in
  200) ;;
  404) cp chrome/lists/propaganda.json "$1" ;;
  *) echo "The propaganda list on ruzzhound.com did not answer ($status). Try again later." >&2; exit 1 ;;
esac
