#!/usr/bin/env python3
"""Makes the scenery of the home page from the large originals. Needs Pillow.

    scripts/make-world.py [folder]        from design/world/ (or another folder) into site/assets/world-<name>.webp
"""
import pathlib
import sys

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
# Name and width on the page, for sharp screens as far as the originals allow.
PICTURES = {
    "dog-bite": 900, "dog-dig": 900, "dog-sit": 800, "dog-detective": 900, "server": 700,
    "cloud-1": 560, "cloud-2": 560, "cloud-3": 560, "cloud-bank": 2000, "storm": 2000,
    "mountains": 2000, "meadow": 2000, "underground": 2000, "night": 2000,
}
# The same pictures after sunset, see site/assets/night.css. The other ones are dark already and stay as they are.
for name in ["dog-bite", "dog-dig", "dog-detective", "cloud-1", "cloud-2", "cloud-3", "cloud-bank", "storm", "mountains", "meadow"]:
    PICTURES[f"{name}-night"] = PICTURES[name]

folder = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "design/world"
total = 0
for name, width in PICTURES.items():
    picture = Image.open(folder / f"{name}.webp")
    if picture.width > width:
        picture = picture.resize((width, round(picture.height * width / picture.width)), Image.LANCZOS)
    output = ROOT / f"site/assets/world-{name}.webp"
    picture.save(output, quality=82, method=6)
    total += output.stat().st_size
    print(output.name, picture.size, f"{output.stat().st_size // 1024} KB")
print(f"{total // 1024} KB in all")
