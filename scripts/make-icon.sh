#!/bin/zsh
# Makes every app icon size from design/icon.png (1024 x 1024, transparent background, macOS icon shape).
# 16 and 32 pixels come from design/icon-small.png, a close-up of the face.
set -euo pipefail
cd "$(dirname "$0")/.."
folder=App/Assets.xcassets/AppIcon.appiconset
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    size=$((points * scale))
    source=design/icon.png
    (( size > 32 )) || source=design/icon-small.png
    sips -s format png -z $size $size $source --out "$folder/icon_$points@${scale}x.png" >/dev/null
  done
done
