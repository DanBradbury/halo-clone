"""Sculpts the soldier: player/body/soldier.glb and the two textures baked for it.

    pip install numpy pillow scipy scikit-image fast-simplification xatlas
    python tools/sculpt_soldier.py            the real thing, a minute or two
    python tools/sculpt_soldier.py --draft    coarse, for trying out a shape

Armour is made the way armour is made: a body form is drawn first, and each plate is that form pushed out by a few
millimetres and cut to an outline. Outlines are in metres, around the limb and up it, with 0 at the front.

Coordinates belong to the joint a part hangs on in player/soldier.gd: -Z is forward, +X is outward on a limb. Limbs
are made for the right side and mirrored by the game.
"""
from pathlib import Path

import numpy as np
from sculpt import (METAL, PAINT, PI, RUBBER, STEEL, SUIT, VISOR, LIGHT, Loft, Solid, ball, box, build, cut, facets, groove,
    mirrored, outline, plate, puck, ramp, seam, smax, smin, tube)

def weave(p):
    """The under-suit: fine horizontal ribs."""
    return .0007 * (.5 + .5 * np.cos(p[:, 1] * 2 * PI / .0085))

def both(points):
    """An outline drawn for the right half, closed over the middle."""
    return list(points) + [(-u, v) for u, v in reversed(points)]

def bolts(u, v, spots, radius=.0034):
    """Round fasteners, sunk around the rim."""
    d = np.min([np.hypot(u - a, v - b) for a, b in spots], 0)
    return groove(np.abs(d - radius), .0008, .0013)

def hump(x, middle, width):
    return np.exp(-((x - middle) / width) ** 2)


def pelvis():
    body = Loft([(-.125, .070, .066, .076), (-.075, .140, .098, .112), (-.01, .168, .114, .124), (.06, .156, .110, .114), (.12, .148, .106, .108)])
    def belt(p):
        s = body.side(p)
        return cut(cut(s - .014, -s - .004, .001), np.abs(p[:, 1] - .064) - .021)
    def belt_seams(p):
        u = np.abs(body.angle(p)) * .16
        return groove(np.abs(u - .068)) + groove(np.abs(u - .30)) + groove(np.abs(p[:, 1] - .064) - .0125, .0009)
    def fork(p):
        q = mirrored(p)
        return plate(body.side(p), p, -.004, .012, outline(q[:, 0], p[:, 1], both([(0, .040), (.062, .040), (.074, .018), (.040, -.052), (.026, -.122), (0, -.122)])) + 1.0 * (p[:, 2] > 0))
    def seat(p):
        q = mirrored(p)
        return plate(body.side(p), p, -.004, .011, outline(q[:, 0], p[:, 1], both([(0, .040), (.112, .040), (.120, .000), (.085, -.055), (.030, -.105), (0, -.105)])) + 1.0 * (p[:, 2] < 0))
    # The hip guards stand clear of the thigh, which swings underneath them.
    flare = Loft([(-.13, .244, .136, .142), (-.05, .226, .134, .140), (.05, .180, .122, .126)], faces=[a * b for a in (1, -1) for b in (.5, 1.1, PI / 2, 2.05, 2.65)])
    guard_line = [(-.105, .036), (.100, .036), (.118, .010), (.088, -.090), (.052, -.112), (-.040, -.112), (-.088, -.082), (-.118, .006)]
    def around(p):
        q = mirrored(p)
        return (flare.angle(q) - PI / 2) * .16, p[:, 1]
    def guard(p):
        return plate(flare.side(p), p, -.007, .006, outline(*around(p), guard_line), .004)
    def guard_marks(p):
        u, v = around(p)
        return groove(np.abs(outline(u, v, guard_line) + .013)) + groove(seam(u, v, [(-.094, -.030), (-.030, -.052), (.040, -.052), (.100, -.030)])) + bolts(u, v, [(-.085, .016), (.082, .016)])
    def pouch(p):
        q = mirrored(p)
        d = box(q, (.118, .040, -.112), (.031, .037, .019), .006, (0, .62, 0))
        return np.minimum(d, box(q, (.080, .046, .134), (.040, .036, .021), .007, (0, -.42, 0)))
    def pouch_marks(p):
        return groove(np.abs(p[:, 1] - .054), .0013, .002) + groove(np.abs(p[:, 1] - .016))
    def buckle(p):
        return box(p, (0, .064, -.122), (.030, .024, .011), .004, (0, 0, 0), (.12, .2))
    return (-.25, -.16, -.2), (.25, .15, .2), [
        Solid(SUIT, body, weave), Solid(METAL, belt, belt_seams), Solid(METAL, fork, lambda p: groove(np.abs(np.abs(p[:, 0]) - .020)) + groove(np.abs(p[:, 1] + .036))),
        Solid(METAL, seat, lambda p: groove(np.abs(p[:, 0]))), Solid(PAINT, guard, guard_marks), Solid(RUBBER, pouch, pouch_marks),
        Solid(STEEL, buckle, lambda p: groove(np.abs(np.maximum(np.abs(p[:, 0]) - .017, np.abs(p[:, 1] - .062) - .010))))]


def waist():
    body = Loft([(-.055, .146, .102, .104), (.02, .148, .104, .104), (.10, .158, .110, .108), (.18, .168, .116, .116), (.245, .178, .122, .124)])
    def ribs(p):
        return .0022 * (.5 + .5 * np.cos((p[:, 1] + .35 * np.abs(p[:, 0])) * 2 * PI / .021)) * ramp(np.abs(body.angle(p)), .75, .85) * (1 - ramp(np.abs(body.angle(p)), 2.45, 2.55)) + weave(p) * .6
    bands = []
    for i in range(3):
        y = .012 + i * .060
        def band(p, y=y, i=i):
            u = np.abs(body.angle(p)) * .14
            lip = .010 + .003 * i
            return plate(body.side(p), p, -.004, lip, outline(u, p[:, 1], [(-.05, y + .058), (.092, y + .058), (.112, y + .042), (.104, y + .008), (.048, y - .003), (.030, y - .014), (-.05, y - .014)]), .0035)
        def marks(p, y=y):
            u = np.abs(body.angle(p)) * .14
            return groove(np.abs(u - .046)) + groove(np.maximum(np.abs(p[:, 1] - y - .030) - .0012, np.abs(u - .076) - .013), .0012)
        bands.append(Solid(METAL, band, marks))
        def bone(p, y=y):
            u = (PI - np.abs(body.angle(p))) * .13
            return plate(body.side(p), p, -.004, .016, outline(u, p[:, 1], [(-.05, y + .050), (.030, y + .050), (.050, y + .034), (.040, y - .004), (-.05, y - .010)]), .004)
        bands.append(Solid(METAL, bone, lambda p: groove(np.abs(np.abs(p[:, 0]) - .022))))
    return (-.24, -.08, -.18), (.24, .27, .18), [Solid(SUIT, body, ribs)] + bands


def chest():
    body = Loft([(.115, .160, .112, .112), (.19, .180, .130, .124), (.28, .206, .150, .138), (.355, .218, .148, .140), (.405, .204, .124, .130), (.445, .150, .100, .112), (.480, .098, .086, .094), (.52, .076, .076, .080), (.585, .070, .072, .076)], 2.35)
    # The breastplate is cut from flat faces that meet in a keel down the middle.
    def breast_form(p):
        return facets(mirrored(p), [((.20, .52, -.83), (.09, .384, -.178)), ((.20, .02, -.98), (.09, .325, -.199)), ((.17, -.42, -.89), (.09, .262, -.192)),
            ((.74, .10, -.66), (.170, .325, -.150)), ((.62, -.48, -.62), (.150, .240, -.150)), ((.98, .16, -.10), (.226, .33, -.05))], .005)
    breast_line = both([(0, .398), (.036, .398), (.070, .428), (.128, .430), (.172, .410), (.206, .372), (.226, .318), (.214, .262), (.168, .232), (.100, .212), (.048, .186), (0, .186)])
    def across(p):
        return np.abs(body.angle(p)) * .17, p[:, 1]
    def breast(p):
        return cut(cut(breast_form(p), -.004 - body.side(p), .001), np.maximum(outline(*across(p), breast_line), p[:, 2] - .02), .0055)
    def breast_marks(p):
        u, v = across(p)
        return (groove(seam(u, v, [(.030, .180), (.052, .262), (.120, .286), (.240, .296)]), .0014, .0024)
            + groove(seam(u, v, [(.036, .400), (.052, .340), (.052, .262)]), .0014, .0024)
            + groove(seam(u, v, [(.110, .440), (.132, .392), (.230, .352)])) + bolts(u, v, [(.070, .405), (.186, .318), (.150, .252), (.076, .222)]))
    def breast_dark(p):
        u, v = across(p)
        return (outline(u, v, [(-.02, .5), (.036, .400), (.052, .340), (.052, .262), (.030, .180), (-.02, .10)]) < 0).astype(np.float32)
    def vents(p):
        q = mirrored(p)
        u, v = across(p)
        d = np.min([np.maximum(np.abs(v - .243 - i * .0125 - .10 * (u - .1)) - .0032, np.abs(u - .113 - i * .004) - .026) for i in range(3)], 0)
        return cut(cut(breast_form(p) - .0012, d, .001), p[:, 2], .001)
    def ribs(p):
        u, v = across(p)
        return plate(body.side(p), p, -.004, .010, outline(u, v, [(-.05, .24), (.235, .27), (.262, .235), (.205, .165), (.110, .148), (.060, .132), (-.05, .132)]), .004)
    def rib_marks(p):
        u, v = across(p)
        return groove(seam(u, v, [(.10, .14), (.135, .20), (.25, .215)])) + groove(np.abs(u - .055))
    # The collar hides the throat and closes the gap under the helmet.
    collar_form = Loft([(.395, .166, .146, .134), (.44, .126, .122, .118), (.52, .108, .110, .116)])
    def collar(p):
        a = np.abs(collar_form.angle(p))
        top = .478 + .034 * ramp(a, .35, 1.3)
        return cut(cut(collar_form.side(p), -collar_form.side(p) - .012, .003), np.maximum(p[:, 1] - top, .385 - p[:, 1]), .003)
    def collar_marks(p):
        a = np.abs(collar_form.angle(p))
        return groove(np.abs(a - .55) * .12) + groove(np.abs(p[:, 1] - .448) + .1 * (a < .55)) + groove(np.abs(a - 1.75) * .12)
    # Armour over the trapezius carries the line of the neck out to the shoulder.
    def trap(p):
        q = mirrored(p)
        d = box(q, (.130, .440, .006), (.060, .022, .098), .008, (0, 0, -.58), (.10, .26))
        return smax(d, -(np.linalg.norm(q - np.array([.262, .400, .010], np.float32), axis=1) - .088), .006)
    def trap_marks(p):
        return groove(np.abs(p[:, 2] + .034)) + groove(np.abs(p[:, 2] - .052))
    def trap_dark(p):
        return (np.abs(p[:, 2] - .009) < .043).astype(np.float32) * (np.abs(p[:, 0]) > .148)
    def behind(p):
        return (PI - np.abs(body.angle(p))) * .17, p[:, 1]
    def back_form(p):
        return facets(mirrored(p), [((.10, .40, .91), (.09, .392, .166)), ((.14, -.10, .98), (.09, .330, .184)), ((.10, -.40, .91), (.09, .240, .172)), ((.72, .04, .69), (.176, .33, .140)), ((.98, .16, .10), (.224, .33, .05))], .005)
    back_line = [(-.05, .428), (.110, .428), (.180, .404), (.218, .352), (.216, .282), (.150, .210), (.070, .170), (-.05, .170)]
    def back(p):
        return cut(cut(back_form(p), -.004 - body.side(p), .001), np.maximum(outline(*behind(p), back_line), -.01 - p[:, 2]), .005)
    def back_marks(p):
        u, v = behind(p)
        return groove(seam(u, v, [(.075, .16), (.110, .25), (.250, .30)]), .0014, .0024) + groove(seam(u, v, [(.095, .44), (.140, .37), (.24, .345)])) + bolts(u, v, [(.150, .400), (.180, .270)])
    # The power pack is one piece that tapers into the back, not a rucksack.
    def pack(p):
        d = box(p, (0, .306, .150), (.092, .112, .052), .016, (.05, 0, 0), (-.10, .30))
        return smax(d, .55 * p[:, 2] + .84 * (p[:, 1]) - .440, .006)
    def pack_marks(p):
        x, y = np.abs(p[:, 0]), p[:, 1]
        return groove(np.abs(x - .040), .0014, .0024) + groove(np.maximum(np.abs(np.abs((y - .305) / .016 - np.round((y - .305) / .016)) * .016) - .0020, np.maximum(x - .028, np.abs(y - .305) - .055)), .0016, .003) + groove(np.abs(y - .236) + .1 * (x < .04))
    def pack_shell(p):
        q = mirrored(p)
        d = box(q, (.070, .318, .168), (.028, .088, .046), .012, (.05, .10, 0), (-.05, .34))
        return smax(d, .55 * p[:, 2] + .84 * p[:, 1] - .448, .006)
    def pack_shell_marks(p):
        return groove(np.abs(p[:, 1] - .276)) + groove(np.abs(p[:, 1] - .362)) + bolts(np.abs(p[:, 0]), p[:, 1], [(.070, .262), (.070, .376)])
    def exhaust(p):
        q = mirrored(p)
        return smax(puck(q, (.052, .196, .166), .020, .018, 1, .003), -puck(q, (.052, .184, .166), .014, .016, 1, .001), .002)
    def lamps(p):
        q = mirrored(p)
        return np.minimum(box(q, (.070, .319, .2115), (.0035, .026, .006), .002, (.05, .10, 0)), box(q, (.182, .352, -.142), (.012, .0032, .012), .002, (0, .72, 0)))
    def throat(p):
        return .0030 * (.5 + .5 * np.cos(p[:, 1] * 2 * PI / .019)) * ramp(p[:, 1], .44, .46) + weave(p) * (1 - ramp(p[:, 1], .44, .46))
    return (-.28, .08, -.24), (.28, .60, .26), [
        Solid(SUIT, body, throat), Solid(PAINT, breast, breast_marks, breast_dark), Solid(RUBBER, vents), Solid(METAL, ribs, rib_marks),
        Solid(METAL, collar, collar_marks), Solid(PAINT, trap, trap_marks, trap_dark), Solid(PAINT, back, back_marks),
        Solid(METAL, pack, pack_marks), Solid(PAINT, pack_shell, pack_shell_marks), Solid(STEEL, exhaust), Solid(LIGHT, lamps)]


def helmet():
    skull = Loft([(.004, .050, .062, .058, 0, -.004), (.030, .076, .094, .086, 0, -.002), (.080, .098, .120, .116), (.135, .106, .126, .136), (.185, .104, .120, .138), (.225, .088, .098, .118), (.246, .066, .074, .094)], 2.4)
    def face(p):
        return np.abs(skull.angle(p)) * .115, p[:, 1]
    glass_line = [(-.05, .196), (.085, .196), (.150, .182), (.166, .164), (.146, .142), (.088, .122), (.040, .108), (.018, .098), (-.05, .098)]
    def grown(p, by):
        return outline(*face(p), glass_line) - by
    def bulge(p):
        """The lens is flatter and stands further out than the head behind it."""
        return .010 * hump(p[:, 1], .150, .045) * (1 - ramp(np.abs(skull.angle(p)), .5, 1.45))
    def glass(p):
        return cut(cut(skull.side(p) - .003 - bulge(p), -skull.side(p) - .004, .001), grown(p, .002), .001)
    def gasket(p):
        return cut(cut(skull.side(p) - .0075 - bulge(p), -skull.side(p) - .004, .001), np.maximum(grown(p, .007), -grown(p, -.0005)), .002)
    def shell_form(p):
        """Drawn over the skull with flat faces, and a brow that shades the lens and runs back into the temples."""
        q = mirrored(p)
        a, y = np.abs(skull.angle(p)), p[:, 1]
        crest = .0055 * (1 - ramp(q[:, 0], .024, .030)) * ramp(y, .19, .23)
        nape = .010 * ramp(a, 2.0, 2.5) * hump(y, .060, .035)
        brow = .0055 * (1 - ramp(a, .8, 1.5)) * hump(y, .205, .016)
        d = facets(q, [((0, 1, -.06), (0, .264, 0)), ((.62, .78, 0), (.082, .240, 0)), ((.98, .16, -.10), (.118, .160, 0)), ((.10, .66, -.75), (.03, .240, -.106)),
            ((.12, .16, -.98), (.03, .205, -.139)), ((.62, .10, -.78), (.090, .190, -.112)), ((.08, .55, .84), (.03, .225, .128)), ((.10, -.05, 1), (.03, .150, .152)),
            ((.66, .10, .75), (.088, .170, .108)), ((.90, -.42, -.10), (.112, .070, 0)), ((.40, -.45, -.80), (.060, .060, -.118)), ((.10, -.40, .91), (.03, .060, .140))], .005)
        return smax(d - crest - brow, skull.side(p) - .021 - nape - brow, .004) - .4 * nape
    def shell(p):
        jaw = outline(*face(p), [(-.05, .115), (.030, .100), (.052, .104), (.060, .060), (.050, -.02), (-.05, -.02)])
        rim = .022 - p[:, 1] - .02 * ramp(np.abs(skull.angle(p)), 1.4, 2.4)
        return cut(cut(cut(shell_form(p), rim, .005), -grown(p, .0065), .005), -jaw, .003)
    def shell_marks(p):
        u, v = face(p)
        x = np.abs(p[:, 0])
        a = np.abs(skull.angle(p))
        return (groove(seam(u, v, [(.166, .166), (.215, .190), (.36, .196)]), .0013, .0024) + groove(seam(u, v, [(.110, .200), (.128, .236), (.30, .240)]))
            + groove(seam(u, v, [(.150, .140), (.170, .086), (.168, 0)]), .0013, .0024) + groove(np.abs(x - .036) + (v < .215))
            + groove(seam(u, v, [(.24, .10), (.36, .10)])) + bolts(u, v, [(.118, .088), (.112, .052), (.140, .206)], .0030))
    def shell_dark(p):
        u, v = face(p)
        side = outline(u, v, [(.166, .166), (.215, .190), (.36, .196), (.36, .10), (.168, .092)]) < 0
        return side.astype(np.float32)
    # A muzzle with an intake on each side of it.
    def jaw(p):
        d = box(p, (0, .062, -.100), (.041, .044, .044), .010, (-.16, 0, 0), (-.16, .10))
        q = mirrored(p)
        d = smax(d, .80 * q[:, 0] + .60 * (-q[:, 2]) - .1155, .006)
        return smax(d, grown(p, 0) * -1 + .003, .004)
    def jaw_marks(p):
        x, y = np.abs(p[:, 0]), p[:, 1]
        slot = np.min([np.maximum(np.abs(y - .046 - i * .012) - .0021, x - .015) for i in range(3)], 0)
        return groove(slot, .0014, .0035) + groove(np.abs(x - .022))
    def intake(p):
        q = mirrored(p)
        return box(q, (.066, .062, -.098), (.017, .012, .012), .004, (0, .78, .25))
    def ear(p):
        q = mirrored(p)
        d = puck(q, (.113, .128, .020), .032, .013, 0, .005)
        return np.minimum(d, box(q, (.112, .092, .012), (.010, .034, .013), .004, (.22, 0, 0)))
    def ear_marks(p):
        r = np.hypot(p[:, 1] - .128, p[:, 2] - .020)
        return groove(np.abs(r - .021), .0014, .0024) + groove(np.maximum(np.abs(p[:, 1] - .128) - .002, r - .014), .0014, .002)
    def lamps(p):
        q = mirrored(p)
        return np.minimum(box(q, (.1215, .084, .010), (.0035, .012, .0032), .0015, (.22, 0, 0)), box(p, (0, .120, .1545), (.020, .0026, .004), .0015))
    return (-.17, -.02, -.19), (.17, .30, .19), [
        Solid(SUIT, lambda p: skull(p) - .001), Solid(VISOR, glass), Solid(RUBBER, gasket), Solid(PAINT, shell, shell_marks, shell_dark, .8),
        Solid(METAL, jaw, jaw_marks, None, .8), Solid(RUBBER, intake, lambda p: groove(np.abs(np.abs(p[:, 1] - .062) - .004), .0012, .003)),
        Solid(METAL, ear, ear_marks), Solid(LIGHT, lamps)]


def shoulder():
    cup = lambda p: ball(p, (-.004, -.012, 0), (.078, .082, .078))
    # Flat faces again: outer, upper and two swept toward the front and back.
    def form(p):
        q = p.copy()
        q[:, 2] = np.abs(q[:, 2])
        return facets(q, [((.98, -.14, .06), (.100, -.030, 0)), ((.70, .71, .06), (.066, .054, 0)), ((.10, .99, .05), (.01, .078, 0)), ((.74, -.02, .67), (.076, -.030, .066)),
            ((.46, .62, .64), (.046, .040, .066)), ((.02, .06, 1), (0, -.03, .098))], .005)
    def around(p):
        return np.arctan2(p[:, 2], p[:, 0] + .03) * .105, p[:, 1]
    main_line = [(-.165, .11), (.165, .11), (.150, .010), (.122, -.052), (.060, -.078), (-.060, -.078), (-.122, -.052), (-.150, .010)]
    def cap(p):
        d = outline(*around(p), main_line)
        # A rolled rim along the bottom edge.
        rim = .0045 * hump(d, -.004, .008)
        return cut(cut(form(p) - rim, -form(p) - .017, .001), np.maximum(d, -.052 - p[:, 0] + .25 * p[:, 1]), .005)
    def cap_marks(p):
        u, v = around(p)
        return groove(seam(u, v, [(-.140, -.012), (-.058, -.046), (.058, -.046), (.140, -.012)]), .0013, .0024) + groove(np.abs(np.abs(p[:, 2]) - .047) + (p[:, 1] < -.040)) + bolts(u, v, [(-.088, -.046), (.088, -.046)])
    def cap_dark(p):
        u, v = around(p)
        return (outline(u, v, [(-.2, -.012), (-.140, -.012), (-.058, -.046), (.058, -.046), (.140, -.012), (.2, -.012), (.2, -.2), (-.2, -.2)]) < 0).astype(np.float32)
    def skirt(p):
        u, v = around(p)
        return cut(cut(form(p) + .008, -form(p) - .020, .001), outline(u, v, [(-.128, -.02), (.128, -.02), (.112, -.088), (.055, -.118), (-.055, -.118), (-.112, -.088)]), .004)
    def lamp(p):
        return box(p, (.1005, -.020, 0), (.004, .0030, .018), .0015)
    return (-.14, -.17, -.15), (.15, .12, .15), [
        Solid(SUIT, cup, weave), Solid(PAINT, cap, cap_marks, cap_dark), Solid(METAL, skirt, lambda p: groove(np.abs(p[:, 1] + .094))), Solid(LIGHT, lamp)]


def upper_arm():
    body = Loft([(-.335, .048, .050, .052), (-.295, .053, .054, .056), (-.24, .055, .058, .058), (-.16, .064, .068, .066), (-.08, .068, .070, .070), (0, .066, .068, .068), (.05, .040, .040, .040)])
    suit = lambda p: body(p, .030)
    def around(p):
        return (body.angle(p) - PI / 2) * .068, p[:, 1]
    form = Loft([(-.25, .062, .066, .064), (-.165, .076, .081, .078), (-.09, .078, .082, .080)], faces=[PI / 2 + a for a in (0, .8, -.8, 1.6, -1.6, 2.5, -2.5)])
    line = [(-.105, -.110), (.105, -.110), (.112, -.190), (.070, -.232), (-.070, -.232), (-.112, -.190)]
    def guard(p):
        return cut(cut(form.side(p), -.003 - body.side(p), .001), outline(*around(p), line))
    def marks(p):
        u, v = around(p)
        return groove(np.abs(outline(u, v, line) + .012)) + groove(np.abs(u) + (v > -.150))
    def strap(p):
        return cut(cut(body.side(p) - .007, -body.side(p) - .003, .001), np.abs(p[:, 1] + .246) - .008, .002)
    return (-.11, -.35, -.11), (.12, .07, .11), [Solid(SUIT, suit, weave), Solid(PAINT, guard, marks), Solid(RUBBER, strap)]


def forearm():
    body = Loft([(-.262, .033, .036, .036), (-.20, .042, .046, .046), (-.10, .056, .059, .060), (-.04, .058, .060, .064), (.0, .053, .054, .062), (.045, .040, .040, .046)])
    form = Loft([(-.25, .040, .043, .043), (-.20, .047, .051, .050), (-.11, .063, .066, .064), (-.05, .066, .068, .066), (-.02, .066, .068, .066)], faces=[PI / 2 + a for a in (0, .75, -.75, 1.5, -1.5, 2.3, -2.3, 3.1)])
    def around(p):
        return ((form.angle(p) + PI / 2) % (2 * PI) - PI) * .058, p[:, 1]
    # All the way round, higher on the outside.
    line = [(-.5, -.082), (-.120, -.074), (-.060, -.048), (.060, -.048), (.120, -.074), (.5, -.082), (.5, -.212), (-.5, -.212)]
    def gauntlet(p):
        u, v = around(p)
        rim = .004 * hump(outline(u, v, line), -.003, .008) * (v > -.12)
        return plate(form.side(p) - rim, p, -.004, .009, outline(u, v, line))
    def marks(p):
        u, v = around(p)
        return groove(seam(u, v, [(-.15, -.176), (-.05, -.176), (.0, -.160), (.05, -.176), (.15, -.176)]), .0013, .0022) + groove(np.abs(np.abs(u) - .125)) + bolts(u, v, [(-.092, -.090), (.092, -.100)])
    def dark(p):
        return (np.abs(around(p)[0]) > .125).astype(np.float32)
    def spine(p):
        u, v = around(p)
        return plate(form.side(p), p, .004, .017, outline(u, v, [(-.018, -.070), (.018, -.070), (.026, -.090), (.022, -.150), (.010, -.164), (-.010, -.164), (-.022, -.150), (-.026, -.090)]), .004)
    def spine_marks(p):
        u, v = around(p)
        return groove(np.min([np.maximum(np.abs(v + .124 + i * .010) - .0018, np.abs(u) - .012) for i in range(3)], 0), .0012, .0025)
    def elbow(p):
        d = ball(p, (0, -.002, .012), (.058, .066, .064), 2.3)
        return cut(d - .007, np.maximum(-.004 - p[:, 2], np.abs(p[:, 1]) + .35 * np.abs(p[:, 0]) - .056), .006)
    def cuff(p):
        return cut(cut(form.side(p) - .006, -form.side(p) - .006, .001), np.abs(p[:, 1] + .228) - .009, .0025)
    def lamp(p):
        return box(p, (.0835, -.096, 0), (.0035, .011, .0045), .0015)
    return (-.11, -.28, -.11), (.12, .07, .11), [Solid(SUIT, body, weave), Solid(PAINT, gauntlet, marks, dark), Solid(METAL, spine, spine_marks),
        Solid(METAL, elbow, lambda p: groove(np.abs(p[:, 0]))), Solid(METAL, cuff), Solid(LIGHT, lamp)]


def thigh():
    body = Loft([(-.475, .050, .052, .054), (-.445, .056, .060, .062), (-.36, .062, .068, .068), (-.25, .075, .084, .082), (-.13, .086, .096, .098), (-.05, .078, .080, .094), (.030, .052, .052, .066)])
    form = Loft([(-.40, .066, .076, .070), (-.33, .072, .084, .078), (-.22, .086, .100, .090), (-.12, .096, .108, .102), (-.05, .096, .104, .104)], faces=[.42 + a for a in (-.35, .45, 1.15, 1.9, 2.7, -2.75, -1.9, -1.1)])
    def around(p):
        return (form.angle(p) - .42) * .09, p[:, 1]
    line = [(-.080, -.062), (.010, -.042), (.108, -.060), (.142, -.110), (.128, -.235), (.084, -.318), (.030, -.352), (-.052, -.352), (-.098, -.300), (-.112, -.200), (-.108, -.112)]
    def cuisse(p):
        u, v = around(p)
        rim = .0035 * hump(outline(u, v, line), -.003, .007)
        return plate(form.side(p) - rim, p, -.004, .010, outline(u, v, line), .0045)
    def marks(p):
        u, v = around(p)
        return (groove(seam(u, v, [(-.120, -.150), (-.060, -.180), (-.045, -.300), (-.060, -.360)]), .0014, .0024) + groove(seam(u, v, [(.150, -.150), (.050, -.180), (.040, -.290), (.056, -.360)]), .0014, .0024)
            + groove(seam(u, v, [(-.045, -.270), (.041, -.270)])) + bolts(u, v, [(-.080, -.118), (.110, -.112), (-.066, -.310), (.076, -.300)]))
    def dark(p):
        u, v = around(p)
        return (outline(u, v, [(.150, -.150), (.050, -.180), (.040, -.290), (.056, -.360), (.2, -.36), (.2, -.15)]) < 0).astype(np.float32)
    def ham(p):
        a = form.angle(p)
        u = ((a - PI + .20) + PI) % (2 * PI) - PI
        return plate(form.side(p), p, -.006, .006, outline(u * .09, p[:, 1], [(-.070, -.110), (.070, -.110), (.080, -.170), (.066, -.290), (.030, -.322), (-.030, -.322), (-.066, -.290), (-.080, -.170)]))
    def strap(p):
        return cut(cut(body.side(p) - .008, -body.side(p) - .003, .001), np.abs(p[:, 1] + .372) - .010, .002)
    return (-.14, -.49, -.15), (.15, .06, .15), [Solid(SUIT, body, weave), Solid(PAINT, cuisse, marks, dark), Solid(METAL, ham, lambda p: groove(np.abs(p[:, 1] + .215))), Solid(RUBBER, strap)]


def knee():
    form = Loft([(-.085, .050, .076, .06), (-.045, .063, .092, .06), (0, .068, .100, .06), (.045, .064, .094, .06), (.080, .052, .080, .06)], faces=[0, .72, -.72, 1.45, -1.45, 2.4, -2.4])
    def around(p):
        return np.abs(form.angle(p)) * .08, p[:, 1]
    def guard(p):
        return plate(form.side(p), p, -.010, .006, outline(*around(p), [(-.05, .074), (.036, .074), (.074, .046), (.104, .012), (.098, -.030), (.054, -.066), (.026, -.082), (-.05, -.082)]), .005)
    def boss(p):
        d = .003 * hump(p[:, 1], .006, .045)
        return plate(form.side(p) - d, p, 0, .0095, outline(*around(p), [(-.05, .050), (.026, .050), (.050, .026), (.046, -.012), (.022, -.050), (-.05, -.050)]), .005)
    def boss_marks(p):
        u, v = around(p)
        return groove(np.min([np.maximum(np.abs(v + .012 + i * .011) - .0018, u - .015) for i in range(2)], 0), .0012, .0025)
    return (-.11, -.10, -.14), (.11, .10, .08), [Solid(PAINT, guard, lambda p: groove(np.abs(around(p)[0] - .072))), Solid(METAL, boss, boss_marks)]


def shin():
    body = Loft([(-.425, .040, .044, .044), (-.35, .041, .046, .048), (-.25, .050, .054, .064), (-.14, .060, .062, .082), (-.06, .058, .060, .074), (0, .056, .060, .064), (.045, .044, .048, .050)])
    form = Loft([(-.36, .052, .064, .058), (-.30, .055, .070, .064), (-.20, .066, .084, .082), (-.12, .073, .092, .092), (-.05, .071, .090, .086)], faces=[.38, -.38, 1.15, -1.15, 1.9, -1.9, 2.7, -2.7])
    def around(p):
        return form.angle(p) * .072, p[:, 1]
    line = [(0, -.062), (.040, -.066), (.090, -.100), (.124, -.120), (.120, -.215), (.098, -.310), (.066, -.345), (.030, -.345), (0, -.330)]
    line = line + [(-u, v) for u, v in reversed(line[1:-1])]
    def greave(p):
        u, v = around(p)
        rim = .003 * hump(outline(u, v, line), -.003, .007)
        return plate(form.side(p) - rim, p, -.004, .010, outline(u, v, line), .0045)
    def marks(p):
        u, v = around(p)
        return groove(seam(np.abs(u), v, [(.034, -.05), (.040, -.19), (.026, -.29), (.040, -.36)]), .0014, .0024) + groove(seam(np.abs(u), v, [(.040, -.19), (.130, -.165)])) + bolts(np.abs(u), v, [(.078, -.125), (.082, -.290)])
    def dark(p):
        u, v = around(p)
        return (outline(np.abs(u), v, [(.040, -.19), (.130, -.165), (.14, -.36), (.040, -.36), (.026, -.29)]) < 0).astype(np.float32)
    def calf(p):
        u = (PI - np.abs(form.angle(p))) * .072
        return plate(form.side(p), p, -.005, .007, outline(u, p[:, 1], [(-.05, -.096), (.050, -.096), (.076, -.130), (.066, -.230), (.040, -.290), (-.05, -.300)]))
    def calf_marks(p):
        x, y = np.abs(p[:, 0]), p[:, 1]
        return groove(np.min([np.maximum(np.abs(y + .130 + i * .013) - .002, x - .020) for i in range(3)], 0), .0013, .003) + groove(np.abs(x - .030))
    def strap(p):
        return cut(cut(body.side(p) - .008, -body.side(p) - .003, .001), np.abs(p[:, 1] + .362) - .010, .002)
    def lamp(p):
        return box(p, (.0835, -.150, .004), (.003, .013, .004), .0015)
    return (-.12, -.44, -.14), (.13, .06, .13), [Solid(SUIT, body, weave), Solid(PAINT, greave, marks, dark), Solid(METAL, calf, calf_marks), Solid(RUBBER, strap), Solid(LIGHT, lamp)]


def tread(p):
    z = p[:, 2]
    return .003 * ramp(np.abs(((z / .022) % 1) - .5), .30, .38) * (p[:, 1] < -.074)

def boot():
    upper = Loft([(-.080, .050, .116, .090), (-.045, .050, .112, .086), (-.005, .049, .086, .072), (.045, .047, .060, .058), (.095, .048, .055, .056), (.110, .046, .053, .054)], 2.5)
    def sole(p):
        d = np.maximum(outline(p[:, 0], p[:, 2], [(-.050, -.113), (.054, -.113), (.056, -.02), (.046, .060), (.032, .094), (-.032, .094), (-.046, .060), (-.052, -.02)]) - .003, np.abs(p[:, 1] + .081) - .011)
        return smax(d, d - .003, .004)
    def instep(p):
        u = np.abs(upper.angle(p)) * .07
        return plate(upper.side(p), p, -.004, .010, outline(u, p[:, 1], [(-.05, .078), (.040, .078), (.076, .050), (.072, -.008), (.110, -.048), (.105, -.064), (-.05, -.064)]))
    def instep_marks(p):
        u = np.abs(upper.angle(p)) * .07
        return groove(seam(u, p[:, 1], [(-.01, .018), (.090, .030)]), .0014, .0024) + groove(seam(u, p[:, 1], [(-.01, -.028), (.12, -.022)]), .0014, .0024)
    def instep_dark(p):
        return (p[:, 1] < -.026).astype(np.float32)
    def heel(p):
        u = (PI - np.abs(upper.angle(p))) * .07
        return plate(upper.side(p), p, -.004, .008, outline(u, p[:, 1], [(-.05, .034), (.026, .034), (.066, -.006), (.104, -.036), (.104, -.066), (-.05, -.066)]))
    return (-.08, -.10, -.14), (.08, .13, .12), [Solid(RUBBER, upper, lambda p: weave(p) * 1.4 * ramp(p[:, 1], .0, .02)), Solid(RUBBER, sole, tread), Solid(PAINT, instep, instep_marks, instep_dark),
        Solid(METAL, heel, lambda p: groove(np.abs(p[:, 1] + .036)))]

def toe():
    # The pivot is the ball of the foot, 22 mm off the floor.
    def sole(p):
        d = np.maximum(outline(p[:, 0], p[:, 2], [(-.050, .012), (.054, .012), (.054, -.040), (.044, -.078), (.022, -.102), (-.022, -.102), (-.042, -.078), (-.050, -.040)]) - .003, np.abs(p[:, 1] + .011) - .011)
        return smax(d, d - .003, .004)
    form = lambda p: facets(mirrored(p), [((.98, .16, 0), (.055, .010, -.03)), ((.70, .70, 0), (.046, .030, -.03)), ((0, .95, -.30), (0, .038, -.030)), ((0, .62, -.78), (0, .020, -.082)), ((.72, .10, -.68), (.042, .010, -.080)), ((0, .10, -1), (0, 0, -.103)), ((.55, .60, -.58), (.036, .022, -.070))], .005)
    def cap(p):
        return cut(form(p), np.maximum(-.002 - p[:, 1], p[:, 2] - .014), .004)
    def cap_marks(p):
        return groove(np.abs(p[:, 2] + .040 + .3 * np.abs(p[:, 0])), .0014, .0024)
    return (-.08, -.04, -.13), (.08, .06, .04), [Solid(RUBBER, sole, lambda p: tread(p + np.array([0, -.07, 0], np.float32))), Solid(METAL, cap, cap_marks)]


PARTS = {"pelvis": pelvis, "waist": waist, "chest": chest, "helmet": helmet, "shoulder": shoulder, "upper_arm": upper_arm,
    "forearm": forearm, "thigh": thigh, "knee": knee, "shin": shin, "boot": boot, "toe": toe}

if __name__ == "__main__":
    build(PARTS, Path(__file__).resolve().parent.parent / "player" / "body", "soldier")
