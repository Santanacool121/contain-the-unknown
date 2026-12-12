"""Phase 8B: unwrap the Pitch Blob's game meshes and bake its texture maps from the sculpt.

Run after build_blob.py and rig_blob.py. Produces, in sandbox/blender/tex/:
  blob_color.png   colour with translucency in the alpha channel (1024)
  blob_normal.png  tangent-space normal map (1024)
  blob_rough.png   roughness (1024)
  *_512.bin        raw RGBA copies, top row first, for the no-upload Studio preview
Rebuilds Blob_LOD1 and adds Blob_LOD2 by reducing the unwrapped Blob_LOD0, so all three share
one set of maps, and marks which faces are fully opaque (attribute "gel": 0 opaque, 1 see-through).
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector, kdtree, noise

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else bpy.path.abspath("//")
TEX = os.path.join(HERE, "tex")
os.makedirs(TEX, exist_ok=True)
SIZE = 1024
STRIP = 0.05  # bottom strip of the atlas kept for the strands
scene = bpy.data.scenes["CTU_Blob"]
bpy.context.window.scene = scene
high, lod0, strands, core_obj, rig = (bpy.data.objects[n] for n in ("Blob_High", "Blob_LOD0", "Blob_Strands", "Blob_Core", "Blob_Rig"))
CORE = Vector(np.mean([tuple(v.co) for v in core_obj.data.vertices[:162]], axis=0))  # the pod is built first
rig.data.pose_position = "REST"


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def only(obj, *others):
    bpy.ops.object.select_all(action="DESELECT")
    for o in (obj,) + others:
        o.hide_set(False)
        o.hide_viewport = False
        o.hide_render = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = obj


# ---------------------------------------------------------------- 1. what the surface looks like, per sculpt vertex
mesh = high.data
n_v = len(mesh.vertices)
P = np.empty(n_v * 3)
mesh.vertices.foreach_get("co", P)
P = P.reshape(-1, 3)
N = np.empty(n_v * 3)
mesh.vertices.foreach_get("normal", N)
N = N.reshape(-1, 3)
col_attr = mesh.color_attributes["Col"]
C = np.empty(len(col_attr.data) * 4)
col_attr.data.foreach_get("color", C)
C = C.reshape(-1, 4)[:, :3]
if col_attr.domain == "CORNER":
    per_vert = np.zeros((n_v, 3))
    idx = np.empty(len(mesh.loops), dtype=np.int64)
    mesh.loops.foreach_get("vertex_index", idx)
    per_vert[idx] = C
    C = per_vert

soft = np.empty(n_v)
blotch = np.empty(n_v)
vein = np.empty(n_v)
crust_n = np.empty(n_v)
for i in range(n_v):
    p = Vector(P[i])
    soft[i] = noise.noise(p * 3.1)
    blotch[i] = noise.noise(p * 7.5 + Vector((3, 1, 9)))
    ridge = 1.0 - abs(noise.noise(p * 3.6 + Vector((11, 4, 2)) + 0.25 * noise.noise_vector(p * 2.0)))
    vein[i] = ridge
    crust_n[i] = noise.noise(p * 1.25 + Vector((7, 7, 7))) + 0.35 * noise.noise(p * 5.0)
vein = np.clip((vein - 0.90) / 0.10, 0, 1) ** 1.5 * smooth(-0.3, 0.2, blotch + soft)
crust = smooth(0.10, 0.38, crust_n) * smooth(0.15, 0.75, N[:, 2])
dist = np.linalg.norm(P - np.array(CORE), axis=1)
window = smooth(1.35, 0.55, dist)
lum = C @ np.array([0.3, 0.55, 0.15])
honey = np.clip((lum - np.percentile(lum, 35)) / (np.percentile(lum, 97) - np.percentile(lum, 35) + 1e-6), 0, 1)

color = C * (0.85 + 0.45 * soft[:, None]) * (0.9 + 0.25 * blotch[:, None])
color = color * (1 - 0.45 * honey[:, None]) + honey[:, None] * np.array([0.10, 0.03, 0.004])
color = color * (1 - 0.9 * crust[:, None]) + crust[:, None] * np.array([0.012, 0.009, 0.007])
color = color + (vein * (1 - crust))[:, None] * np.array([0.60, 0.10, 0.012])
color = color + (window * (1 - crust))[:, None] * np.array([0.20, 0.045, 0.004])
color = np.clip(color, 0, 1)

alpha = 1.0 - (0.66 * window + 0.30 * honey * (1 - window))
alpha = alpha + (1 - alpha) * crust
alpha = np.maximum(alpha, vein * 0.92)
alpha = alpha + (1 - alpha) * smooth(0.16, 0.04, P[:, 2])  # the skirt on the ground is solid
alpha = np.where(alpha > 0.9, 1.0, np.clip(alpha, 0.30, 1.0))
rough = np.clip(0.20 + 0.55 * crust + 0.10 * soft - 0.10 * vein + 0.08 * blotch, 0.08, 0.9)


def set_attr(name, rgb):
    attr = mesh.color_attributes.get(name) or mesh.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    attr.data.foreach_set("color", np.concatenate([rgb, np.ones((n_v, 1))], axis=1).ravel())


set_attr("BakeCol", color)
set_attr("BakeMask", np.stack([alpha, rough, crust], axis=1))

# ---------------------------------------------------------------- 2. unwrap the game body, park the strands in a strip
only(lod0)
while lod0.data.uv_layers:
    lod0.data.uv_layers.remove(lod0.data.uv_layers[0])
lod0.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(84), island_margin=0.008)
bpy.ops.object.mode_set(mode="OBJECT")
uv = np.empty(len(lod0.data.loops) * 2)
lod0.data.uv_layers[0].data.foreach_get("uv", uv)
uv = uv.reshape(-1, 2)
uv[:, 1] = STRIP + 0.01 + uv[:, 1] * (1 - STRIP - 0.01)
lod0.data.uv_layers[0].data.foreach_set("uv", uv.ravel())

while strands.data.uv_layers:
    strands.data.uv_layers.remove(strands.data.uv_layers[0])
layer = strands.data.uv_layers.new(name="UVMap")
zs = [v.co.z for v in strands.data.vertices]
z0, z1 = min(zs), max(zs)
for loop in strands.data.loops:
    v = strands.data.vertices[loop.vertex_index]
    layer.data[loop.index].uv = (0.02 + 0.96 * (v.co.z - z0) / (z1 - z0), STRIP * 0.5)

# ---------------------------------------------------------------- 3. bake from the sculpt
def image(name, non_color):
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color" if non_color else "Linear Rec.709"
    return img


def source_material(attr_name, bump):
    name = "BlobBake_" + (attr_name or "normal")
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if bump:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        pores = nt.nodes.new("ShaderNodeTexVoronoi")
        pores.inputs["Scale"].default_value = 46
        wrinkle = nt.nodes.new("ShaderNodeTexNoise")
        wrinkle.inputs["Scale"].default_value = 15
        wrinkle.inputs["Detail"].default_value = 6
        mix = nt.nodes.new("ShaderNodeMath")
        mix.operation = "MULTIPLY_ADD"
        mix.inputs[1].default_value = 0.55
        nt.links.new(pores.outputs["Distance"], mix.inputs[0])
        nt.links.new(wrinkle.outputs[0], mix.inputs[2])
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = 0.55
        b.inputs["Distance"].default_value = 0.02
        nt.links.new(mix.outputs[0], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
        nt.links.new(bsdf.outputs[0], out.inputs[0])
    else:
        a = nt.nodes.new("ShaderNodeAttribute")
        a.attribute_type = "GEOMETRY"
        a.attribute_name = attr_name
        e = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(a.outputs["Color"], e.inputs["Color"])
        nt.links.new(e.outputs[0], out.inputs[0])
    return mat


game = bpy.data.materials.get("Blob_Game") or bpy.data.materials.new("Blob_Game")
game.use_nodes = True
nt = game.node_tree
nt.nodes.clear()
g_out = nt.nodes.new("ShaderNodeOutputMaterial")
g_bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
nt.links.new(g_bsdf.outputs[0], g_out.inputs[0])
target = nt.nodes.new("ShaderNodeTexImage")
lod0.data.materials.clear()
lod0.data.materials.append(game)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
old_high_mat = high.data.materials[0]
floor = bpy.data.objects.get("BlobStage_Floor")
baked = {}
for key, kind, attr_name, samples in (("color", "EMIT", "BakeCol", 2), ("mask", "EMIT", "BakeMask", 2), ("normal", "NORMAL", None, 8), ("ao", "AO", None, 48)):
    img = image("BlobBake_" + key, key != "color")
    target.image = img
    nt.nodes.active = target
    high.data.materials[0] = source_material(attr_name, kind == "NORMAL") if kind != "AO" else old_high_mat
    scene.cycles.samples = samples
    only(lod0, high)
    bpy.context.view_layer.objects.active = lod0
    bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=0.05, max_ray_distance=0.16, margin=10, use_clear=True)
    px = np.empty(SIZE * SIZE * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    baked[key] = px.reshape(SIZE, SIZE, 4).copy()
high.data.materials[0] = old_high_mat
high.hide_render = True
high.hide_set(True)

# ---------------------------------------------------------------- 4. compose the maps
ao = baked["ao"][:, :, 0:1]
rgb = np.clip(baked["color"][:, :, :3] * (0.45 + 0.55 * ao), 0, 1) ** 1.5 * np.array([0.62, 0.34, 0.17])  # resin is dark amber; keep only the hot spots bright
a = baked["mask"][:, :, 0:1].copy()
r = baked["mask"][:, :, 1:2].copy()
nrm = baked["normal"][:, :, :3].copy()
rows = int(SIZE * STRIP)
u = np.linspace(0, 1, SIZE)[None, :, None]
rgb[:rows] = np.array([0.20, 0.055, 0.008]) * (0.6 + 0.9 * np.sin(u * 9.0) ** 2)
a[:rows] = 1.0
r[:rows] = 0.14
nrm[:rows] = np.array([0.5, 0.5, 1.0])


def srgb(x):
    return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(np.maximum(x, 1e-9), 1 / 2.4) - 0.055)


maps = {
    "blob_color": np.concatenate([srgb(rgb), a], axis=2),
    "blob_normal": np.concatenate([nrm, np.ones_like(a)], axis=2),
    "blob_rough": np.concatenate([r, r, r, np.ones_like(a)], axis=2),
}
for name, data in maps.items():
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(name, SIZE, SIZE, alpha=True)
    img.colorspace_settings.name = "Non-Color"  # values are already display-ready bytes
    img.pixels.foreach_set(np.clip(data, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(TEX, name + ".png")
    img.file_format = "PNG"
    img.save()
    half = np.clip(data.reshape(SIZE // 2, 2, SIZE // 2, 2, 4).mean(axis=(1, 3)), 0, 1)
    (half[::-1] * 255 + 0.5).astype(np.uint8).tofile(os.path.join(TEX, name + "_512.bin"))
bpy.data.images["blob_color"].colorspace_settings.name = "sRGB"

# the game material, for Blender previews and the export
for node in [n for n in nt.nodes if n not in (g_out, g_bsdf)]:
    nt.nodes.remove(node)
t_col = nt.nodes.new("ShaderNodeTexImage")
t_col.image = bpy.data.images["blob_color"]
t_nrm = nt.nodes.new("ShaderNodeTexImage")
t_nrm.image = bpy.data.images["blob_normal"]
t_rgh = nt.nodes.new("ShaderNodeTexImage")
t_rgh.image = bpy.data.images["blob_rough"]
nmap = nt.nodes.new("ShaderNodeNormalMap")
nt.links.new(t_col.outputs["Color"], g_bsdf.inputs["Base Color"])
nt.links.new(t_col.outputs["Alpha"], g_bsdf.inputs["Alpha"])
nt.links.new(t_rgh.outputs["Color"], g_bsdf.inputs["Roughness"])
nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
nt.links.new(nmap.outputs["Normal"], g_bsdf.inputs["Normal"])
strands.data.materials.clear()
strands.data.materials.append(game)

# ---------------------------------------------------------------- 5. opaque / see-through faces, and the far levels
tree = kdtree.KDTree(n_v)
for i in range(n_v):
    tree.insert(P[i], i)
tree.balance()


def mark_gel(obj):
    m = obj.data
    va = [alpha[tree.find(v.co)[1]] for v in m.vertices]
    attr = m.attributes.get("gel") or m.attributes.new("gel", "INT", "FACE")
    count = 0
    for poly in m.polygons:
        see = min(va[i] for i in poly.vertices) < 0.999
        attr.data[poly.index].value = 1 if see else 0
        count += see
    return count


def limit_weights(obj):
    for v in obj.data.vertices:
        gs = sorted(((g.group, g.weight) for g in v.groups), key=lambda g: -g[1])
        total = sum(w for _, w in gs[:4]) or 1.0
        for group, _ in gs[4:]:
            obj.vertex_groups[group].remove([v.index])
        for group, w in gs[:4]:
            obj.vertex_groups[group].add([v.index], w / total, "REPLACE")


def reduced(name, triangles):
    old = bpy.data.objects.get(name)
    if old:
        old_mesh = old.data
        bpy.data.objects.remove(old)
        if old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)
    obj = lod0.copy()
    obj.data = lod0.data.copy()
    obj.name = name
    obj.data.name = name
    scene.collection.objects.link(obj) if not lod0.users_collection else lod0.users_collection[0].objects.link(obj)
    mod = obj.modifiers.new("Reduce", "DECIMATE")
    mod.ratio = triangles / len(lod0.data.polygons)
    mod.delimit = {"UV"}
    only(obj)
    bpy.ops.object.modifier_move_to_index(modifier="Reduce", index=0)
    bpy.ops.object.modifier_apply(modifier="Reduce")
    limit_weights(obj)
    obj.hide_render = True
    obj.hide_set(True)
    return obj


gel0 = mark_gel(lod0)
lod1 = reduced("Blob_LOD1", 1500)
lod2 = reduced("Blob_LOD2", 520)
report = {"core": [round(c, 3) for c in CORE]}
for obj in (lod0, lod1, lod2):
    report[obj.name] = {"triangles": len(obj.data.polygons), "see_through": mark_gel(obj),
                        "max_influences": max(len(v.groups) for v in obj.data.vertices)}
only(lod0)
result = report
