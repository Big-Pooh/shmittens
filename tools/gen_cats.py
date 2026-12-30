#!/usr/bin/env python3
"""The other playable cats (backlog 14, scripts/cats.gd): Shmitten's sheet with the colours swapped.

    python3 tools/gen_cats.py

Every pixel keeps its place, so all animations and hats fit. A cat is a line in CATS: for the fur, the
cape and the mask, the (dark, light) colours its shades run between. Needs Pillow.
"""
import colorsys
import os

from PIL import Image

ART = os.path.join(os.path.dirname(__file__), "..", "Art")
SHEET = os.path.join(ART, "Popo-AnimationSheet.png")

# id -> part -> (dark, light)
CATS = {
    "echo": {"fur": ((86, 78, 130), (214, 208, 248)), "cape": ((190, 40, 120), (255, 130, 190)), "mask": ((30, 8, 60), (92, 30, 130))},
}


def part_of(r, g, b):
    """fur (orange), cape (blue), mask (navy), or None: outline, eyes, muzzle, medal."""
    h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    if s < 0.6 or v < 0.15:
        return None
    if 0.07 < h < 0.13:
        return "fur"
    if 0.5 < h < 0.72:
        return "cape" if v > 0.9 else "mask"
    return None


def main():
    sheet = Image.open(SHEET).convert("RGBA")
    # each part's darkest and lightest shade in the original
    values = {}
    for r, g, b, a in sheet.getdata():
        part = part_of(r, g, b) if a else None
        if part:
            values.setdefault(part, []).append(r + g + b)
    span = {part: (min(v), max(v)) for part, v in values.items()}
    for cat, colours in CATS.items():
        out = sheet.copy()
        pixels = out.load()
        for y in range(out.height):
            for x in range(out.width):
                r, g, b, a = pixels[x, y]
                part = part_of(r, g, b) if a else None
                if part is None:
                    continue
                low, high = span[part]
                t = (r + g + b - low) / max(high - low, 1)
                dark, light = colours[part]
                pixels[x, y] = tuple(round(d + (l - d) * t) for d, l in zip(dark, light)) + (a,)
        out.save(os.path.join(ART, "Generated", "cat_%s.png" % cat))
        print("wrote cat_%s.png" % cat)


if __name__ == "__main__":
    main()
