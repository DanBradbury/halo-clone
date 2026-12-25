"""Draws the leaf textures for the Overgrowth jungle: a 2x2 atlas of leaf sprays with transparent backgrounds.

Tiles: broadleaf spray (top left), fern frond (top right), hanging vine (bottom left), small-leaf canopy (bottom right).
Usage: python tools/foliage_atlas.py   (needs NumPy and Pillow)
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TILE = 512
SS = 2
N = TILE * SS


def leaf(layer, base, angle, length, width, color, vein=True, tip=1.5):
    """One pointed leaf from `base`, shaded across its midrib."""
    d = ImageDraw.Draw(layer)
    ca, sa = math.cos(angle), math.sin(angle)
    left, right, mid = [], [], []
    for i in range(17):
        t = i / 16
        half = width * (math.sin(math.pi * t ** .72) ** tip if t < 1 else 0)
        bend = length * .10 * t * t
        x, y = t * length, bend
        mid.append((base[0] + ca * x - sa * y, base[1] + sa * x + ca * y))
        left.append((base[0] + ca * x - sa * (y - half), base[1] + sa * x + ca * (y - half)))
        right.append((base[0] + ca * x - sa * (y + half), base[1] + sa * x + ca * (y + half)))
    light = tuple(min(255, int(c * 1.16)) for c in color)
    dark = tuple(int(c * .80) for c in color)
    d.polygon(left + mid[::-1], fill=light + (255,))
    d.polygon(right + mid[::-1], fill=dark + (255,))
    if vein:
        rib = tuple(min(255, int(c * 1.45)) for c in color)
        d.line(mid, fill=rib + (255,), width=max(2, int(width * .09)))
        for i in range(3, 14, 2):
            for edge in (left, right):
                d.line([mid[i - 1], edge[min(16, i + 2)]], fill=tuple(int(c * .92) for c in color) + (255,), width=max(1, int(width * .04)))


def green(rng, base=(74, 112, 42), spread=22):
    k = rng.uniform(-spread, spread)
    return tuple(int(max(8, min(240, c + k + rng.uniform(-8, 8)))) for c in base)


def blank():
    return Image.new("RGBA", (N, N), (0, 0, 0, 0))


def broadleaf(rng):
    img = blank()
    cx, cy = N * .5, N * .93
    for i in range(90):
        r = (1 - i / 90) ** .7
        a = -math.pi / 2 + rng.uniform(-1.45, 1.45)
        dist = N * .52 * r * rng.uniform(.35, 1)
        x, y = cx + math.cos(a) * dist * .80, cy - N * .06 + math.sin(a) * dist
        shade = .62 + .5 * (i / 90)
        leaf(img, (x, y), a + rng.uniform(-.7, .7), N * rng.uniform(.17, .27), N * rng.uniform(.040, .062),
             tuple(int(c * shade) for c in green(rng)))
    return img


def fern(rng):
    img = blank()
    d = ImageDraw.Draw(img)
    base = (N * .5, N * .985)
    spine = [(base[0] + math.sin(t / 40 * 1.3) * N * .06, base[1] - t / 40 * N * .95) for t in range(41)]
    d.line(spine, fill=(92, 104, 44, 255), width=int(N * .010))
    for i in range(3, 41):
        t = i / 40
        reach = N * .43 * math.sin(math.pi * min(1, t * .80 + .17)) ** .9 * (1 - t * .35)
        for side in (-1, 1):
            angle = -math.pi / 2 + side * (1.18 - t * .35)
            leaf(img, spine[i], angle, reach, N * .0155, green(rng, (82, 126, 44), 14), False, .8)
    return img


def vine(rng):
    img = blank()
    d = ImageDraw.Draw(img)
    for strand in range(4):
        x0 = N * (.17 + .22 * strand)
        bottom = N * rng.uniform(.62, .98)
        pts = [(x0 + math.sin(y / N * 7 + strand) * N * .025, y) for y in range(0, int(bottom), 12)]
        d.line(pts, fill=(70, 74, 36, 255), width=int(N * .007))
        for i in range(2, len(pts), 3):
            for side in (-1, 1):
                leaf(img, pts[i], math.pi / 2 - side * rng.uniform(.5, 1.25), N * rng.uniform(.055, .090),
                     N * .020, green(rng, (70, 112, 44), 24), True, 1.2)
    return img


def canopy(rng):
    img = blank()
    for i in range(2600):
        a = rng.uniform(0, math.tau)
        r = N * .37 * math.sqrt(rng.random()) * (1 + .16 * math.sin(a * 5) + .07 * math.sin(a * 13))
        depth = i / 2600
        shade = .50 + .62 * depth
        leaf(img, (N * .5 + math.cos(a) * r, N * .5 + math.sin(a) * r), a + rng.uniform(-1.1, 1.1),
             N * rng.uniform(.030, .056), N * rng.uniform(.007, .013), tuple(int(c * shade) for c in green(rng, (72, 108, 40), 24)), False)
    return img


def blurred(a, radius):
    bands = [Image.fromarray(a[..., c].astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius)) for c in range(a.shape[-1])]
    return np.stack([np.asarray(b).astype(np.float32) for b in bands], -1)


def main():
    rng = random.Random(4211)
    sheet = Image.new("RGBA", (N * 2, N * 2), (0, 0, 0, 0))
    for index, tile in enumerate((broadleaf, fern, vine, canopy)):
        sheet.paste(tile(rng), ((index % 2) * N, (index // 2) * N))
    sheet = sheet.resize((TILE * 2, TILE * 2), Image.LANCZOS)
    # Bleed leaf colour outward so mipmaps never pull in a dark fringe.
    rgba = np.asarray(sheet).astype(np.float32)
    alpha = rgba[..., 3:] / 255
    premult = rgba[..., :3] * alpha
    fill = np.zeros_like(premult)
    weight = np.zeros_like(alpha)
    for radius in (2, 6, 18, 60):
        c, w = blurred(premult, radius), blurred(alpha * 255, radius) / 255
        take = (weight < .02) & (w > .012)
        fill = np.where(take, c / np.maximum(w, 1e-4), fill)
        weight = np.where(take, 1, weight)
    out = np.where(alpha > .02, rgba[..., :3] * alpha + fill * (1 - alpha), fill)
    out = np.where(weight + alpha > .02, out, np.array([60, 90, 36]))
    result = np.concatenate([np.clip(out, 0, 255), rgba[..., 3:]], -1).astype(np.uint8)
    path = os.path.join(os.path.dirname(__file__), "..", "overgrowth", "foliage.png")
    Image.fromarray(result, "RGBA").save(path, optimize=True)
    print("wrote", os.path.normpath(path))


main()
