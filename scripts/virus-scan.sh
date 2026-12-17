#!/bin/zsh
# Scans a file with the antivirus engines of VirusTotal. The file and the result become public there.
# Ends with an error if an engine raises an alert, or if too few engines answered.
#
#   scripts/virus-scan.sh <file>
#
# A file that VirusTotal already knows is not sent again. Needs a free API key from virustotal.com in the login keychain:
#   security add-generic-password -a ruzzhound -s ruzzhound-virustotal -w
set -euo pipefail

fail() { echo "virus scan: $*" >&2; exit 1; }

file="${1:-}"
[[ -f "$file" ]] || fail "usage: scripts/virus-scan.sh <file>"
key="$(security find-generic-password -a ruzzhound -s ruzzhound-virustotal -w 2>/dev/null)" ||
  fail "no API key, see the first lines of this script"

hash="$(shasum -a 256 "$file" | cut -d ' ' -f 1)"
answer="$(mktemp)"
trap 'rm -f "$answer"' EXIT

# Writes the answer to $answer and prints the HTTP status. The key goes in through a pipe, so no other program sees it.
ask() { printf 'header = "x-apikey: %s"\n' "$key" | curl -sS -K - -o "$answer" -w '%{http_code}' "$@"; }
refused() { fail "$1 ($2, $(field error.message || echo no reason given)). Used up for today? It starts again at 00:00 UTC."; }
field() { plutil -extract "$1" raw -o - "$answer" 2>/dev/null; }
api=https://www.virustotal.com/api/v3

code="$(ask "$api/files/$hash")"
if [[ "$code" == 404 ]]; then
  echo "Scanning $(basename "$file") on VirusTotal, this takes a few minutes..."
  code="$(ask -F "file=@\"$file\"" "$api/files")"
  [[ "$code" == 200 ]] || refused "the upload failed" "$code"
  id="$(field data.id)"
  # The free key allows four questions a minute.
  for try in {1..45}; do
    sleep 20
    code="$(ask "$api/analyses/$id")"
    [[ "$code" == 200 && "$(field data.attributes.status)" == completed ]] && break
  done
  [[ "$(field data.attributes.status)" == completed ]] || fail "no result after 15 minutes, try again later"
  stats=data.attributes.stats
else
  [[ "$code" == 200 ]] || refused "VirusTotal did not answer the question" "$code"
  stats=data.attributes.last_analysis_stats
fi

count() { field "$stats.$1" || echo 0; }
alerts=$(( $(count malicious) + $(count suspicious) ))
engines=$(( alerts + $(count undetected) + $(count harmless) ))
echo "VirusTotal: $alerts of $engines engines raised an alert"
echo "https://www.virustotal.com/gui/file/$hash"
(( alerts == 0 )) || fail "look at the alerts first"
(( engines >= 40 )) || fail "only $engines engines answered, try again in a few minutes"
