"""Phase 8B: original low-polygon Blackwood forest kit (units are Roblox studs).

Builds scene "CTU_Forest" and writes sandbox/blender/forest_export.json:
  Pine_A, Pine_B, Pine_C   black pines: furrowed, buttressed trunks (bark) and separate bough
                           meshes (<name>_needles) so each can take its own Roblox material
  Aspen                    thin pale trunk with dark scars and a sparse crown (Aspen_needles)
  <tree>_far               one-piece low-detail versions for distance (about 100 triangles)
  Snag, Sapling, Fern, Fern_B, Bush, Reeds, Fungus, Rock_A, Rock_B, Log, Stump
Every mesh carries vertex colours; no textures are needed.
"""
import json
import math
import os
import random

import bmesh
import bpy
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
scene = bpy.data.scenes.get("CTU_Forest") or bpy.data.scenes.new("CTU_Forest")
for o in list(scene.collection.all_objects):
    if o is not None:
        bpy.data.objects.remove(o, do_unlink=True)
random.seed(11)
noise.seed_set(11)
BARK, BARK_DARK, MOSS = (0.115, 0.085, 0.065), (0.045, 0.036, 0.032), (0.10, 0.17, 0.07)
NEEDLE_IN, NEEDLE_OUT = (0.022, 0.050, 0.040), (0.070, 0.135, 0.085)
LICHEN, DEAD = (0.24, 0.27, 0.22), (0.045, 0.046, 0.036)
TINT = [1.0, 1.0, 1.0]  # per-tree needle tint, set by pine()


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, 1.0)


def limb(bm, col, path, radii, sides=7, color=None, cap=True, furrow=0.0):
    rings = []
    for i, p in enumerate(path):
        axis = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = axis.cross(Vector((0.31, 0.95, 0.05))).normalized()
        up = axis.cross(side)
        ring = []
        for k in range(sides):
            a = k * 2 * math.pi / sides
            wob = 1.0 + 0.10 * noise.noise(Vector((p.x + k * 1.7, p.y, p.z * 0.6)))
            if furrow:  # bark plates: alternate sides stand proud, and the base spreads into root buttresses
                wob += furrow * (1 if k % 2 else -1) * (0.6 + 0.4 * noise.noise(Vector((k * 3.1, p.z * 0.35, 0))))
                wob += 0.55 * max(0.0, math.cos(a * 3 + p.x)) * math.exp(-max(p.z + 1.2, 0) / 1.4)
            v = bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * radii[i] * wob)
            v[col] = color(v.co, i / (len(path) - 1)) if color else mix(BARK, BARK_DARK, 0.5)
            ring.append(v)
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            a, b, c, d = rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]
            bm.faces.new((a, b, c))
            bm.faces.new((a, c, d))
    if cap:
        tip = bm.verts.new(path[-1] + (path[-1] - path[-2]).normalized() * radii[-1])
        tip[col] = rings[-1][0][col]
        for k in range(sides):
            bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], tip))
    return rings


def bark(co, t):
    grain = 0.5 + 0.5 * noise.noise(Vector((co.x * 2.2, co.y * 2.2, co.z * 0.22)))
    plates = 0.5 + 0.5 * noise.noise(Vector((co.x * 5.0, co.y * 5.0, co.z * 0.9)))
    c = mix(BARK_DARK, BARK, grain * (0.55 + 0.6 * plates))
    lichen = max(0.0, noise.noise(Vector((co.x * 0.9 + 4, co.y * 0.9, co.z * 0.25))) - 0.25) * 2.2
    c = mix(c, LICHEN, lichen * 0.75)
    mossy = max(0.0, 1.0 - co.z / 7.0) * max(0.0, 0.3 + noise.noise(Vector((co.x, co.y, co.z * 0.3)) * 0.6))
    c = mix(c, MOSS, mossy * 1.3)
    return mix(c, (0.02, 0.016, 0.014), max(0.0, 0.5 - co.z) * 0.6)  # damp and dark at the root


def skirt(bm, col, centre, r_in, r_out, droop, points, twist, dead=0.0, simple=False):
    """One drooping bough layer: a jagged, sagging cone. Drawn double-sided in Roblox."""
    inner, mid, outer = [], [], []
    n = points * 2
    spec = ((inner, 0.0, 0.0, 0.0), (mid, 0.55, 0.28, 0.45), (outer, 1.0, 1.0, 1.0))
    if simple:
        spec = (spec[0], spec[2])
    for k in range(n):
        a = twist + k * 2 * math.pi / n
        jag = 1.0 if k % 2 == 0 else 0.50
        jit = 1.0 + 0.22 * noise.noise(Vector((centre.z, k * 1.3, twist)))
        d = Vector((math.cos(a), math.sin(a), 0))
        for ring, reach, sag, tone in spec:
            if reach == 0.0:
                rr, dz = r_in, 0.0
            elif reach < 1.0:
                rr, dz = r_in + (r_out - r_in) * reach * jag * jit, -droop * sag
            else:
                rr, dz = r_out * jag * jit, -droop * (1.0 if jag == 1.0 else 0.62)
            v = bm.verts.new(centre + d * rr + Vector((0, 0, dz)))
            c = mix(NEEDLE_IN, NEEDLE_OUT, tone * (0.75 + 0.25 * jit))
            c = mix((c[0] * TINT[0], c[1] * TINT[1], c[2] * TINT[2]), DEAD, dead * (0.5 + 0.5 * tone))
            v[col] = c
            ring.append(v)
    rings = [r for r in (inner, mid, outer) if r]
    for k in range(n):
        j = (k + 1) % n
        for a, b in zip(rings, rings[1:]):
            bm.faces.new((a[k], a[j], b[j]))
            bm.faces.new((a[k], b[j], b[k]))


def new_bm():
    bm = bmesh.new()
    return bm, bm.verts.layers.float_color.new("Col")


def finish(bm, name):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]) if not name.startswith(("Pine", "Sapling", "Fern", "Aspen", "Reeds", "Fungus")) else None
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    return o


def pine(name, height, lean, seed, crown_from=0.47, layers=9, girth=0.021, tint=(1, 1, 1), dead_low=0.0, broken=False, far=False):
    """Returns [trunk object, needles object], or [one object] for the far version."""
    random.seed(seed)
    TINT[:] = tint
    bm, col = new_bm()
    nb, ncol = (bm, col) if far else new_bm()
    rings = 4 if far else 12
    path, radii = [], []
    base_r = height * girth
    top = 0.86 if broken else 1.0
    for i in range(rings + 1):
        t = i / rings * top
        z = height * t ** 1.15
        path.append(Vector((lean[0] * t * t * height + math.sin(t * 5 + seed) * 0.35, lean[1] * t * t * height + math.cos(t * 4 + seed) * 0.30, z - 1.2)))
        flare = 1.0 + 1.3 * math.exp(-z / 1.6)
        radii.append(base_r * (1.0 - 0.86 * t) * flare)
    limb(bm, col, path, radii, sides=4 if far else 10, color=bark, furrow=0.0 if far else 0.09)
    if not far:
        for s in range(6):  # dead stubs and a few longer bare limbs on the lower trunk
            t = random.uniform(0.10, max(0.2, crown_from - 0.08))
            p = path[int(t / top * rings)]
            a = random.uniform(0, 6.28)
            d = Vector((math.cos(a), math.sin(a), random.uniform(-0.1, 0.25)))
            ln = random.uniform(1.0, 2.6) * (2.2 if s == 0 else 1.0)
            limb(bm, col, [p, p + d * ln * 0.6 + Vector((0, 0, -0.1)), p + d * ln], [0.16, 0.10, 0.03], sides=4, color=lambda co, t: mix(BARK_DARK, BARK, 0.3))
    count = 4 if far else layers
    for i in range(count):
        t = (crown_from + (0.98 - crown_from) * i / (count - 1)) * top
        f = t / top * rings
        c = path[min(rings, int(f))].lerp(path[min(rings, int(f) + 1)], f % 1.0)
        size = (1.0 - t) ** 0.75
        gap = random.random() < 0.12 and not far  # a missing bough now and then
        if gap:
            continue
        reach = height * 0.06 + height * 0.15 * size * (1.25 if far else random.uniform(0.85, 1.15))
        skirt(nb, ncol, c, 0.15, reach, height * (0.035 + 0.075 * size), 5 if far else random.choice((5, 6, 6, 7)), random.uniform(0, 6.28),
              dead=dead_low * max(0.0, 1.0 - i / (count * 0.45)), simple=far)
    TINT[:] = (1, 1, 1)
    if far:
        return [finish(bm, name + "_far")]
    return [finish(bm, name), finish(nb, name + "_needles")]


def aspen(far=False):
    """A thin pale tree with dark scars: breaks up the wall of black pines."""
    random.seed(21)
    bm, col = new_bm()
    nb, ncol = (bm, col) if far else new_bm()
    pale, scar = (0.42, 0.43, 0.38), (0.035, 0.032, 0.03)

    def skin(co, t):
        band = noise.noise(Vector((co.x * 0.5, co.y * 0.5, co.z * 2.6)))
        return mix(mix(pale, (0.26, 0.29, 0.24), 0.5 + 0.5 * noise.noise(co * 0.4)), scar, max(0.0, band - 0.38) * 5.0)

    rings = 3 if far else 9
    path = [Vector((math.sin(i / rings * 3.0) * 0.5, math.cos(i / rings * 2.0) * 0.4 - 0.4, i / rings * 34 - 1.0)) for i in range(rings + 1)]
    limb(bm, col, path, [0.62 * (1 - 0.8 * i / rings) + 0.05 for i in range(rings + 1)], sides=4 if far else 7, color=skin)
    clumps = 3 if far else 7
    for k in range(clumps):
        t = 0.55 + 0.42 * k / (clumps - 1)
        p = path[min(rings, int(t * rings))]
        a = k * 2.4
        d = Vector((math.cos(a), math.sin(a), 0.25))
        ln = (1.0 - t) * 7 + 2.5
        tip = p + d * ln
        if not far:
            limb(bm, col, [p, p + d * ln * 0.5 + Vector((0, 0, 0.5)), tip], [0.16, 0.10, 0.03], sides=4, color=skin)
        before = len(nb.verts)
        made = bmesh.ops.create_icosphere(nb, subdivisions=1, radius=1.0)
        for v in made["verts"]:
            n = v.co.normalized()
            r = (1.6 if far else 1.25) * (0.75 + 0.5 * noise.noise(n * 2 + Vector((k, 0, 0))))
            v.co = tip + Vector((n.x * r * 1.9, n.y * r * 1.9, n.z * r * 1.5))
            v[ncol] = mix((0.05, 0.085, 0.035), (0.20, 0.22, 0.07), 0.5 + 0.5 * n.z)
    if far:
        return [finish(bm, "Aspen_far")]
    return [finish(bm, "Aspen"), finish(nb, "Aspen_needles")]


def bush():
    random.seed(31)
    bm, col = new_bm()
    for k in range(6):
        a = k * 1.05 + random.uniform(-0.3, 0.3)
        r = random.uniform(0.0, 2.2)
        c = Vector((math.cos(a) * r, math.sin(a) * r, random.uniform(1.0, 2.6)))
        limb(bm, col, [Vector((c.x * 0.2, c.y * 0.2, -0.3)), c * 0.6, c], [0.10, 0.07, 0.03], sides=3, color=lambda co, t: mix(BARK_DARK, BARK, 0.4), cap=False)
        made = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
        size = random.uniform(1.1, 1.9)
        for v in made["verts"]:
            n = v.co.normalized()
            rr = size * (0.7 + 0.6 * noise.noise(n * 2.3 + Vector((k * 2.0, 0, 0))))
            v.co = c + Vector((n.x * rr, n.y * rr, n.z * rr * 0.7))
            v[col] = mix((0.025, 0.06, 0.03), (0.13, 0.20, 0.07), (0.5 + 0.5 * n.z) * random.uniform(0.7, 1.0))
    return finish(bm, "Bush")


def reeds():
    random.seed(41)
    bm, col = new_bm()
    for k in range(11):
        a = random.uniform(0, 6.28)
        r = random.uniform(0.1, 1.6)
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.4))
        h = random.uniform(3.2, 6.5)
        bend = Vector((random.uniform(-1, 1), random.uniform(-1, 1), 0)) * 0.9
        side = Vector((-bend.y, bend.x, 0)).normalized() * 0.11
        pts = [base, base + bend * 0.25 + Vector((0, 0, h * 0.55)), base + bend + Vector((0, 0, h))]
        rows = []
        for i, p in enumerate(pts):
            w = (1.0, 0.8, 0.0)[i]
            va, vb = bm.verts.new(p - side * w), bm.verts.new(p + side * w)
            va[col] = vb[col] = mix((0.03, 0.05, 0.03), (0.13, 0.14, 0.08), i / 2)
            rows.append((va, vb))
        for i in range(2):
            bm.faces.new((rows[i][0], rows[i][1], rows[i + 1][1]))
            bm.faces.new((rows[i][0], rows[i + 1][1], rows[i + 1][0]))
        if k % 3 == 0:  # seed head
            limb(bm, col, [pts[2] - Vector((0, 0, 0.9)), pts[2]], [0.16, 0.12], sides=4, color=lambda co, t: (0.05, 0.035, 0.025, 1.0))
    return finish(bm, "Reeds")


def fungus():
    """Pale shelf caps for trunks, logs and stumps."""
    random.seed(51)
    bm, col = new_bm()
    for k in range(7):
        c = Vector((random.uniform(-0.3, 0.3), 0.0, k * 0.55 + random.uniform(-0.1, 0.1)))
        r = random.uniform(0.45, 0.95)
        centre = bm.verts.new(c + Vector((0, 0.05, 0.12)))
        centre[col] = (0.50, 0.46, 0.36, 1.0)
        ring = []
        for j in range(7):
            a = math.pi * j / 6
            v = bm.verts.new(c + Vector((math.cos(a) * r, math.sin(a) * r * 0.9, -0.05 * math.sin(a))))
            v[col] = mix((0.62, 0.58, 0.46), (0.25, 0.16, 0.08), 0.3 + 0.4 * noise.noise(v.co * 3))
            ring.append(v)
        under = bm.verts.new(c + Vector((0, 0.05, -0.18)))
        under[col] = (0.10, 0.07, 0.05, 1.0)
        for j in range(6):
            bm.faces.new((centre, ring[j], ring[j + 1]))
            bm.faces.new((under, ring[j + 1], ring[j]))
    return finish(bm, "Fungus")


def snag():
    random.seed(3)
    bm, col = new_bm()
    path = [Vector((math.sin(i * 0.8) * 0.25, i * 0.12, i * 2.6 - 1.0)) for i in range(8)]
    limb(bm, col, path, [1.55, 1.05, 0.92, 0.85, 0.80, 0.72, 0.62, 0.30], sides=8, color=bark)
    for z_i, a, ln in ((4, 0.6, 8.0), (5, 2.9, 6.0), (6, 4.6, 7.0), (3, 3.9, 3.0)):
        p = path[z_i]
        d = Vector((math.cos(a), math.sin(a), 0.35))
        pts = [p, p + d * ln * 0.4, p + d * ln * 0.75 + Vector((0, 0, ln * 0.18)), p + d * ln + Vector((0, 0, ln * 0.10))]
        limb(bm, col, pts, [0.46, 0.30, 0.17, 0.05], sides=5, color=bark)
        fork = pts[2]
        e = Vector((math.cos(a + 0.9), math.sin(a + 0.9), 0.5))
        limb(bm, col, [fork, fork + e * ln * 0.22, fork + e * ln * 0.42 + Vector((0, 0, 0.6))], [0.15, 0.09, 0.03], sides=4, color=bark)
    return finish(bm, "Snag")


def sapling():
    random.seed(5)
    bm, col = new_bm()
    path = [Vector((math.sin(i) * 0.08, 0, i * 1.5 - 0.5)) for i in range(6)]
    limb(bm, col, path, [0.20, 0.16, 0.12, 0.09, 0.06, 0.02], sides=5, color=bark)
    for i in range(4):
        skirt(bm, col, path[1 + i] + Vector((0, 0, 0.6)), 0.06, 2.6 - i * 0.55, 1.5 - i * 0.25, 5, i * 1.1)
    return finish(bm, "Sapling")


def fern(name="Fern", seed=8, low=(0.030, 0.075, 0.030), high=(0.16, 0.25, 0.085), size=1.0):
    random.seed(seed)
    bm, col = new_bm()
    fronds = 8
    for f in range(fronds):
        a = f * 2 * math.pi / fronds + random.uniform(-0.3, 0.3)
        ln = random.uniform(2.6, 4.0) * size
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        segs = 5
        rows = []
        for s in range(segs + 1):
            t = s / segs
            centre = d * ln * t + Vector((0, 0, ln * 0.62 * math.sin(t * math.pi * 0.78) - 0.2))
            w = ln * 0.20 * math.sin(max(0.03, t) * math.pi) ** 0.7 * (1 - 0.35 * t)
            row = []
            for off, lift in ((-1, 0.10), (0, 0.0), (1, 0.10)):
                v = bm.verts.new(centre + side * w * off + Vector((0, 0, w * lift * 2.0)))
                v[col] = mix(low, high, t * (0.8 + 0.2 * abs(off)))
                row.append(v)
            rows.append(row)
        for s in range(segs):
            for k in range(2):
                bm.faces.new((rows[s][k], rows[s][k + 1], rows[s + 1][k + 1]))
                bm.faces.new((rows[s][k], rows[s + 1][k + 1], rows[s + 1][k]))
    return finish(bm, name)


def rock(name, seed, size):
    bm, col = new_bm()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    for v in bm.verts:
        d = v.co.normalized()
        cell = noise.voronoi(d * 1.6 + Vector((seed, 0, 0)))[0][0]
        r = 0.72 + 0.50 * cell + 0.14 * noise.noise(d * 3.0 + Vector((0, seed, 0)))
        v.co = Vector((d.x * r * size[0], d.y * r * size[1], d.z * r * size[2]))
    bm.normal_update()
    for v in bm.verts:
        g = 0.5 + 0.5 * noise.noise(v.co * 0.9)
        c = mix((0.075, 0.082, 0.088), (0.20, 0.21, 0.21), g)
        v[col] = mix(c, MOSS, max(0.0, v.normal.z - 0.45) * 2.2 * (0.5 + 0.5 * noise.noise(v.co * 0.5)))
    return finish(bm, name)


def log():
    bm, col = new_bm()
    path = [Vector((i * 2.2 - 7.0, math.sin(i * 0.7) * 0.25, 0.75 + 0.1 * math.sin(i))) for i in range(7)]
    limb(bm, col, path, [1.0, 0.95, 0.9, 0.86, 0.80, 0.74, 0.55], sides=8, color=lambda co, t: mix(bark(co, t), MOSS, max(0.0, (co.z - 1.2)) * 1.4))
    limb(bm, col, [path[2], path[2] + Vector((0.4, 1.6, 1.3)), path[2] + Vector((0.6, 2.4, 2.6))], [0.3, 0.18, 0.05], sides=4, color=bark)
    return finish(bm, "Log")


def stump():
    bm, col = new_bm()
    path = [Vector((0, 0, z)) for z in (-0.6, 0.3, 1.2, 2.0, 2.5)]
    rings = limb(bm, col, path, [1.9, 1.25, 1.05, 0.98, 0.80], sides=9, color=bark, cap=False)
    top = rings[-1]
    for k, v in enumerate(top):  # splintered break
        v.co.z += (0.9 if k % 3 == 0 else 0.0) + 0.3 * noise.noise(v.co * 2)
    centre = bm.verts.new((0.1, 0.0, 2.2))
    centre[col] = (0.33, 0.25, 0.15, 1.0)
    for k in range(len(top)):
        bm.faces.new((top[k], top[(k + 1) % len(top)], centre))
    return finish(bm, "Stump")


PINES = {
    "Pine_A": dict(height=58, lean=(0.0010, 0.0006), seed=1),
    "Pine_B": dict(height=46, lean=(-0.0016, 0.0010), seed=2, tint=(1.15, 1.0, 0.8), dead_low=0.35),
    "Pine_C": dict(height=74, lean=(0.0006, -0.0009), seed=4, crown_from=0.60, layers=8, girth=0.027, tint=(0.8, 0.95, 1.2), broken=True),
}
objs = []
for name, spec in PINES.items():
    objs += pine(name, **spec)
    objs += pine(name, far=True, **spec)
objs += aspen() + aspen(far=True)
objs += [snag(), sapling(), fern(), fern("Fern_B", 18, (0.05, 0.045, 0.02), (0.24, 0.17, 0.06), 0.75), bush(), reeds(), fungus(),
         rock("Rock_A", 1.0, (4.2, 3.4, 2.4)), rock("Rock_B", 5.0, (2.2, 2.6, 1.5)), log(), stump()]
for i, o in enumerate(objs):
    o.location = (i * 14 - 150, 0, 0)

export = {"meshes": {}}
counts = {}
for o in objs:
    me = o.data
    me.calc_loop_triangles()
    colors = me.color_attributes["Col"].data
    export["meshes"][o.name] = {
        "v": [[round(c, 2) for c in v.co] for v in me.vertices],
        "n": [[round(c, 2) for c in v.normal] for v in me.vertices],
        "c": [[round(c, 3) for c in colors[i].color[:3]] for i in range(len(me.vertices))],
        "f": [list(t.vertices) for t in me.loop_triangles],
    }
    counts[o.name] = len(me.loop_triangles)
with open(os.path.join(HERE, "forest_export.json"), "w") as f:
    json.dump(export, f, separators=(",", ":"))
result = {"triangles": counts}
