"""Turns distance functions into a game model: thinned-out triangles, a normal map and a mask. tools/sculpt_soldier.py
uses it for the soldier's body.

Shapes keep only a few thousand triangles. The bevels, seams and bolts too small for those go into the normal map, which
is in each part's own space and so needs no tangents. The mask holds contact shading, exposed edges and bare metal.
"""
import json, struct, sys, time
from multiprocessing import Pool
from pathlib import Path

import numpy as np

DRAFT = "--draft" in sys.argv
ATLAS = 1024 if DRAFT else 2048
VOXEL = .0050 if DRAFT else .0032
# Materials, written into the vertex colour. look/soldier.gdshader has the same list.
PAINT, METAL, SUIT, RUBBER, VISOR, LIGHT, STEEL = range(7)
PI = np.pi


# --- Distance functions. `p` is N x 3, the result is negative inside. ---

def smax(a, b, k):
    h = np.clip(.5 - .5 * (a - b) / k, 0, 1)
    return a * (1 - h) + b * h + k * h * (1 - h)

def smin(a, b, k):
    return -smax(-a, -b, k)

def cut(a, b, bevel=.003):
    """Both at once, with the edge between them chamfered and that chamfer softened."""
    return smax(np.maximum(a, b), (a + b + bevel) * .7071, .0012)

def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def turned(p, center, euler=(0, 0, 0)):
    q = p - np.asarray(center, np.float32)
    x, y, z = euler
    for axis, a in ((1, y), (0, x), (2, z)):
        if not a: continue
        c, s = np.cos(a), np.sin(a)
        i, j = (axis + 1) % 3, (axis + 2) % 3
        q = q.copy()
        u, v = q[:, i].copy(), q[:, j].copy()
        q[:, i], q[:, j] = c * u + s * v, -s * u + c * v
    return q

def box(p, center, half, r=.004, euler=(0, 0, 0), taper=(0, 0)):
    """`taper` narrows x and z toward the top, as a share of the half size."""
    q = turned(p, center, euler)
    half = np.asarray(half, np.float32)
    t = np.clip(q[:, 1] / half[1], -1, 1) * .5 + .5
    hx = half[0] * (1 - taper[0] * t)
    hz = half[2] * (1 - taper[1] * t)
    d = np.stack([np.abs(q[:, 0]) - hx, np.abs(q[:, 1]) - half[1], np.abs(q[:, 2]) - hz], 1) + r
    return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(1), 0) - r

def ball(p, center, radii, power=2.0):
    q = (p - np.asarray(center, np.float32))
    n = (np.abs(q / np.asarray(radii, np.float32)) ** power).sum(1) ** (1 / power)
    rho = np.linalg.norm(q, axis=1)
    return np.where(n > .05, rho * (1 - 1 / np.maximum(n, .05)), -min(radii))

def facets(p, planes, k=.0035):
    """The space behind a set of planes, each given as a direction and a point on it."""
    d = None
    for direction, point in planes:
        n = np.asarray(direction, np.float32)
        n = n / np.linalg.norm(n)
        side = (p - np.asarray(point, np.float32)) @ n
        d = side if d is None else smax(d, side, k)
    return d

def puck(p, center, radius, half, axis=0, bevel=.003):
    q = p - np.asarray(center, np.float32)
    flat = np.delete(q, axis, 1)
    return cut(np.linalg.norm(flat, axis=1) - radius, np.abs(q[:, axis]) - half, bevel)

def tube(p, a, b, r1, r2):
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    t = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * (b - a), axis=1) - (r1 + (r2 - r1) * t)

class Loft:
    """A body form along Y. Rings are y, half width, reach forward, reach back and, if needed, centre x and z.
    `faces` makes the section a polygon instead of an oval: the directions its sides look in, in radians."""
    def __init__(self, rings, power=2.2, faces=None):
        from scipy.interpolate import PchipInterpolator
        rings = np.array([tuple(r) + (0,) * (6 - len(r)) for r in sorted(rings)], float)
        self.y = np.linspace(rings[0, 0], rings[-1, 0], 400)
        self.table = [PchipInterpolator(rings[:, 0], rings[:, i])(self.y) for i in range(1, 6)]
        self.power, self.faces = power, faces

    def at(self, p):
        rx, rf, rb, cx, cz = [np.interp(p[:, 1], self.y, t).astype(np.float32) for t in self.table]
        x, z = p[:, 0] - cx, p[:, 2] - cz
        return x, z, rx, np.where(z < 0, rf, rb)

    def side(self, p):
        """Distance to the wall alone, as if the form had no ends."""
        x, z, rx, rz = self.at(p)
        if self.faces:
            # A high power of the sides' distances rounds the creases off just a little.
            n = sum(np.maximum(np.sin(a) * x / rx - np.cos(a) * z / rz, 0) ** 48 for a in self.faces) ** (1 / 48)
        else:
            n = ((np.abs(x) / rx) ** self.power + (np.abs(z) / rz) ** self.power) ** (1 / self.power)
        rho = np.hypot(x, z)
        return np.where(n > .05, rho * (1 - 1 / np.maximum(n, .05)), -np.minimum(rx, rz))

    def angle(self, p):
        """0 in front, positive toward +X."""
        x, z, _, _ = self.at(p)
        return np.arctan2(x, -z)

    def __call__(self, p, r=.012):
        ends = np.maximum(self.y[0] - p[:, 1], p[:, 1] - self.y[-1])
        return smax(self.side(p), ends, r)

def outline(u, v, points):
    """Distance to a polygon."""
    pts = np.asarray(points, np.float32)
    inside = np.zeros(len(u), bool)
    for a, b in zip(pts, np.roll(pts, 1, 0)):
        crosses = (a[1] > v) != (b[1] > v)
        with np.errstate(divide="ignore", invalid="ignore"):
            inside ^= crosses & (u < (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]) + a[0])
    d = seam(u, v, points, True)
    return np.where(inside, -d, d)

def seam(u, v, points, closed=False):
    """Distance to a line drawn on a plate."""
    pts = np.asarray(points, np.float32)
    d = np.full(len(u), np.inf, np.float32)
    for i in range(0 if closed else 1, len(pts)):
        a, b = pts[i - 1], pts[i]
        ex, ey = b - a
        wx, wy = u - a[0], v - a[1]
        t = np.clip((wx * ex + wy * ey) / max(ex * ex + ey * ey, 1e-12), 0, 1)
        d = np.minimum(d, (wx - ex * t) ** 2 + (wy - ey * t) ** 2)
    return np.sqrt(d)

def groove(d, width=.0011, depth=.0016):
    return depth * (1 - ramp(d, width * .55, width * 1.7))

def plate(form, p, inner, outer, region, bevel=.0035):
    return cut(cut(form - outer, inner - form, .001), region, bevel)


class Solid:
    """`shape` is what is built. `relief` is cut into it only in the normal map, in metres.
    `dark` says where a painted plate is bare gunmetal."""
    def __init__(self, kind, shape, relief=None, dark=None, detail=1.0):
        self.kind, self.shape, self.relief, self.dark, self.detail = kind, shape, relief, dark, detail

    def full(self, p):
        d = self.shape(p)
        return d + self.relief(p) if self.relief else d

def mirrored(p):
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    return q

def weave(p):
    """The under-suit: horizontal ribs."""
    return .0007 * (.5 + .5 * np.cos(p[:, 1] * 2 * PI / .0085))

PARTS = {}

# --- From solids to triangles and texels. ---

def gradient(f, p, e=.0004):
    n = np.empty_like(p)
    for axis in range(3):
        step = np.zeros(3, np.float32)
        step[axis] = e
        n[:, axis] = f(p + step) - f(p - step)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)

def settle(f, p, rounds=3):
    """Move points onto the surface of `f`."""
    for _ in range(rounds):
        e = .0006
        g = np.stack([(f(p + np.eye(3, dtype=np.float32)[a] * e) - f(p - np.eye(3, dtype=np.float32)[a] * e)) / (2 * e) for a in range(3)], 1)
        p = p - (g * (f(p) / np.maximum((g * g).sum(1), .05))[:, None]).clip(-.004, .004)
    return p.astype(np.float32)

def mesh_solid(index, solids, lo, hi):
    from skimage.measure import marching_cubes
    import fast_simplification
    solid = solids[index]
    h = VOXEL * solid.detail
    # A coarse pass finds the box the solid is in.
    axes = [np.arange(a, b, .012, dtype=np.float32) for a, b in zip(lo, hi)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    near = grid[solid.shape(grid) < .014]
    if not len(near): raise ValueError(f"Solid {index} came out empty")
    axes = [np.arange(a - .012, b + .012, h, dtype=np.float32) for a, b in zip(near.min(0), near.max(0))]
    shape = [len(a) for a in axes]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    d = np.concatenate([solid.shape(c) for c in np.array_split(grid, max(1, len(grid) // 400000))]).reshape(shape)
    v, f, _, _ = marching_cubes(d, 0, spacing=(h, h, h), gradient_direction="ascent")
    v = (v + [a[0] for a in axes]).astype(np.float32)
    # Leave out what other solids bury.
    buried = np.zeros(len(v), bool)
    for other in solids:
        if other is not solid: buried |= other.shape(v) < -.0035
    f = f[~buried[f].all(1)]
    used = np.unique(f)
    remap = np.zeros(len(v), int)
    remap[used] = np.arange(len(used))
    v, f = settle(solid.shape, v[used]), remap[f]
    area = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1).sum() / 2
    goal = int(area * (5200 if solid.kind in (PAINT, METAL, VISOR) else 2800) * (.6 if DRAFT else 1) + 60)
    if len(f) > goal:
        v, f = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=goal, agg=4)
    v = settle(solid.shape, v.astype(np.float32), 2)
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    keep = np.linalg.norm(n, axis=1) > 1e-9
    f, n = f[keep], n[keep]
    # Outward, whichever way round the library wound them.
    if (n * gradient(solid.shape, v[f].mean(1).astype(np.float32))).sum() < 0: f = f[:, ::-1]
    return v, f

def mesh_part(name):
    lo, hi, solids = PARTS[name]()
    meshes = [mesh_solid(i, solids, lo, hi) for i in range(len(solids))]
    return name, meshes

def bake_part(job):
    name, owner, points = job
    _, _, solids = PARTS[name]()
    normals = np.zeros((len(points), 3), np.float32)
    mask = np.zeros((len(points), 3), np.float32)
    for index, solid in enumerate(solids):
        pick = np.nonzero(owner == index)[0]
        for chunk in np.array_split(pick, max(1, len(pick) // 200000)):
            if not len(chunk): continue
            p = settle(solid.shape, points[chunk], 2)
            smooth = gradient(solid.shape, p)
            n = gradient(solid.full, p) if solid.relief else smooth
            normals[chunk] = n
            shade = np.zeros(len(p), np.float32)
            for reach, weight in ((.005, .9), (.012, .8), (.026, .75), (.05, .6), (.09, .4)):
                q = p + smooth * reach
                d = np.min([s.shape(q) for s in solids], 0)
                shade += weight * np.clip(1 - d / reach, 0, 1)
            sunk = solid.relief(p) if solid.relief and solid.kind != SUIT else np.zeros(len(p))
            mask[chunk, 0] = np.exp(-shade * .62) * (1 - np.clip(sunk / .0016, 0, 1) * .62)
            edge = 0
            for reach in (.0022, .0045): edge = np.maximum(edge, 1 + solid.shape(p - smooth * reach) / reach)
            mask[chunk, 1] = np.clip(edge * 1.9 - .12, 0, 1)
            if solid.dark: mask[chunk, 2] = solid.dark(p)
    return normals, mask

def build(parts, folder, title):
    """`parts` maps names to functions that return two corners around the part and its solids."""
    PARTS.update(parts)
    import xatlas
    from PIL import Image
    from scipy.ndimage import distance_transform_edt
    began = time.time()
    with Pool() as pool:
        built = pool.map(mesh_part, list(PARTS), 1)
        print("sculpted", round(time.time() - began), "s")
        atlas = xatlas.Atlas()
        for _, meshes in built:
            for v, f in meshes: atlas.add_mesh(v, f.astype(np.uint32))
        charts = xatlas.ChartOptions()
        charts.max_iterations = 2
        charts.normal_deviation_weight = 1.0
        pack = xatlas.PackOptions()
        pack.resolution = ATLAS
        pack.padding = 3 if DRAFT else 5
        pack.texels_per_unit = 0
        # Shrink until everything fits on one sheet.
        atlas.generate(charts, pack)
        density = atlas.texels_per_unit
        while atlas.atlas_count > 1 or atlas.width > ATLAS or atlas.height > ATLAS:
            density *= .97
            pack.texels_per_unit = density
            atlas.generate(charts, pack)
        print("unwrapped", round(time.time() - began), "s, texels per metre", round(density), "sheet", atlas.width, atlas.height)
        made, jobs, spots = [], [], []
        number = 0
        for name, meshes in built:
            pos, uvs, kinds, tris, owners, places, texels = [], [], [], [], [], [], []
            base = 0
            _, _, solids = PARTS[name]()
            for index, (v, _) in enumerate(meshes):
                back, f, uv = atlas[number]
                number += 1
                uv = uv * [atlas.width / ATLAS, atlas.height / ATLAS]
                v = v[back]
                y, x, at = rasterize(uv * ATLAS, f, v)
                texels.append(y * ATLAS + x)
                places.append(at)
                owners.append(np.full(len(at), index))
                pos.append(v)
                uvs.append(uv)
                kinds.append(np.full(len(v), solids[index].kind))
                tris.append(f + base)
                base += len(v)
            made.append((name, *map(np.concatenate, (pos, uvs, kinds, tris))))
            jobs.append((name, np.concatenate(owners), np.concatenate(places)))
            spots.append(np.concatenate(texels))
        baked = pool.map(bake_part, jobs, 1)
    normal = np.zeros((ATLAS * ATLAS, 3), np.float32)
    mask = np.zeros((ATLAS * ATLAS, 3), np.float32)
    filled = np.zeros(ATLAS * ATLAS, bool)
    for texel, (n, m) in zip(spots, baked):
        normal[texel], mask[texel], filled[texel] = n * .5 + .5, m, True
    # Spread the islands outward so that no background shows at a distance.
    _, near = distance_transform_edt(~filled.reshape(ATLAS, ATLAS), return_indices=True)
    near = near[0] * ATLAS + near[1]
    folder.mkdir(exist_ok=True)
    for image, layer in ((normal, "normal"), (mask, "mask")):
        Image.fromarray((image[near] * 255 + .5).clip(0, 255).astype(np.uint8)).save(folder / f"{title}_{layer}.png", optimize=not DRAFT)
    write_glb(made, folder / f"{title}.glb")
    print({name: len(tris) for name, _, _, _, tris in made})
    print("triangles", sum(len(part[4]) for part in made), "in", round(time.time() - began), "s, sheet used", round(filled.mean() * 100), "%")

def rasterize(uv, faces, v):
    """Every texel a triangle touches, with its place on the model."""
    ys, xs, places = [], [], []
    for f in faces:
        a, b, c = uv[f]
        lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c) - .5), 0).astype(int)
        hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c) + .5), ATLAS - 1).astype(int)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        x, y = x.ravel(), y.ravel()
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9: continue
        px, py = x + .5 - a[0], y + .5 - a[1]
        s = (px * (c[1] - a[1]) - (c[0] - a[0]) * py) / det
        t = ((b[0] - a[0]) * py - px * (b[1] - a[1])) / det
        slack = .75 * np.sqrt(((b - a) ** 2).sum() + ((c - a) ** 2).sum()) / abs(det)
        hit = (s > -slack) & (t > -slack) & (s + t < 1 + slack)
        s, t = s[hit].clip(0, 1), t[hit].clip(0, 1)
        ys.append(y[hit])
        xs.append(x[hit])
        places.append(v[f[0]] + s[:, None] * (v[f[1]] - v[f[0]]) + t[:, None] * (v[f[2]] - v[f[0]]))
    return np.concatenate(ys), np.concatenate(xs), np.concatenate(places).astype(np.float32)

def write_glb(parts, path):
    blob, views, accessors, meshes, nodes = b"", [], [], [], []
    def store(data, kind, component, target, bounds=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if bounds: entry |= {"min": data.min(0).tolist(), "max": data.max(0).tolist()}
        if component == 5121: entry["normalized"] = True
        accessors.append(entry)
        blob += data.tobytes()
        return len(accessors) - 1
    for name, v, uv, kind, f in parts:
        # Plain vertex normals: the textures carry the real ones, but the importer wants some.
        n = np.zeros_like(v)
        face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        for i in range(3): np.add.at(n, f[:, i], face)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        n[np.linalg.norm(n, axis=1) < .5] = [0, 1, 0]
        color = np.repeat((kind[:, None] * 32 + 16).astype(np.uint8), 4, 1)
        color[:, 3] = 255
        meshes.append({"name": name, "primitives": [{"attributes": {
            "POSITION": store(v.astype(np.float32), "VEC3", 5126, 34962, True), "NORMAL": store(n.astype(np.float32), "VEC3", 5126, 34962),
            "TEXCOORD_0": store(uv.astype(np.float32), "VEC2", 5126, 34962), "COLOR_0": store(color, "VEC4", 5121, 34962)},
            "indices": store(f.astype(np.uint32).reshape(-1), "SCALAR", 5125, 34963)}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    blob += b"\0" * (-len(blob) % 4)
    head = json.dumps({"asset": {"version": "2.0", "generator": "tools/sculpt.py"}, "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes, "accessors": accessors,
        "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(blob)) + struct.pack("<II", len(head), 0x4E4F534A) + head
        + struct.pack("<II", len(blob), 0x004E4942) + blob)
