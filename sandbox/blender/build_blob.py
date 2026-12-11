"""Phase 8B: the Blob (original design, working name "Pitch Blob").

A slumped mass of dark amber resin with an arching limb that plunges back into
the ground, sagging strands inside the arch, a ridge of papillae on its back and
an ember core held inside the body next to a half-digested sample canister.

Builds, in scene "CTU_Blob":
  Blob_High     sculpt-density body (beauty renders, bake source)
  Blob_LOD0     game body, decimated
  Blob_LOD1     far body
  Blob_Strands  low-poly strands (shared by every level)
  Blob_Core     core pod + cords + canister
Run through the Blender MCP:  runpy.run_path(".../build_blob.py")
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

SCENE = "CTU_Blob"
VOXEL = 0.022
LOD0_TRIS = 5200
LOD1_TRIS = 1500
random.seed(7)
noise.seed_set(7)

scene = bpy.data.scenes.get(SCENE) or bpy.data.scenes.new(SCENE)
for o in list(scene.collection.all_objects):
    bpy.data.objects.remove(o, do_unlink=True)
col = scene.collection


def link(o):
    col.objects.link(o)
    return o


def catmull(points, steps):
    out = []
    p = [points[0]] + list(points) + [points[-1]]
    for i in range(1, len(p) - 2):
        a, b, c, d = (Vector(q) for q in p[i - 1 : i + 3])
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3))
    out.append(Vector(points[-1]))
    return out


# ---------------------------------------------------------------- 1. metaball mass
mb = bpy.data.metaballs.new("Blob_Meta")
mb.resolution = 0.05
mb.render_resolution = 0.05
mb.threshold = 0.6


def ball(co, r, negative=False):
    e = mb.elements.new(type="BALL")
    e.co = co
    e.radius = r
    e.use_negative = negative
    return e


# main slumped mound, hump off-centre to the back-left, sac at the rear
for co, r in [
    ((-0.30, 0.00, 0.40), 1.55),
    ((-0.62, 0.28, 0.86), 1.10),
    ((0.12, -0.38, 0.36), 1.15),
    ((-1.12, -0.22, 0.34), 0.92),
    ((-0.25, 0.62, 0.22), 0.95),
    ((-0.80, -0.70, 0.16), 0.75),
]:
    ball(co, r)
# pseudopods creeping over the ground
for pts, r0, r1 in [
    ([(0.55, 0.55, 0.06), (1.05, 0.95, 0.02), (1.55, 1.05, 0.0), (1.95, 0.85, -0.02)], 0.80, 0.34),
    ([(-0.9, 0.9, 0.05), (-1.25, 1.35, 0.0), (-1.3, 1.8, -0.02)], 0.70, 0.36),
    ([(-1.5, -0.5, 0.05), (-2.0, -0.75, 0.0), (-2.35, -0.6, -0.03)], 0.66, 0.30),
    ([(0.3, -0.95, 0.04), (0.5, -1.45, 0.0)], 0.62, 0.40),
]:
    path = catmull(pts, 4)
    for i, p in enumerate(path):
        t = i / (len(path) - 1)
        ball(p, r0 + (r1 - r0) * t + 0.05 * math.sin(i * 2.1))
# the arch: leaves the back of the hump, crosses over the body and plunges in front
ARCH = [(-0.70, 0.20, 1.05), (-0.45, 0.05, 1.62), (0.10, -0.12, 2.02), (0.78, -0.26, 1.96),
        (1.28, -0.36, 1.45), (1.50, -0.42, 0.80), (1.56, -0.46, 0.22), (1.62, -0.50, -0.05)]
arch_path = catmull(ARCH, 5)
for i, p in enumerate(arch_path):
    t = i / (len(arch_path) - 1)
    r = 0.62 - 0.26 * math.sin(t * math.pi) ** 0.8 + 0.22 * max(0.0, t - 0.8) / 0.2
    ball(p, r + 0.03 * math.sin(i * 1.7))
ball((1.78, -0.30, 0.0), 0.55)
ball((1.45, -0.80, 0.0), 0.50)
# papillae along the back ridge, leaning away from the arch
for base, tip, r in [
    ((-1.05, 0.30, 1.12), (-1.30, 0.36, 1.78), 0.38),
    ((-1.25, 0.02, 0.95), (-1.92, -0.06, 1.22), 0.33),
    ((-1.25, -0.42, 0.70), (-1.62, -0.86, 0.92), 0.30),
    ((-0.72, 0.70, 0.98), (-0.80, 1.22, 1.30), 0.34),
    ((-0.30, 0.55, 1.10), (-0.22, 0.80, 1.52), 0.30),
]:
    for i in range(5):
        t = i / 4
        ball(Vector(base).lerp(Vector(tip), t) + Vector((0, 0, 0.06 * math.sin(t * 3.1))), r * (1 - 0.62 * t))

meta_obj = link(bpy.data.objects.new("Blob_Meta", mb))
bpy.context.window.scene = scene
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()
raw = bpy.data.meshes.new_from_object(meta_obj.evaluated_get(deps))
bpy.data.objects.remove(meta_obj, do_unlink=True)


def cut_floor(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
    edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bm.to_mesh(mesh)
    bm.free()


cut_floor(raw)


def remeshed(mesh, voxel):
    tmp = link(bpy.data.objects.new("tmp", mesh))
    m = tmp.modifiers.new("r", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.use_smooth_shade = True
    bpy.context.view_layer.update()
    out = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp, do_unlink=True)
    return out


high_mesh = remeshed(raw, VOXEL)
high_mesh.name = "Blob_High"

# ---------------------------------------------------------------- 2. surface detail


def detail(p, n):
    """Displacement along the normal and colour masks for a surface point."""
    z = max(p.z, 0.0)
    ground = max(0.0, 1.0 - z / 0.9)  # 1 at the floor, 0 above 0.9 m
    lumps = noise.fractal(p * 1.5, 1.0, 2.1, 4) * 0.075
    # sagging rolls: horizontal folds that deepen toward the floor
    warp = noise.noise(p * 1.1) * 2.2
    rolls = math.sin(z * 10.0 + warp * 1.6 + noise.noise(Vector((p.x, p.y, 0)) * 1.2) * 1.5)
    rolls = (abs(rolls) ** 0.7) * (0.010 + 0.034 * ground) * (1.0 if n.z < 0.75 else 0.4)
    # vessels: raised cords where a ridged field crosses zero
    v = noise.noise(p * 2.6 + Vector((11.3, 0, 0))) + 0.5 * noise.noise(p * 5.3)
    vein = max(0.0, 1.0 - abs(v) * 9.0)
    vmask = min(1.0, max(0.0, noise.noise(p * 0.9 + Vector((0, 5.0, 0))) * 2.2 + 0.55))
    vein *= vmask
    # pores: small craters in patches on the upper surfaces
    d = noise.voronoi(p * 13.0)[0][0]
    pmask = min(1.0, max(0.0, noise.noise(p * 1.3 + Vector((3.0, 9.0, 1.0))) * 3.0 - 0.25))
    pore = max(0.0, 1.0 - d / 0.33) * pmask * (1.0 - ground)
    fine = noise.noise(p * 20.0) * 0.0025
    flat = 0.0 if z > 0.012 else 1.0  # keep the underside flat
    disp = (lumps + rolls + vein * 0.016 - pore * 0.022 + fine) * (1.0 - flat)
    return disp, vein, pore, ground


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def paint(p, vein, pore, ground, top=2.2):
    h = min(1.0, max(0.0, p.z / top))
    pitch, amber, honey = (0.10, 0.036, 0.012), (0.62, 0.26, 0.05), (0.92, 0.60, 0.18)
    c = mix(pitch, amber, min(1.0, h * 2.2)) if h < 0.45 else mix(amber, honey, (h - 0.45) / 0.55)
    milk = max(0.0, noise.noise(p * 1.9 + Vector((7.0, 7.0, 7.0))) - 0.15) * 0.9
    c = mix(c, (0.74, 0.62, 0.40), min(0.45, milk))
    c = mix(c, (0.20, 0.018, 0.012), min(1.0, vein * 1.2))
    c = mix(c, (0.030, 0.012, 0.006), min(1.0, pore * 1.4))
    return (c[0], c[1], c[2], 1.0)


def displace_and_paint(mesh, move=True):
    attr = mesh.color_attributes.get("Col") or mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in mesh.vertices:
        disp, vein, pore, ground = detail(v.co, v.normal)
        attr.data[v.index].color = paint(v.co, vein, pore, ground)
        if move:
            v.co = v.co + v.normal * disp
            if v.co.z < 0.0:
                v.co.z = 0.0
    mesh.update()


displace_and_paint(high_mesh)
for poly in high_mesh.polygons:
    poly.use_smooth = True
high = link(bpy.data.objects.new("Blob_High", high_mesh))

# ---------------------------------------------------------------- 3. game meshes


def decimated(src_obj, tris, name):
    m = src_obj.modifiers.new("d", "DECIMATE")
    m.ratio = min(1.0, tris / max(1, sum(len(p.vertices) - 2 for p in src_obj.data.polygons)))
    t = src_obj.modifiers.new("t", "TRIANGULATE")
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(src_obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    src_obj.modifiers.remove(m)
    src_obj.modifiers.remove(t)
    mesh.name = name
    # drop the hidden underside: nobody sees the floor contact
    bm = bmesh.new()
    bm.from_mesh(mesh)
    under = [f for f in bm.faces if all(v.co.z < 0.004 for v in f.verts)]
    bmesh.ops.delete(bm, geom=under, context="FACES")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True
    displace_and_paint(mesh, move=False)
    return link(bpy.data.objects.new(name, mesh))


lod0 = decimated(high, LOD0_TRIS, "Blob_LOD0")
lod1 = decimated(high, LOD1_TRIS, "Blob_LOD1")

# ---------------------------------------------------------------- 4. strands in the arch
bvh = BVHTree.FromObject(high, bpy.context.evaluated_depsgraph_get())
strand_bm = bmesh.new()
SIDES = 5


def tube(bm, pts, radii):
    rings = []
    for i, p in enumerate(pts):
        a = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        a.normalize()
        side = a.cross(Vector((1, 0, 0)))
        if side.length < 0.1:
            side = a.cross(Vector((0, 1, 0)))
        side.normalize()
        up = a.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(k * 2 * math.pi / SIDES) + up * math.sin(k * 2 * math.pi / SIDES)) * radii[i]) for k in range(SIDES)])
    for i in range(len(rings) - 1):
        for k in range(SIDES):
            a, b = rings[i][k], rings[i][(k + 1) % SIDES]
            c, d = rings[i + 1][(k + 1) % SIDES], rings[i + 1][k]
            bm.faces.new((a, b, c))
            bm.faces.new((a, c, d))


strand_count = 0
for i in range(5, len(arch_path) - 4, 1):
    c = arch_path[i] + Vector((random.uniform(-0.05, 0.05), random.uniform(-0.12, 0.12), 0))
    direction = Vector((random.uniform(-0.18, 0.18), random.uniform(-0.1, 0.25), -1)).normalized()
    hit1 = bvh.ray_cast(c, direction)
    if hit1[0] is None:
        continue
    hit2 = bvh.ray_cast(hit1[0] + direction * 0.02, direction)
    if hit2[0] is None:
        hit2 = (Vector((hit1[0].x + direction.x * hit1[0].z, hit1[0].y + direction.y * hit1[0].z, 0.0)),)
    if (hit1[0] - hit2[0]).length < 0.25 or random.random() < 0.35:
        continue
    a, b = hit1[0] - direction * 0.05, hit2[0] + direction * 0.05
    sag = Vector((random.uniform(-0.10, 0.10), random.uniform(-0.12, 0.12), 0))
    n_seg = 7
    pts, radii = [], []
    thick = random.uniform(0.7, 1.25)
    for s in range(n_seg + 1):
        t = s / n_seg
        pts.append(a.lerp(b, t) + sag * math.sin(t * math.pi))
        radii.append((0.014 + 0.075 * (abs(2 * t - 1) ** 2.4)) * thick)
    tube(strand_bm, pts, radii)
    strand_count += 1
strand_mesh = bpy.data.meshes.new("Blob_Strands")
strand_bm.to_mesh(strand_mesh)
strand_bm.free()
for poly in strand_mesh.polygons:
    poly.use_smooth = True
sattr = strand_mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for v in strand_mesh.vertices:
    sattr.data[v.index].color = paint(v.co, 0.0, 0.0, 0.0)
strands = link(bpy.data.objects.new("Blob_Strands", strand_mesh))

# ---------------------------------------------------------------- 5. the core
CORE_AT = Vector((0.18, -0.30, 0.56))
core_bm = bmesh.new()
core_layer = core_bm.verts.layers.float_color.new("Col")
bmesh.ops.create_icosphere(core_bm, subdivisions=3, radius=1.0)
pod_verts = core_bm.verts[:]
for v in pod_verts:
    d = v.co.normalized()
    lon = math.atan2(d.y, d.x)
    ribs = 0.5 + 0.5 * math.cos(lon * 7 + d.z * 2.5)  # twisted ribs
    r = 0.27 * (1.0 + 0.24 * ribs ** 2 + 0.10 * noise.noise(d * 2.3))
    r *= 1.0 - 0.22 * max(0.0, d.z) ** 2  # pinched crown
    v.co = Vector((d.x * r * 0.86, d.y * r * 0.86, d.z * r * 1.28))
for v in pod_verts:
    d = v.co.normalized()
    ribs = 0.5 + 0.5 * math.cos(math.atan2(d.y, d.x) * 7 + d.z * 2.5)
    hot = mix((1.0, 0.42, 0.06), (0.05, 0.004, 0.002), ribs ** 1.2)
    v[core_layer] = (hot[0], hot[1], hot[2], 1.0)
bmesh.ops.rotate(core_bm, verts=pod_verts, cent=(0, 0, 0), matrix=__import__("mathutils").Euler((0.35, -0.5, 0.2)).to_matrix())
bmesh.ops.translate(core_bm, verts=pod_verts, vec=CORE_AT)
# cords anchoring the pod inside the body
for end in [(-0.55, 0.25, 1.05), (-0.75, -0.45, 0.20), (0.75, 0.25, 0.14), (0.20, -0.98, 0.16), (-0.20, 0.35, 0.10)]:
    a, b = CORE_AT.copy(), Vector(end)
    mid = a.lerp(b, 0.5) + Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), -0.10))
    path = catmull([a, mid, b], 4)
    before = len(core_bm.verts)
    tube(core_bm, path, [0.075 * (1 - 0.72 * (i / (len(path) - 1)) ** 0.7) for i in range(len(path))])
    core_bm.verts.ensure_lookup_table()
    for v in core_bm.verts[before:]:
        v[core_layer] = (0.30, 0.035, 0.012, 1.0)
# a half-digested sample canister and its tag
before = len(core_bm.verts)
can = bmesh.ops.create_cone(core_bm, cap_ends=True, cap_tris=True, segments=10, radius1=0.085, radius2=0.085, depth=0.30)
bmesh.ops.rotate(core_bm, verts=can["verts"], cent=(0, 0, 0), matrix=__import__("mathutils").Euler((1.1, 0.4, 0.3)).to_matrix())
bmesh.ops.translate(core_bm, verts=can["verts"], vec=(-0.55, 0.18, 0.42))
for v in can["verts"]:
    v.co += Vector((noise.noise(v.co * 9) * 0.018, noise.noise(v.co * 9 + Vector((4, 0, 0))) * 0.018, 0))
    v[core_layer] = (0.11, 0.115, 0.12, 1.0)
tag = bmesh.ops.create_grid(core_bm, x_segments=1, y_segments=1, size=0.07)
bmesh.ops.rotate(core_bm, verts=tag["verts"], cent=(0, 0, 0), matrix=__import__("mathutils").Euler((0.9, 0.2, 1.0)).to_matrix())
bmesh.ops.translate(core_bm, verts=tag["verts"], vec=(-0.28, -0.72, 0.30))
for v in tag["verts"]:
    v[core_layer] = (0.55, 0.50, 0.38, 1.0)
bmesh.ops.triangulate(core_bm, faces=core_bm.faces[:])
core_mesh = bpy.data.meshes.new("Blob_Core")
core_bm.to_mesh(core_mesh)
core_bm.free()
for poly in core_mesh.polygons:
    poly.use_smooth = True
core = link(bpy.data.objects.new("Blob_Core", core_mesh))

# ---------------------------------------------------------------- 6. materials


def material(name):
    old = bpy.data.materials.get(name)
    if old:
        bpy.data.materials.remove(old)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree.nodes["Principled BSDF"], m.node_tree


gel, bsdf, tree = material("Blob_Gel")
attr = tree.nodes.new("ShaderNodeAttribute")
attr.attribute_name = "Col"
tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Transmission Weight"].default_value = 0.93
bsdf.inputs["Roughness"].default_value = 0.10
bsdf.inputs["IOR"].default_value = 1.36
bsdf.inputs["Coat Weight"].default_value = 0.6
bsdf.inputs["Coat Roughness"].default_value = 0.08
bsdf.inputs["Subsurface Weight"].default_value = 0.12
bsdf.inputs["Subsurface Radius"].default_value = (0.5, 0.2, 0.05)
gel.use_raytrace_refraction = True
gel.use_backface_culling = False

hot, bsdf2, tree2 = material("Blob_Core")
attr2 = tree2.nodes.new("ShaderNodeAttribute")
attr2.attribute_name = "Col"
tree2.links.new(attr2.outputs["Color"], bsdf2.inputs["Base Color"])
tree2.links.new(attr2.outputs["Color"], bsdf2.inputs["Emission Color"])
bsdf2.inputs["Emission Strength"].default_value = 3.0
bsdf2.inputs["Roughness"].default_value = 0.5

for o in (high, lod0, lod1, strands):
    o.data.materials.append(gel)
core.data.materials.append(hot)


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


lo = Vector((min(v.co[i] for v in high.data.vertices) for i in range(3)))
hi = Vector((max(v.co[i] for v in high.data.vertices) for i in range(3)))
result = {
    "size_m": [round(hi[i] - lo[i], 2) for i in range(3)],
    "strands": strand_count,
    "triangles": {o.name: tris(o) for o in (high, lod0, lod1, strands, core)},
    "vertices": {o.name: len(o.data.vertices) for o in (high, lod0, lod1, strands, core)},
}
