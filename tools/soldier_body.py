"""Fits the Unvanquished battlesuit to the joints in player/soldier.gd and writes player/body/.

    git clone --depth 1 https://github.com/UnvanquishedAssets/res-players_src.dpkdir <folder>
    python tools/soldier_body.py <folder>

Needs numpy and Pillow. The suit is CC BY-SA 3.0, and so are the files this writes: see player/body/CREDITS.md.

Every vertex keeps the artist's weights, but the bones become the game's own joints. A bone's bind matrix takes the
suit from its original pose into that joint's space, stretching each limb to the length the game's soldier uses, so
soldier.gd can place the bones directly and nothing slides off a gun or the floor.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "player" / "body"
# From player/soldier.gd.
THIGH, SHIN, BICEP, FOREARM = .445, .405, .295, .253
HIP, SHOULDER = .122, np.array([.236, .404, .018])
CHEST_DROP = .104  # impact_pivot
HEAD = np.array([0, .493, .004])
SOLE = .092
TOE = np.array([0, -.070, -.112])

GIRTH = .74  # thickness of the limbs
CHEST = np.array([.85, .675, .76])
HEAD_SCALE, HEAD_LIFT = .82, np.array([0, .022, -.004])
HAND_SCALE = .60
WAISTLINE = 1.37  # metres up the original suit: the part below is what players see of themselves


def read(path):
    """Joints as [name, parent, pose] and one mesh, from an Inter-Quake text export. Z is up and +X is forward."""
    joints, poses, mesh, faces = [], [], {"vp": [], "vn": [], "vt": [], "vb": []}, []
    for line in path.open():
        word = line.split()
        if not word:
            continue
        if word[0] == "animation":
            break
        if word[0] == "joint":
            joints.append((line.split('"')[1], int(word[-1])))
        elif word[0] == "pq" and len(poses) < len(joints):
            poses.append([float(x) for x in word[1:8]])
        elif word[0] in ("vp", "vn", "vt"):
            mesh[word[0]].append([float(x) for x in word[1:]])
        elif word[0] == "vb":
            mesh["vb"].append([(int(word[i]), float(word[i + 1])) for i in range(1, len(word) - 1, 2)])
        elif word[0] == "fm":
            faces.append([int(x) for x in word[1:4]])
    spots = {}
    frames = []
    for (name, parent), (*at, x, y, z, w) in zip(joints, poses):
        x, y, z, w = np.array([x, y, z, w]) / np.linalg.norm([x, y, z, w])
        local = np.eye(4)
        local[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
        local[:3, 3] = at
        frames.append(local if parent < 0 else frames[parent] @ local)
        spots[name] = TURN @ frames[-1][:3, 3]
    return [name for name, _ in joints], spots, mesh, np.array(faces, np.uint32)


# Their +X forward, Z up to Godot's -Z forward, Y up. The right hand ends up at +X.
TURN = np.array([[0, -1, 0], [0, 0, 1], [-1, 0, 0]], float)


def unit(v):
    return v / np.linalg.norm(v)


def affine(linear, start, end=np.zeros(3)):
    """Applies `linear` around `start`, then moves it to `end`."""
    m = np.eye(4)
    m[:3, :3] = linear
    m[:3, 3] = end - linear @ start
    return m


def segment(start, end, hinge, length):
    """Limb from `start` to `end` in the frame soldier.gd gives it: origin at the start, -Y along it, X the hinge."""
    y = unit(start - end)
    x = unit(hinge - y * hinge.dot(y))
    axes = np.array([x, y, np.cross(x, y)])
    return affine(np.diag([GIRTH, length / np.linalg.norm(end - start), GIRTH]) @ axes, start)


def spin(axis, degrees):
    axis, a = unit(axis), np.radians(degrees)
    k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


# Degrees each finger joint closes. The right hand holds a pistol grip with a finger on the trigger, the left a foregrip.
CURL = {"R": {"index": (28, 38, 22), "middle": (62, 62, 40), "ring": (66, 64, 40), "pinky": (70, 64, 40), "thumb": (6, 16, 20)},
        "L": {"index": (32, 40, 28), "middle": (34, 42, 30), "ring": (36, 42, 30), "pinky": (38, 42, 30), "thumb": (4, 10, 12)}}


def hand(spots, s, binds):
    wrist = spots["hand." + s]
    ahead = unit(spots["finger_middle.01." + s] - wrist)
    up = spots["finger_index.01." + s] - spots["finger_pinky.01." + s]
    up = unit(up - ahead * up.dot(ahead))
    if s == "R":
        goal_ahead, goal_up = np.array([.10, 0, -1]), np.array([0, 1, 0])
    else:
        goal_ahead, goal_up = np.array([.80, .05, -.60]), np.array([-.60, 0, -.80])
    goal_ahead = unit(goal_ahead)
    goal_up = unit(goal_up - goal_ahead * goal_up.dot(goal_ahead))
    theirs = np.array([ahead, up, np.cross(ahead, up)])
    ours = np.array([goal_ahead, goal_up, np.cross(goal_ahead, goal_up)])
    base = affine(ours.T @ theirs * HAND_SCALE, wrist)
    binds["hand." + s] = ("hand." + s, base)
    # Fingers close around the line across the knuckles, toward the palm.
    toward = 1 if s == "R" else -1
    for finger, bends in CURL[s].items():
        axis = up
        if finger == "thumb":
            reach = unit(spots["thumb.03." + s] - spots["thumb.01." + s])
            axis = np.cross(reach, np.cross(ahead, up) * -toward)
            axis *= toward
        moved = base
        for i, bend in enumerate(bends):
            joint = "%s.0%d.%s" % ("thumb" if finger == "thumb" else "finger_" + finger, i + 1, s)
            moved = moved @ affine(spin(axis, bend * toward), spots[joint], spots[joint])
            binds[joint] = ("hand." + s, moved)


def fit(spots):
    """Their bone to (our joint, matrix from the suit's pose into that joint's space)."""
    binds = {}
    socket = (spots["thigh.L"] + spots["thigh.R"]) * .5
    across = HIP / abs(spots["thigh.R"][0] - socket[0])
    binds["hips"] = ("hips", affine(np.diag([across, CHEST[1], CHEST[2]]), socket))
    chest = affine(np.diag(CHEST), socket, np.array([0, -CHEST_DROP, 0]))
    binds["spine"] = ("waist", chest)
    for name in ("ribs", "neck", "tag_gear", "shoulder.L", "shoulder.R"):
        binds[name] = ("spine", chest)
    skull = affine(np.eye(3) * HEAD_SCALE, spots["head"], HEAD_LIFT)
    for name in ("neckcontol", "head", "tag_head", "jaw"):
        binds[name] = ("head", skull)
    for s in "LR":
        hip, knee, ankle, toe = (spots[n + s] for n in ("thigh.", "shin.", "ankle.", "toe."))
        right = np.array([1.0, 0, 0])
        binds["thigh." + s] = ("thigh." + s, segment(hip, knee, right, THIGH))
        binds["shin." + s] = ("shin." + s, segment(knee, ankle, right, SHIN))
        # Boots stand flat: the sole goes to the ground and the ball of the foot over the toe joint.
        ball = toe - ankle
        yaw = np.arctan2(ball[0], -ball[2])
        flat = spin(np.array([0, 1.0, 0]), np.degrees(yaw))
        scale = np.diag([GIRTH, SOLE / ankle[1], TOE[2] / (flat @ ball)[2]])
        foot = affine(scale @ flat, ankle)
        for name in ("ankle.", "foot."):
            binds[name + s] = ("foot." + s, foot)
        binds["toe." + s] = ("toe." + s, affine(np.eye(3), TOE) @ foot)
        shoulder, elbow, wrist = (spots[n + s] for n in ("upper_arm.", "forearm.", "hand."))
        axis = unit(wrist - shoulder)
        bend = elbow - shoulder
        bend = unit(bend - axis * bend.dot(axis))
        hinge = np.cross(bend, axis)
        binds["upper_arm." + s] = ("upper_arm." + s, segment(shoulder, elbow, hinge, BICEP))
        binds["forearm." + s] = ("forearm." + s, segment(elbow, wrist, hinge, FOREARM))
        hand(spots, s, binds)
        for finger in ("index", "middle", "ring", "pinky"):
            binds["palm_%s.%s" % (finger, s)] = binds["hand." + s]
    return binds


def rest():
    """Where each joint is in the exported file, standing straight. The game overwrites this every frame."""
    at = {"hips": np.array([0, THIGH + SHIN + SOLE, 0])}
    at["waist"] = at["spine"] = at["hips"] + [0, CHEST_DROP, 0]
    at["head"] = at["spine"] + HEAD
    for s, side in (("L", -1), ("R", 1)):
        at["thigh." + s] = at["hips"] + [side * HIP, 0, 0]
        at["shin." + s] = at["thigh." + s] - [0, THIGH, 0]
        at["foot." + s] = at["shin." + s] - [0, SHIN, 0]
        at["toe." + s] = at["foot." + s] + TOE
        at["upper_arm." + s] = at["spine"] + SHOULDER * [side, 1, 1]
        at["forearm." + s] = at["upper_arm." + s] - [0, BICEP, 0]
        at["hand." + s] = at["forearm." + s] - [0, FOREARM, 0]
    return at


class Glb:
    def __init__(self):
        self.data, self.views, self.accessors = b"", [], []

    def add(self, array, kind, bounds=False):
        blob = array.tobytes()
        self.views.append({"buffer": 0, "byteOffset": len(self.data), "byteLength": len(blob)})
        self.data += blob + b"\0" * (-len(blob) % 4)
        code = {"float32": 5126, "uint16": 5123, "uint32": 5125}[array.dtype.name]
        entry = {"bufferView": len(self.views) - 1, "componentType": code, "count": len(array), "type": kind}
        if bounds:
            entry.update(min=array.min(0).tolist(), max=array.max(0).tolist())
        self.accessors.append(entry)
        return len(self.accessors) - 1

    def save(self, path, document):
        document.update(asset={"version": "2.0", "copyright": "Unvanquished team, CC BY-SA 3.0"}, bufferViews=self.views,
                        accessors=self.accessors, buffers=[{"byteLength": len(self.data)}])
        text = json.dumps(document).encode()
        text += b" " * (-len(text) % 4)
        path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(self.data)) + struct.pack("<I4s", len(text), b"JSON")
                         + text + struct.pack("<I4s", len(self.data), b"BIN\0") + self.data)


def seam(ours, theirs, points):
    """Edges of `ours` that touch `theirs`. Texture seams split vertices, so edges are matched by where they are."""
    _, spot = np.unique(points.round(5), axis=0, return_inverse=True)
    spot = spot.reshape(-1)
    edges = lambda part: np.concatenate([part[:, [0, 1]], part[:, [1, 2]], part[:, [2, 0]]])
    beyond = {tuple(sorted(spot[edge])) for edge in edges(theirs)}
    return np.array([edge for edge in edges(ours) if tuple(sorted(spot[edge])) in beyond])


def body(source):
    names, spots, mesh, faces = read(source / "human_bsuit.iqe")
    binds = fit(spots)
    # Bones that share a joint and a matrix become one.
    bones, slot = [], {}
    for name, (joint, matrix) in binds.items():
        for i, (other, theirs) in enumerate(bones):
            if other == joint and np.allclose(theirs, matrix):
                slot[name] = i
                break
        else:
            slot[name] = len(bones)
            bones.append((joint, matrix))
    points = np.array(mesh["vp"]) @ TURN.T
    normals = np.array(mesh["vn"]) @ TURN.T
    weights = np.zeros((len(points), len(bones)))
    for i, pairs in enumerate(mesh["vb"]):
        for bone, weight in pairs:
            weights[i, slot[names[bone]]] += weight
    order = np.argsort(-weights, axis=1)[:, :4]
    best = np.take_along_axis(weights, order, 1)
    best /= best.sum(1, keepdims=True)
    # Godot winds triangles after the glTF standard: counter-clockwise from outside.
    a, b, c = (points[faces[:, i]] for i in range(3))
    if (np.cross(b - a, c - a) * normals[faces[:, 0]]).sum() < 0:
        faces = faces[:, ::-1]
    arm = [i for i, (joint, _) in enumerate(bones) if joint.split(".")[0] in ("upper_arm", "forearm", "hand")]
    legs = (points[:, 1][faces].max(1) < WAISTLINE) & (weights[:, arm].sum(1)[faces].mean(1) < .5)
    spread = np.array(mesh["vt"])
    # Close the waist with a lid of under-suit, or players would look down into hollow armour.
    rim = seam(faces[legs], faces[~legs], points)
    around = np.unique(rim)
    first = len(points)
    middle = points[around].mean(0)
    points = np.concatenate([points, points[around], [middle]])
    normals = np.concatenate([normals, np.tile([0, 1.0, 0], (len(around) + 1, 1))])
    spread = np.concatenate([spread, np.tile([.352, .155], (len(around) + 1, 1))])
    heart = around[np.argmin(np.linalg.norm(points[around] - middle, axis=1))]
    order = np.concatenate([order, order[around], order[[heart]]])
    best = np.concatenate([best, best[around], best[[heart]]])
    ends = first + np.searchsorted(around, rim)
    cover = np.column_stack([ends[:, 0], ends[:, 1], np.full(len(ends), len(points) - 1)])
    turned = np.cross(points[cover[:, 1]] - points[cover[:, 0]], points[cover[:, 2]] - points[cover[:, 0]])[:, 1] < 0
    cover[turned] = cover[turned][:, ::-1]
    glb = Glb()
    meshes = []
    # Players see their own legs, so those are a mesh of their own.
    for name, part in (("Lower", np.concatenate([faces[legs], cover])), ("Upper", faces[~legs])):
        used, index = np.unique(part, return_inverse=True)
        meshes.append({"name": name, "primitives": [{"indices": glb.add(index.reshape(-1).astype(np.uint32), "SCALAR"), "attributes": {
            "POSITION": glb.add(points[used].astype(np.float32), "VEC3", True),
            "NORMAL": glb.add(normals[used].astype(np.float32), "VEC3"),
            "TEXCOORD_0": glb.add(spread[used][:, :2].astype(np.float32), "VEC2"),
            "JOINTS_0": glb.add(order[used].astype(np.uint16), "VEC4"),
            "WEIGHTS_0": glb.add(best[used].astype(np.float32), "VEC4")}}]})
    # Bones are named after the joint that drives them; fingers add a number.
    at = rest()
    nodes = [{"name": m["name"], "mesh": i, "skin": 0} for i, m in enumerate(meshes)]
    count = {}
    for joint, _ in bones:
        count[joint] = count.get(joint, -1) + 1
        nodes.append({"name": joint.replace(".", "_") + ("-%d" % count[joint] if count[joint] else ""), "translation": at[joint].tolist()})
    inverse = glb.add(np.array([m.T.reshape(-1) for _, m in bones], np.float32), "MAT4")
    joints = list(range(2, len(nodes)))
    glb.save(OUT / "soldier.glb", {"scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
                                   "skins": [{"joints": joints, "inverseBindMatrices": inverse}]})
    print("%d triangles, %d bones" % (len(faces), len(bones)))


def textures(source):
    paint = Image.open(source / "bsuit.png").convert("RGB")
    paint.save(OUT / "suit.jpg", quality=93)
    Image.open(source / "bsuit_n.png").convert("RGB").save(OUT / "suit_normal.jpg", quality=94, subsampling=0)
    # What the shader may recolour. Red: the blue-grey plates. Green: the orange trim. Blue: the faceplate.
    c = np.asarray(paint, float) / 255
    light = c.max(2)
    warm = c[..., 0] - c[..., 2]
    ramp = lambda x, low, high: np.clip((x - low) / (high - low), 0, 1)
    trim = ramp(warm, .10, .24)
    plates = ramp(light, .13, .21) * ramp(-warm, .015, .05) * (1 - ramp(light, .50, .72))
    rows, columns = np.mgrid[0:c.shape[0], 0:c.shape[1]] / c.shape[0]
    # The faceplate is one shape in the top right corner. Tracing it leaves out the stains painted across it.
    outline = [(.693, .205), (.715, .170), (.755, .160), (.800, .137), (.858, .172), (.880, .205), (.880, .262), (.858, .297),
               (.800, .333), (.755, .308), (.715, .300), (.693, .262)]
    trace = Image.new("L", (1024, 1024))
    ImageDraw.Draw(trace).polygon([(x * 1024, y * 1024) for x, y in outline], fill=255)
    glass = np.asarray(trace.resize(paint.size, Image.BICUBIC), float) / 255
    face = (columns > .685) & (columns < .885) & (rows > .065) & (rows < .40)
    gloves = ((columns > .19) & (columns < .33) & (rows > .68) & (rows < .85)) | ((columns > .43) & (columns < .57) & (rows > .315) & (rows < .44))
    mask = np.stack([plates * (1 - glass), trim * ~face * ~gloves, glass], 2)
    Image.fromarray((mask * 255).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS).save(OUT / "suit_mask.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    suit = Path(sys.argv[1]) / "models/players/human_bsuit"
    body(suit)
    textures(suit)
