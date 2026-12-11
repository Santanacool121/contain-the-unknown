"""Phase 8B: studio lighting and review renders for the Blob.
Set SHOTS before running, e.g. SHOTS = [("high", "blob_high_01", (6.2, -4.6, 1.7), (0.1, 0, 0.85))]
"""
import os

import bpy
from mathutils import Vector

scene = bpy.data.scenes["CTU_Blob"]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "screenshots")
col = scene.collection


def obj(name, data):
    o = bpy.data.objects.get(name)
    if o is None:
        o = bpy.data.objects.new(name, data)
        col.objects.link(o)
    return o


if "BlobStage_Floor" not in bpy.data.objects:
    mesh = bpy.data.meshes.new("BlobStage_Floor")
    mesh.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    floor = obj("BlobStage_Floor", mesh)
    m = bpy.data.materials.new("BlobStage_Floor")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.022, 0.026, 0.028, 1)
    b.inputs["Roughness"].default_value = 0.32
    mesh.materials.append(m)
    for name, kind, loc, energy, color, size in [
        ("BlobStage_Key", "AREA", (4.5, -5.5, 5.5), 520, (0.80, 0.90, 1.0), 4.0),
        ("BlobStage_Rim", "AREA", (-5.5, 4.5, 3.2), 1500, (0.45, 0.85, 0.95), 3.0),
        ("BlobStage_Fill", "AREA", (5.0, 5.0, 1.2), 160, (1.0, 0.75, 0.5), 5.0),
    ]:
        light = bpy.data.lights.new(name, kind)
        light.energy, light.color, light.size = energy, color, size
        lo = obj(name, light)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 0.8)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    glow = bpy.data.lights.new("BlobStage_CoreGlow", "POINT")
    glow.energy, glow.color, glow.shadow_soft_size = 14, (1.0, 0.35, 0.08), 0.2
    obj("BlobStage_CoreGlow", glow).location = (0.18, -0.30, 0.56)
    cam = obj("BlobStage_Cam", bpy.data.cameras.new("BlobStage_Cam"))
    cam.data.lens = 40
    scene.camera = cam
    world = bpy.data.worlds.new("BlobStage_World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.010, 0.016, 0.020, 1)
    scene.world = world

scene.render.engine = "BLENDER_EEVEE"
scene.eevee.use_raytracing = True
scene.eevee.taa_render_samples = 48
scene.render.resolution_x, scene.render.resolution_y = 1280, 800
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX" if "AgX" in [e.identifier for e in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else scene.view_settings.view_transform
bpy.context.window.scene = scene

# clay copy of the game mesh with its triangle edges drawn
if "BlobClay_LOD0" not in bpy.data.objects and "Blob_LOD0" in bpy.data.objects:
    clay = bpy.data.materials.new("BlobClay")
    clay.use_nodes = True
    clay.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.40, 0.37, 1)
    clay.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    ink = bpy.data.materials.new("BlobInk")
    ink.use_nodes = True
    ink.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.01, 0.01, 0.01, 1)
    for src in ("Blob_LOD0", "Blob_LOD1", "Blob_Strands", "Blob_Core"):
        mesh = bpy.data.objects[src].data.copy()
        mesh.materials.clear()
        mesh.materials.append(clay)
        o = obj("BlobClay_" + src[5:], mesh)
        mesh2 = mesh.copy()
        mesh2.materials.clear()
        mesh2.materials.append(ink)
        w = obj("BlobClay_" + src[5:] + "_Wire", mesh2)
        mod = w.modifiers.new("w", "WIREFRAME")
        mod.thickness = 0.007
        mod.use_replace = True

SETS = {
    "clay0": ["BlobClay_LOD0", "BlobClay_LOD0_Wire", "BlobClay_Strands", "BlobClay_Strands_Wire", "BlobClay_Core", "BlobClay_Core_Wire"],
    "clay1": ["BlobClay_LOD1", "BlobClay_LOD1_Wire", "BlobClay_Strands", "BlobClay_Strands_Wire"],
    "rear": ["BlobPose_rear_Blob_LOD0", "BlobPose_rear_Blob_Strands", "BlobPose_rear_Blob_Core"],
    "surge": ["BlobPose_surge_Blob_LOD0", "BlobPose_surge_Blob_Strands", "BlobPose_surge_Blob_Core"],
    "wrench": ["BlobPose_wrench_Blob_LOD0", "BlobPose_wrench_Blob_Strands", "BlobPose_wrench_Blob_Core"],
    "high": ["Blob_High", "Blob_Strands", "Blob_Core"],
    "lod0": ["Blob_LOD0", "Blob_Strands", "Blob_Core"],
    "lod1": ["Blob_LOD1", "Blob_Strands", "Blob_Core"],
}


def shoot(which, name, cam_at, look_at, lens=40):
    show = SETS.get(which, which)
    for o in [x for x in scene.objects if x is not None]:
        if o.name.startswith("Blob") and not o.name.startswith("BlobStage"):
            o.hide_render = o.name not in show
    cam = scene.camera
    cam.data.lens = lens
    cam.location = cam_at
    cam.rotation_euler = (Vector(look_at) - Vector(cam_at)).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    return scene.render.filepath


result = {"files": [shoot(*s) for s in globals().get("SHOTS", [])]}
