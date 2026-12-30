"""Draws player/hud_icons.png, the line art of every weapon and grenade on the HUD, from pictures of the real models.
Needs NumPy and Pillow.

    godot --path . --script res://tools/readme_art.gd -- pictures <folder> guns
    python tools/hud_icons.py <folder>

The first command needs a screen (or xvfb-run). Run both again after changing a model.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

# In the same order as HUD_ICONS in player/hud.gd, four to a row.
ORDER = ["br", "pistol", "shotgun", "rocket", "sniper", "sword", "smg", "repeater", "crystal", "frag", "sticky"]
CELL = (512, 256)
PAD = 10
# Short guns would otherwise fill their cell and look bigger than the rifles.
SHRINK = {"pistol": .72, "smg": .84, "rocket": .92}
COLUMNS = 4


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def grey(values):
    return Image.fromarray(np.uint8(np.clip(values, 0, 1) * 255))


def line_art(path, centered, shrink):
    """A see-through body with bright edges: a strong outline, and thinner lines where the model's parts meet."""
    picture = Image.open(path).convert("RGBA")
    picture = picture.crop(picture.getchannel("A").getbbox())
    room = (CELL[0] - PAD * 2, CELL[1] - PAD * 2)
    scale = min(room[0] / picture.width, room[1] / picture.height) * shrink
    picture = picture.resize((round(picture.width * scale), round(picture.height * scale)), Image.LANCZOS)
    stage = Image.new("RGBA", CELL)
    # Guns sit against the right of their cell, so they line up beside the ammo count.
    stage.paste(picture, ((CELL[0] - picture.width) // 2 if centered else CELL[0] - PAD - picture.width, (CELL[1] - picture.height) // 2))
    alpha = stage.getchannel("A")
    solid = np.asarray(alpha, float) / 255
    # The median drops the wear painted on the metal and keeps the seams between parts.
    tone = Image.composite(stage.convert("L"), Image.new("L", CELL), alpha).filter(ImageFilter.MedianFilter(7)).filter(ImageFilter.GaussianBlur(1.2))
    light = np.asarray(tone, float) / 255
    down, across = np.gradient(light)
    inside = np.asarray(alpha.filter(ImageFilter.MinFilter(7)), float) / 255
    seams = grey(smooth(.018, .06, np.hypot(down, across)) * inside).filter(ImageFilter.GaussianBlur(.8))
    outline = grey(solid - np.asarray(alpha.filter(ImageFilter.MinFilter(9)), float) / 255).filter(ImageFilter.GaussianBlur(.7))
    body = solid * (.13 + .20 * light)
    ink = np.maximum.reduce([body, np.asarray(seams, float) / 255 * .72, np.asarray(outline, float) / 255])
    out = np.full((CELL[1], CELL[0], 4), 255, "uint8")
    out[..., 3] = np.uint8(np.clip(ink, 0, 1) * 255)
    return Image.fromarray(out)


def main():
    folder = Path(sys.argv[1])
    rows = -(-len(ORDER) // COLUMNS)
    sheet = Image.new("RGBA", (CELL[0] * COLUMNS, CELL[1] * rows), (255, 255, 255, 0))
    for i, name in enumerate(ORDER):
        sheet.paste(line_art(folder / f"gun_{name}.png", name in ("frag", "sticky"), SHRINK.get(name, 1)), (i % COLUMNS * CELL[0], i // COLUMNS * CELL[1]))
    target = Path(__file__).resolve().parent.parent / "player" / "hud_icons.png"
    sheet.save(target, optimize=True)
    print(target)


if __name__ == "__main__":
    main()
