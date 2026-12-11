"""Phase 8B: original low-polygon Blackwood forest kit (units are Roblox studs).

Builds scene "CTU_Forest" and writes sandbox/blender/forest_export.json:
  Pine_A, Pine_B   tall black pines with drooping bough skirts
  Snag             dead broken trunk with bare limbs
  Sapling, Fern, Rock_A, Rock_B, Log, Stump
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


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, 1.0)


def limb(bm, col, path, radii, sides=7, color=None, cap=True):
    rings = []
    for i, p in enumerate(path):
        axis = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = axis.cross(Vector((0.31, 0.95, 0.05))).normalized()
        up = axis.cross(side)
        ring = []
        for k in range(sides):
            a = k * 2 * math.pi / sides
            wob = 1.0 + 0.10 * noise.noise(Vector((p.x + k * 1.7, p.y, p.z * 0.6)))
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
    c = mix(BARK_DARK, BARK, grain)
    mossy = max(0.0, 1.0 - co.z / 7.0) * max(0.0, 0.3 + noise.noise(Vector((co.x, co.y, co.z * 0.3)) * 0.6))
    return mix(c, MOSS, mossy * 1.3)


def skirt(bm, col, centre, r_in, r_out, droop, points, twist):
    """One drooping bough layer: a jagged, sagging cone. Drawn double-sided in Roblox."""
    inner, mid, outer = [], [], []
    n = points * 2
    for k in range(n):
        a = twist + k * 2 * math.pi / n
        jag = 1.0 if k % 2 == 0 else 0.50
        jit = 1.0 + 0.22 * noise.noise(Vector((centre.z, k * 1.3, twist)))
        d = Vector((math.cos(a), math.sin(a), 0))
        for ring, rr, dz, tone in ((inner, r_in, 0.0, 0.0), (mid, r_in + (r_out - r_in) * 0.55 * jag * jit, -droop * 0.28, 0.45), (outer, r_out * jag * jit, -droop * (1.0 if jag == 1.0 else 0.62), 1.0)):
            v = bm.verts.new(centre + d * rr + Vector((0, 0, dz)))
            v[col] = mix(NEEDLE_IN, NEEDLE_OUT, tone * (0.75 + 0.25 * jit))
            ring.append(v)
    for k in range(n):
        j = (k + 1) % n
        for a, b in ((inner, mid), (mid, outer)):
            bm.faces.new((a[k], a[j], b[j]))
            bm.faces.new((a[k], b[j], b[k]))


def new_bm():
    bm = bmesh.new()
    return bm, bm.verts.layers.float_color.new("Col")


def finish(bm, name):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]) if not name.startswith(("Pine", "Sapling", "Fern")) else None
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    return o


def pine(name, height, lean, seed):
    random.seed(seed)
    bm, col = new_bm()
    rings = 11
    path, radii = [], []
    base_r = height * 0.021
    for i in range(rings + 1):
        t = i / rings
        z = height * t ** 1.15
        path.append(Vector((lean[0] * t * t * height + math.sin(t * 5 + seed) * 0.35, lean[1] * t * t * height + math.cos(t * 4 + seed) * 0.30, z - 1.2)))
        flare = 1.0 + 1.3 * math.exp(-z / 1.6)
        radii.append(base_r * (1.0 - 0.86 * t) * flare)
    limb(bm, col, path, radii, sides=8, color=bark)
    # dead stubs on the bare lower trunk
    for s in range(5):
        t = random.uniform(0.10, 0.36)
        p = path[int(t * rings)]
        a = random.uniform(0, 6.28)
        d = Vector((math.cos(a), math.sin(a), random.uniform(-0.1, 0.25)))
        ln = random.uniform(1.0, 2.6)
        limb(bm, col, [p, p + d * ln * 0.6 + Vector((0, 0, -0.1)), p + d * ln], [0.16, 0.10, 0.03], sides=4, color=lambda co, t: mix(BARK_DARK, BARK, 0.3))
    layers = 9
    for i in range(layers):
        t = 0.47 + 0.51 * i / (layers - 1)
        c = path[min(rings, int(t * rings))].lerp(path[min(rings, int(t * rings) + 1)], (t * rings) % 1.0)
        size = (1.0 - t) ** 0.75
        skirt(bm, col, c, 0.15, height * 0.06 + height * 0.15 * size, height * (0.035 + 0.075 * size), random.choice((5, 6, 6, 7)), random.uniform(0, 6.28))
    return finish(bm, name)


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


def fern():
    random.seed(8)
    bm, col = new_bm()
    fronds = 8
    for f in range(fronds):
        a = f * 2 * math.pi / fronds + random.uniform(-0.3, 0.3)
        ln = random.uniform(2.6, 4.0)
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
                v[col] = mix((0.030, 0.075, 0.030), (0.16, 0.25, 0.085), t * (0.8 + 0.2 * abs(off)))
                row.append(v)
            rows.append(row)
        for s in range(segs):
            for k in range(2):
                bm.faces.new((rows[s][k], rows[s][k + 1], rows[s + 1][k + 1]))
                bm.faces.new((rows[s][k], rows[s + 1][k + 1], rows[s + 1][k]))
    return finish(bm, "Fern")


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


objs = [pine("Pine_A", 58, (0.0010, 0.0006), 1), pine("Pine_B", 46, (-0.0016, 0.0010), 2), snag(), sapling(), fern(),
        rock("Rock_A", 1.0, (4.2, 3.4, 2.4)), rock("Rock_B", 5.0, (2.2, 2.6, 1.5)), log(), stump()]
for i, o in enumerate(objs):
    o.location = (i * 14 - 50, 0, 0)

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
