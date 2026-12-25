"""Bake the two tiling detail maps every surface shader samples.

python tools/surface_maps.py      (needs numpy and Pillow)

look/detail.png         R broad weathering, G fine grain, B scratches, A chips and pits
look/detail_normal.png  tangent-space normal of the grain and pits
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
OUT = Path(__file__).resolve().parents[1] / "look"
rng = np.random.default_rng(7041)


def spectral(power, low, high):
    """Noise shaped in frequency space, so it wraps without a seam."""
    freq = np.fft.fftfreq(SIZE) * SIZE
    radius = np.hypot(*np.meshgrid(freq, freq))
    gain = np.where((radius >= low) & (radius <= high), 1.0 / np.maximum(radius, 1) ** power, 0)
    field = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * gain).real
    return np.clip(.5 + .19 * (field - field.mean()) / field.std(), 0, 1)


def scratches(count):
    image = Image.new("L", (SIZE, SIZE), 0)
    draw = ImageDraw.Draw(image)
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        angle = rng.normal(.5, .5)
        length = rng.uniform(15, 190)
        dx, dy = np.cos(angle) * length, np.sin(angle) * length
        level = int(rng.uniform(50, 255))
        for ox in (-SIZE, 0, SIZE):
            for oy in (-SIZE, 0, SIZE):
                draw.line([x + ox, y + oy, x + ox + dx, y + oy + dy], fill=level, width=1)
    return np.asarray(image.filter(ImageFilter.GaussianBlur(.6)), dtype=float) / 255


def slope(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    normal = np.dstack([-dx, dy, np.ones_like(height)])
    return normal / np.linalg.norm(normal, axis=2, keepdims=True)


broad = spectral(1.55, 2, 90)
grain = spectral(.55, 40, 460)
lumps = spectral(1.1, 14, 200)
chips = np.clip((lumps - .66) * 7, 0, 1)
detail = np.dstack([broad, grain, scratches(900), chips])
Image.fromarray((detail * 255).astype(np.uint8), "RGBA").save(OUT / "detail.png", optimize=True)
relief = slope(grain * .55 + lumps * .8 - chips * .9, 2.4)
Image.fromarray(((relief * .5 + .5) * 255).astype(np.uint8), "RGB").save(OUT / "detail_normal.png", optimize=True)
