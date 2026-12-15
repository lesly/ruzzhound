#!/bin/zsh
# Makes every app icon size from design/icon.png (1024 x 1024, transparent background, macOS icon shape).
set -euo pipefail
cd "$(dirname "$0")/.."
folder=App/Assets.xcassets/AppIcon.appiconset
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    sips -s format png -z $((points * scale)) $((points * scale)) design/icon.png --out "$folder/icon_$points@${scale}x.png" >/dev/null
  done
done
