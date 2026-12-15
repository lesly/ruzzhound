#!/usr/bin/env python3
"""Makes the pictures of the website and the background of the installer window. Needs Pillow and macOS.

    Ruzzhound --debug-snapshots <folder>              (a debug build draws every screen with invented apps)
    scripts/make-pictures.py website <folder>         into site/assets/
    scripts/make-pictures.py installer                scripts/dmg/background.tiff
"""
import pathlib
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "site/assets"
PAGE, INK, MUTED, BLUE = (247, 247, 248), (24, 24, 27), (83, 83, 88), (30, 106, 241)


def font(size, weight):
    result = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    result.set_variation_by_name(weight)
    return result


def save(image, name):
    image.quantize(256, dither=Image.Dither.NONE).save(ASSETS / name, optimize=True)
    print(name, image.size)


def paste_with_shadow(canvas, picture, position, radius, drop, blur, strength):
    mask = Image.new("L", picture.size)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, picture.width - 1, picture.height - 1), radius, fill=255)
    shadow = Image.new("L", canvas.size)
    shadow.paste(mask, (position[0], position[1] + drop))
    canvas.paste((0, 0, 0), (0, 0), shadow.filter(ImageFilter.GaussianBlur(blur)).point(lambda value: int(value * strength)))
    canvas.paste(picture, position, mask)


def website(folder):
    def screen(name, width=None):
        image = Image.open(pathlib.Path(folder) / f"{name}.png").convert("RGB")
        if width and image.width > width:
            image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
        return image

    for name, output, width in (
        ("popover-active-light", "popover.png", 640), ("popover-active-dark", "popover-dark.png", 640),
        ("log-light", "log.png", 2340), ("setup-1-welcome-light", "step1.png", 800), ("setup-5-done-light", "step3.png", 800),
    ):
        save(screen(name, width), output)

    # The second step is a small card beside System Settings, so it gets a quiet background of the same size as the others.
    step = Image.new("RGB", (800, 923), (232, 232, 236))
    card = screen("card-list-light").resize((546, 801), Image.LANCZOS)
    paste_with_shadow(step, card, ((step.width - card.width) // 2, (step.height - card.height) // 2), 28, 12, 24, 0.2)
    save(step, "step2.png")

    icon = Image.open(ROOT / "design/icon.png")
    icon.resize((256, 256), Image.LANCZOS).save(ASSETS / "icon.png", optimize=True)  # for phones and search engines
    icon.resize((256, 256), Image.LANCZOS).save(ASSETS / "icon.webp", quality=90, method=6)  # on the pages
    icon.crop((80, 80, 944, 960)).resize((64, 64), Image.LANCZOS).save(ASSETS / "favicon.png", optimize=True)

    social = Image.new("RGB", (1200, 630), PAGE)
    dog = icon.resize((300, 300), Image.LANCZOS)
    social.paste(dog, (64, 60), dog)
    draw = ImageDraw.Draw(social)
    draw.text((88, 372), "Stop your Mac from\ntalking to Russia", font=font(64, "Semibold"), fill=INK, spacing=6)
    draw.text((90, 548), "Ruzzhound. Free and open source.", font=font(28, "Regular"), fill=MUTED)
    menu = screen("popover-active-light", 390)
    paste_with_shadow(social, menu, (740, (social.height - menu.height) // 2), 24, 16, 28, 0.18)
    social.save(ASSETS / "social.png", optimize=True)


def installer():
    def background(scale, path):
        image = Image.new("RGB", (660 * scale, 420 * scale), PAGE)
        draw = ImageDraw.Draw(image)
        draw.text((330 * scale, 52 * scale), "Double click Ruzzhound to start", font=font(24 * scale, "Semibold"), fill=INK, anchor="mm")
        draw.text((330 * scale, 86 * scale), "It moves itself into Applications. You can also drag it there.",
                  font=font(14 * scale, "Regular"), fill=MUTED, anchor="mm")
        left, right, middle, thickness = 276 * scale, 384 * scale, 240 * scale, 7 * scale
        draw.rounded_rectangle((left, middle - thickness / 2, right - 8 * scale, middle + thickness / 2), thickness / 2, fill=BLUE)
        draw.polygon([(right - 24 * scale, middle - 20 * scale), (right, middle), (right - 24 * scale, middle + 20 * scale)], fill=BLUE)
        image.save(path, dpi=(72 * scale, 72 * scale))

    with tempfile.TemporaryDirectory() as folder:
        files = [f"{folder}/background.png", f"{folder}/background@2x.png"]
        background(1, files[0])
        background(2, files[1])
        subprocess.run(["tiffutil", "-cathidpicheck", *files, "-out", str(ROOT / "scripts/dmg/background.tiff")], check=True, capture_output=True)


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["website", folder]:
            website(folder)
        case ["installer"]:
            installer()
        case _:
            raise SystemExit(__doc__)
