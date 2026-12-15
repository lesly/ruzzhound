#!/bin/zsh
# The receiver of app reports (server/), on the machine that RUZZHOUND_HOST names in the SSH settings.
#
#   scripts/reports.sh           Print the reported apps, most reported first
#   scripts/reports.sh deploy    Put the committed version of server/ online. The totals stay.
set -euo pipefail
cd "$(dirname "$0")/.."
host="${RUZZHOUND_HOST:-hermes}"

if [[ "${1:-}" == deploy ]]; then
  python3 -m unittest discover -q server
  git archive HEAD server | ssh "$host" 'mkdir -p ~/ruzzhound && tar -x -C ~/ruzzhound'
  ssh "$host" 'cd ~/ruzzhound/server && docker compose up -d --build --wait --quiet-pull 2>&1 | tail -3'
else
  ssh "$host" 'docker exec ruzzhound-reports python /app/reports.py show'
fi
