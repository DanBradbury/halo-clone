"""Makes the pictures in docs/ that the README shows, and the floors in menu/floors/. Needs NumPy, Pillow and Godot 4.8.

    python tools/readme_art.py --godot /path/to/godot

tools/readme_art.gd photographs the maps and guns and measures the floors. This draws the plans and the kill time
chart from that, so moving a weapon or changing its damage only takes another run. Taking the photographs needs a
screen (or xvfb-run); --keep <folder> saves them there and reuses the ones it already holds.
"""
import argparse
import html
import json
import re
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
WIDE = 1800
MARGIN = 28
VOID, SOLID = -100, 100

NAMES = {"br": "Battle rifle", "pistol": "Pistol", "shotgun": "Shotgun", "rocket": "Rockets", "sniper": "Sniper",
    "sword": "Sword", "smg": "SMG", "repeater": "Repeater", "crystal": "Crystal", "camo": "Camo",
    "frags": "Frags", "stickies": "Stickies"}
POWER = {"sniper", "rocket", "sword", "camo"}
# Pill fill and the ink on it.
KINDS = {"power": ("#ffb13d", "#1b1205"), "gun": ("#cfe3f5", "#0e1a26"), "grenade": ("#7fd68a", "#08200c"),
    "goal": ("#e58cff", "#22062b"), "lift": ("#4fd9ee", "#04222a")}
BACK = "#0f1720"

# The name of each floor, then place names as [text, east, south] in metres from the middle.
PLANS = {
    "the_arena": [["Lower floors", [["WEST BASE", -34, -4.6], ["EAST BASE", 34, -4.6], ["CORE", 0, 1.6], ["TERRACE", 0, 16.6], ["FORGE", 0, 22.6]]],
        ["Upper floor", [["WEST BASE", -30, 0], ["EAST BASE", 30, 0], ["OVERLOOK", 0, -20.6]]]],
    "four_shrines": [["Lower floor", [["ROOT", -26.5, -22.4], ["EMBER", 26.5, -22.4], ["TIDE", -26.5, 21.5], ["DAWN", 26.5, 21.5]]],
        ["Upper floor", [["ROOT", -26.5, -26.5], ["EMBER", 26.5, -26.5], ["TIDE", -26.5, 26.5], ["DAWN", 26.5, 26.5]]]],
    "overgrowth": [["Ground", [["SUNSPIRE", -31, -18.6], ["ARCHIVE", 31, -18.6], ["CISTERN", 31, 18.6], ["ROOTWORKS", -31, 30]]],
        ["Middle floor", [["SUNSPIRE", -31, -30], ["ARCHIVE", 31, -33], ["CISTERN", 31, 28], ["ROOTWORKS", -31, 34.5], ["HEART", 0, 4.6]]],
        ["Top floor", [["SUNSPIRE", -31, -18.8]]]],
    "slipstream": [["Bottom deck", [["MACHINERY BAY", 0, -9], ["SERVICE", -28, 57], ["DYNAMO", 38, 58]]],
        ["Middle deck", [["SWITCHYARD", 0, 19], ["INTAKE", 22, -50], ["RELAY", -49, -50]]],
        ["Tower roofs", [["TOWER 01", -56, -12], ["TOWER 02", 57, 16]]]],
    "copperhead": [["Canyon", [["WEST BASE", -94, 12], ["EAST BASE", 94, -12], ["ARCH", 0, 9], ["LEDGE", -46, -50], ["SLOT", -58, 34], ["LEDGE", 46, 50], ["SLOT", 58, -34]]]]}

# Roofs nobody plays on, as [west, east, north, south] on one floor. They are drawn as dark as the ground below.
ROOFS = {("overgrowth", 2): [[-20, 50, -50, 50], [-50, 50, -14.6, 50]], ("slipstream", 1): [[-73, 17, 47.8, 68], [4.9, 13.1, 15.1, 48]],
    ("slipstream", 2): [[-13, 41.9, -55, -35.5], [-73, -41.9, -55, -38.5],
        [-30.1, -11, -49.1, -40.9], [-4.1, 4.1, -37, -15.1]]}


def font(size, bold=False):
    for name in (["Inter-SemiBold.otf", "seguisb.ttf", "DejaVuSans-Bold.ttf"] if bold else ["Inter-Medium.otf", "segoeui.ttf", "DejaVuSans.ttf"]):
        for folder in ("", "/usr/share/fonts/opentype/inter/", "/usr/share/fonts/truetype/dejavu/"):
            try:
                return ImageFont.truetype(folder + name, size)
            except OSError:
                pass
    return ImageFont.load_default(size)


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (1, 3, 5)], float)


def floor_picture(heights, base):
    """Colours one floor: the storey itself in blue-grey, what lies below it darker, cover on it lighter, walls palest."""
    stops = [(-9, "#17232f"), (-3, "#1d2c3a"), (-.4, "#33495c"), (0, "#3d566b"), (1.3, "#587389"), (4, "#7790a4"), (9, "#90a6b7")]
    level = np.clip(heights - base, stops[0][0], stops[-1][0])
    paint = np.stack([np.interp(level, [s[0] for s in stops], [rgb(s[1])[c] for s in stops]) for c in range(3)], -1)
    paint[heights >= SOLID] = rgb("#b9c8d4")
    paint[heights <= VOID] = rgb(BACK)
    # A line wherever the floor drops more than a step.
    edge = np.zeros(heights.shape, bool)
    for axis in (0, 1):
        jump = np.abs(np.diff(heights, axis=axis)) > .3
        edge[tuple(slice(0, -1) if a == axis else slice(None) for a in (0, 1))] |= jump
    paint[edge] = paint[edge] * .35 + rgb(BACK) * .65
    return Image.fromarray(paint.astype("uint8"))


def pill(draw, middle, text, kind, face):
    fill, ink = KINDS[kind]
    box = pill_box(middle, text, face)
    draw.rounded_rectangle(box, 7, fill, BACK, 2)
    draw.text(((box[0] + box[2]) / 2, (box[1] + box[3]) / 2), text, ink, face, "mm")


def pill_box(middle, text, face):
    w = face.getlength(text) / 2 + 8
    return [middle[0] - w, middle[1] - 15, middle[0] + w, middle[1] + 15]


def settle(marks, face, size, boxes):
    """Slides labels off each other and off every marker, starting just above their own. `boxes` is what is taken already."""
    dots = [m[0] for m in marks]
    for at, text, _ in marks:
        half = face.getlength(text) / 2 + 8
        best = None
        for reach in (27, 44, 62, 84):
            for turn in range(16):
                a = -np.pi / 2 + turn * np.pi / 8
                spot = (at[0] + np.cos(a) * (reach + (half - 14) * abs(np.cos(a))), at[1] + np.sin(a) * reach)
                box = pill_box(spot, text, face)
                bad = sum(max(0, min(box[2], b[2]) - max(box[0], b[0]) + 4) * max(0, min(box[3], b[3]) - max(box[1], b[1]) + 4) for b in boxes)
                bad += 500 * sum(box[0] - 9 < d[0] < box[2] + 9 and box[1] - 9 < d[1] < box[3] + 9 for d in dots)
                bad += 5000 * (box[0] < 2 or box[1] < 2 or box[2] > size[0] - 2 or box[3] > size[1] - 2)
                bad += reach * 2 + turn % 15
                if best is None or bad < best[0]: best = (bad, spot, box)
        boxes.append(best[2])
        yield best[1]


def read_floors(name, folder):
    """The measurements of one map, and for each floor its heights and how high it stands."""
    facts = json.loads((folder / f"{name}.json").read_text())
    metres = lambda value, size: int(np.clip((value + size / facts["detail"] / 2) * facts["detail"], 0, size))
    floors = []
    for n in range(len(PLANS[name])):
        heights = np.fromfile(folder / f"{name}_{n}.heights", "<f4").reshape(facts["height"], facts["width"]).copy()
        base = {0: 0, 1: 6, 2: 12}[n]
        for west, east, top_edge, bottom in ROOFS.get((name, n), []):
            part = heights[metres(top_edge, facts["height"]):metres(bottom, facts["height"]), metres(west, facts["width"]):metres(east, facts["width"])]
            part[part > VOID] = np.minimum(part[part > VOID], base - 6)
        floors.append((heights, base))
    return facts, floors


def draw_menu_floors(name, folder):
    """The bare floors behind the weapon spots on the custom match page. menu/armory.gd lays them out in metres, so they stay uncropped."""
    for n, (heights, base) in enumerate(read_floors(name, folder)[1]):
        floor_picture(heights, base).quantize(64).save(ROOT / "menu" / "floors" / f"{name}_{n}.png", optimize=True)


def draw_plan(name, folder):
    facts, measured = read_floors(name, folder)
    floors = PLANS[name]
    count = len(floors)
    floor_heights = [heights for heights, _ in measured]
    # Leave out empty air to the north and south.
    rows = np.nonzero(np.any([h > VOID for h in floor_heights], (0, 2)))[0]
    first, last = max(0, rows[0] - 8), min(facts["height"], rows[-1] + 9)
    north = facts["height"] / facts["detail"] / 2 - first / facts["detail"]
    width = (WIDE - MARGIN * (count + 1)) // count
    scale = width / facts["width"] * facts["detail"]
    height = round((last - first) / facts["detail"] * scale)
    top, foot = 78, 74
    sheet = Image.new("RGB", (WIDE, top + height + foot), BACK)
    draw = ImageDraw.Draw(sheet)
    small, label, title = font(21, True), font(24, True), font(30, True)
    used = set()
    for n, (caption, places) in enumerate(floors):
        cut = facts["cuts"][n]
        below = facts["cuts"][n - 1] if n else -50
        heights, base = measured[n]
        panel = floor_picture(heights[first:last], base).resize((width, height), Image.LANCZOS)
        pen = ImageDraw.Draw(panel)

        def place(at):
            return ((at[0] + facts["width"] / facts["detail"] / 2) * scale, (at[-1] + north) * scale)

        taken = []
        for text, east, south in places:
            at = place([east, south])
            half = label.getlength(text) / 2
            at = (min(max(at[0], half + 10), width - half - 10), at[1])
            pen.text(at, text, "#ffffff", label, "mm", stroke_width=3, stroke_fill="#22313f")
            taken.append([at[0] - half, at[1] - 13, at[0] + half, at[1] + 13])
        here = lambda at: below < at[1] <= cut
        marks = []
        for item in facts["items"]:
            if not here(item["at"]): continue
            kind = "power" if item["kind"] in POWER else "grenade" if item["kind"] in ("frags", "stickies") else "gun"
            marks.append((place(item["at"]), NAMES[item["kind"]], kind))
        for team, at in enumerate(facts["flags"]):
            if here(at): marks.append((place(at), ["Red flag", "Blue flag"][team], "goal"))
        if facts["skull"] and here(facts["skull"]) and not any(np.hypot(*np.subtract(m[0], place(facts["skull"]))) < 12 and m[1] == "Skull" for m in marks):
            marks.append((place(facts["skull"]), "Skull", "goal"))
        for kind, spots in (("Lift", facts["lifts"]), ("Gate", facts["gates"])):
            marks += [(place(at), kind, "lift") for at in spots if here(at)]
        for start, end in facts["cannons"]:
            if not here(start): continue
            # An arrow the first stretch of the way shows which way it throws.
            a, way = np.array(place(start)), np.subtract(place(end), place(start))
            way = way / np.hypot(*way)
            tip, across = a + way * 13 * scale, np.array([-way[1], way[0]])
            pen.line([*a, *tip], KINDS["lift"][0], 4)
            pen.polygon([tuple(tip + way * 9), tuple(tip + across * 8 - way * 5), tuple(tip - across * 8 - way * 5)], KINDS["lift"][0])
            marks.append((tuple(a), "Cannon", "lift"))
            taken += [[*(a + way * reach - 7), *(a + way * reach + 7)] for reach in np.linspace(10, 13 * scale + 9, 6)]
        # The labels that matter most choose their place first.
        marks.sort(key=lambda m: list(KINDS).index(m[2]))
        spots = list(settle(marks, small, (width, height), taken))
        for (at, _, kind), spot in zip(marks, spots): pen.line([at, spot], KINDS[kind][0], 3)
        for at, _, kind in marks:
            pen.ellipse([at[0] - 8, at[1] - 8, at[0] + 8, at[1] + 8], KINDS[kind][0], BACK, 2)
            used.add(kind)
        for (_, text, kind), spot in zip(marks, spots): pill(pen, spot, text, kind, small)
        left = MARGIN + n * (width + MARGIN)
        sheet.paste(panel, (left, top))
        draw.text((left, 40), caption, "#e8eff5", title, "lm")
    x, y = MARGIN, top + height + foot // 2
    for kind, text in (("power", "Power weapon"), ("gun", "Gun"), ("grenade", "Grenades"), ("goal", "Objective"), ("lift", "Lift, cannon or gate" if facts["cannons"] else "Lift or gate")):
        if kind not in used: continue
        draw.ellipse([x, y - 9, x + 18, y + 9], KINDS[kind][0])
        draw.text((x + 28, y), text, "#c3d0db", font(22), "lm")
        x += 28 + font(22).getlength(text) + 40
    # Every map is drawn with north at the top.
    right = WIDE - MARGIN
    draw.text((right, y), "North is up", "#c3d0db", font(22), "rm")
    x = right - font(22).getlength("North is up") - 40 - 10 * scale
    draw.line([x, y, x + 10 * scale, y], "#c3d0db", 3)
    draw.text((x - 12, y), "10 m", "#c3d0db", font(22), "rm")
    sheet.save(DOCS / f"{name}_plan.png", optimize=True)


def draw_guns(folder):
    for path in sorted(folder.glob("gun_*.png")):
        gun = Image.open(path)
        box = gun.getchannel("A").point(lambda a: 255 * (a > 12)).getbbox()
        gun = gun.crop(box)
        gun.thumbnail((300, 130), Image.LANCZOS)
        card = Image.new("RGBA", (320, 150))
        card.alpha_composite(gun, ((320 - gun.width) // 2, (150 - gun.height) // 2))
        card.save(DOCS / f"{path.stem}.png", optimize=True)


# Rows of the kill time chart: name, note, and which lines of tests/kill_times.gd give the quick and the slow end.
AIMED = [("Sniper", "", "sniper"), ("SMG", "", "smg"), ("Battle rifle", "", "br"), ("Pistol", "", "pistol")]
RANGED = [("Sword", "1.5 and 8 m", "sword"), ("Rocket launcher", "3 and 14 m", "rocket"), ("Melee", "2 m", "melee"),
    ("Energy repeater", "10 m", "repeater"), ("Shotgun", "3 and 10 m", "shotgun"), ("Crystal seeker", "3 and 14 m", "crystal")]
THEMES = {"light": ("#ffffff", "#191919", "#666666", "#e7e7e7", "#c2c2c2", "#257de0", "#f47230"),
    "dark": ("#191919", "#efefef", "#9c9c9c", "#303030", "#474747", "#338ced", "#e76624")}


def draw_kill_times(report):
    """Reads what tests/kill_times.gd printed and draws it once for light pages and once for dark ones."""
    times = {gun: [float(a), float(b)] for gun, a, b in re.findall(r"(\w+)\s+headshots ([\d.]+) s, body shots ([\d.]+) s", report)}
    for gun, _, seconds in re.findall(r"(\w+)\s+at\s+([\d.]+) m ([\d.]+) s", report): times.setdefault(gun, []).append(float(seconds))
    left, right, row = 230, 800, 34
    across = lambda seconds: left + (right - left) * seconds / 3
    for theme, (surface, ink, soft, grid, axis, quick, slow) in THEMES.items():
        out, y = [], 64
        write = lambda x, y, text, size=14, fill=ink, anchor="start", weight=400: out.append(
            f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" text-anchor="{anchor}" font-weight="{weight}">{html.escape(text)}</text>')
        write(24, 34, "Seconds to kill a player with full shield and health, when nothing misses", 16, weight=600)
        for heading, names, rows in (("Aimed guns, at 12 m", ("All headshots", "All body shots"), AIMED), ("Everything else, by distance", ("Close", "Far"), RANGED)):
            write(24, y + 5, heading, 14, soft, weight=600)
            x = left
            for colour, name in zip((quick, slow), names):
                out.append(f'<circle cx="{x + 6}" cy="{y}" r="5" fill="{colour}"/>')
                write(x + 18, y + 5, name, 13, soft)
                x += 130
            top = y + 18
            foot = top + row * len(rows)
            for tick in range(7):
                out.append(f'<path d="M{across(tick / 2):.1f} {top}V{foot}" stroke="{axis if tick == 0 else grid}"/>')
            for n, (name, note, gun) in enumerate(rows):
                y = top + row * (n + .5)
                write(24, y + 5, name)
                if note: write(left - 14, y + 5, note, 12, soft, "end")
                ends = [across(times[gun][0]), across(times[gun][-1])]
                if ends[1] > ends[0]: out.append(f'<path d="M{ends[0]:.1f} {y}H{ends[1]:.1f}" stroke="{axis}" stroke-width="2"/>')
                # Ends that nearly touch share the space to their right.
                close = 0 < ends[1] - ends[0] < 60
                for x, colour, seconds in list(zip(ends, (quick, slow), (times[gun][0], times[gun][-1])))[:1 if ends[0] == ends[1] else 2]:
                    out.append(f'<circle cx="{x:.1f}" cy="{y}" r="6" fill="{colour}" stroke="{surface}" stroke-width="2"/>')
                    if not close and (x == ends[1] or ends[0] - left < 40):
                        above = x == ends[0] and ends[0] != ends[1]
                        write(x + 12, y - 4 if above else y + 5, f"{seconds:.2f}", 13)
                    elif not close: write(x - 12, y + 5, f"{seconds:.2f}", 13, anchor="end")
                if close: write(ends[1] + 12, y + 5, f"{times[gun][0]:.2f} to {times[gun][-1]:.2f}", 13)
            for tick in range(7): write(across(tick / 2), foot + 18, f"{tick / 2:g}" + (" s" if tick == 6 else ""), 12, soft, "middle")
            y = foot + 52
        height = y - 20
        (DOCS / f"kill_times_{theme}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 840 {height:.0f}" width="840" height="{height:.0f}" '
            f'font-family="system-ui, -apple-system, Segoe UI, sans-serif"><title>Time to kill for every weapon</title>'
            f'<rect width="840" height="{height:.0f}" rx="8" fill="{surface}"/>' + "".join(out) + "</svg>\n", encoding="utf-8", newline="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--keep", type=Path, help="keep the pictures and measurements in this folder and reuse any already there")
    options = parser.parse_args()
    DOCS.mkdir(exist_ok=True)
    folder = options.keep or Path(tempfile.mkdtemp())
    folder.mkdir(exist_ok=True)

    def godot(*words):
        return subprocess.run([options.godot, "--path", str(ROOT), *words], capture_output=True, text=True, encoding="utf-8", check=True).stdout

    if not (folder / "slipstream.json").exists(): godot("--headless", "--script", "res://tools/readme_art.gd", "--", "plans", str(folder))
    if not (folder / "gun_br.png").exists(): godot("--resolution", "1280x720", "--script", "res://tools/readme_art.gd", "--", "pictures", str(folder))
    if not (folder / "kill_times.txt").exists():
        (folder / "kill_times.txt").write_text(godot("--headless", "--fixed-fps", "60", "--script", "res://tests/kill_times.gd"))
    draw_kill_times((folder / "kill_times.txt").read_text())
    for name in ("the_arena", "four_shrines", "overgrowth", "copperhead"): Image.open(folder / f"{name}.png").convert("RGB").save(DOCS / f"{name}.jpg", quality=88)
    (ROOT / "menu" / "floors").mkdir(exist_ok=True)
    for name in PLANS:
        draw_plan(name, folder)
        draw_menu_floors(name, folder)
    draw_guns(folder)


if __name__ == "__main__":
    main()
