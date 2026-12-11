"""Phase 8A sandbox: builds a temporary, original test creature ("Tidewick").

A low, six-legged shell-walker: ribbed carapace, a row of amber light sacs on
its back, a hooked tail and two feelers. Made from scratch with primitives,
curves and modifiers. It is a tool test, not a game anomaly.

Run inside Blender (MCP execute_blender_code, or
`blender --background --python sandbox/blender/build_creature.py`).
"""
import math
import random

import bpy
from mathutils import Vector

COLLECTION = "CTU_Sandbox_Tidewick"
random.seed(8)


def reset():
    old = bpy.data.collections.get(COLLECTION)
    if old:
        for obj in list(old.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(old)
    col = bpy.data.collections.new(COLLECTION)
    bpy.context.scene.collection.children.link(col)
    return col


def material(name, color, roughness=0.6, metallic=0.0, emission=None, strength=0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def link(obj, col, mat=None, smooth=True):
    for other in list(obj.users_collection):
        other.objects.unlink(obj)
    col.objects.link(obj)
    if mat and hasattr(obj.data, "materials"):
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    if smooth and obj.type == "MESH":
        for poly in obj.data.polygons:
            poly.use_smooth = True
    return obj


def sphere(name, location, scale, segments=32, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    return obj


def tube(name, points, radius, col, mat, taper=0.35):
    """A bevelled curve through `points`, thinner at the far end."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for i, p in enumerate(points):
        spline.points[i].co = (*p, 1.0)
        t = i / max(1, len(points) - 1)
        spline.points[i].radius = 1.0 - (1.0 - taper) * t
    spline.use_endpoint_u = True
    spline.order_u = min(4, len(points))
    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def build():
    col = reset()
    shell = material("TW_Shell", (0.045, 0.06, 0.075), roughness=0.35, metallic=0.2)
    hide = material("TW_Hide", (0.11, 0.085, 0.07), roughness=0.8)
    sac = material("TW_Sac", (0.9, 0.45, 0.08), roughness=0.25, emission=(1.0, 0.5, 0.1), strength=6.0)
    eye = material("TW_Eye", (0.02, 0.02, 0.02), roughness=0.05, emission=(0.9, 0.95, 1.0), strength=1.5)

    # Body: a long flattened ellipsoid with a noisy surface.
    body = link(sphere("TW_Body", (0, 0, 1.0), (1.75, 0.95, 0.62), 48, 24), col, hide)
    tex = bpy.data.textures.get("TW_Noise") or bpy.data.textures.new("TW_Noise", "CLOUDS")
    tex.noise_scale = 0.55
    disp = body.modifiers.new("Lumps", "DISPLACE")
    disp.texture = tex
    disp.strength = 0.16

    # Carapace: overlapping ribbed plates along the back.
    plates = 7
    for i in range(plates):
        t = i / (plates - 1)
        x = -1.35 + 2.7 * t
        width = 0.55 + 0.6 * math.sin(math.pi * (0.15 + 0.7 * t))
        plate = sphere(f"TW_Plate{i}", (x, 0, 1.28 + 0.16 * math.sin(math.pi * t)), (0.36, width, 0.34), 32, 12)
        plate.rotation_euler = (0, math.radians(-14 + 10 * t), 0)
        link(plate, col, shell)
        solid = plate.modifiers.new("Edge", "BEVEL")
        solid.width = 0.02
        # Keep only the upper half so each plate reads as a shell segment.
        bpy.context.view_layer.objects.active = plate
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.bisect(plane_co=(x, 0, 1.12), plane_no=(0, 0, 1), clear_inner=True, use_fill=True)
        bpy.ops.object.mode_set(mode="OBJECT")

    # Light sacs: amber bulbs between the plates, bigger in the middle.
    for i in range(plates - 1):
        t = (i + 0.5) / (plates - 1)
        x = -1.35 + 2.7 * t
        size = 0.1 + 0.11 * math.sin(math.pi * t)
        for side in (-1, 1):
            link(sphere(f"TW_Sac{i}_{side}", (x, side * 0.3, 1.58 + 0.14 * math.sin(math.pi * t)), (size, size, size * 1.25), 20, 10), col, sac)

    # Head: a blunt wedge with four small pale eyes and two feelers.
    head = link(sphere("TW_Head", (1.85, 0, 0.92), (0.5, 0.52, 0.36), 32, 16), col, shell)
    head.rotation_euler = (0, math.radians(12), 0)
    for side in (-1, 1):
        for j, (dx, dz, r) in enumerate(((0.36, 0.1, 0.055), (0.24, 0.2, 0.04))):
            link(sphere(f"TW_Eye{j}_{side}", (1.85 + dx, side * (0.26 + 0.1 * j), 0.92 + dz), (r, r, r), 16, 8), col, eye)
        tube(f"TW_Feeler{side}", [(2.2, side * 0.2, 0.9), (2.7, side * 0.45, 1.15), (3.1, side * 0.75, 1.0), (3.35, side * 0.9, 0.6)], 0.035, col, hide, taper=0.2)

    # Legs: three pairs, each a knee-up arc ending in a point.
    for i, x in enumerate((1.05, 0.0, -1.05)):
        sweep = (0.35, 0.0, -0.35)[i]
        for side in (-1, 1):
            tube(
                f"TW_Leg{i}_{side}",
                [
                    (x, side * 0.7, 0.9),
                    (x + sweep * 0.5, side * 1.35, 1.45),
                    (x + sweep, side * 1.95, 0.95),
                    (x + sweep * 1.2, side * 2.15, 0.02),
                ],
                0.12,
                col,
                shell,
                taper=0.18,
            )

    # Tail: rises, curls forward and ends in a hook with one last sac.
    tube("TW_Tail", [(-1.6, 0, 1.0), (-2.4, 0, 1.2), (-3.0, 0, 1.9), (-2.9, 0, 2.7), (-2.3, 0, 2.95), (-1.95, 0, 2.6)], 0.2, col, hide, taper=0.25)
    link(sphere("TW_TailSac", (-1.95, 0, 2.5), (0.17, 0.17, 0.22), 20, 10), col, sac)

    return col


def stage(col):
    """Ground, three lights and a camera for the review render."""
    scene = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    ground = link(bpy.context.active_object, col, material("TW_Ground", (0.02, 0.025, 0.025), roughness=0.9), smooth=False)
    ground.name = "TW_Ground"

    def light(name, kind, location, energy, color, size=2.0):
        data = bpy.data.lights.new(name, kind)
        data.energy = energy
        data.color = color
        if kind == "AREA":
            data.size = size
        obj = bpy.data.objects.new(name, data)
        obj.location = location
        col.objects.link(obj)
        direction = Vector((0, 0, 1.0)) - Vector(location)
        obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return obj

    light("TW_Key", "AREA", (4.5, -5.0, 5.5), 900, (0.62, 0.78, 1.0), 4.0)
    light("TW_Rim", "AREA", (-5.0, 4.5, 3.0), 500, (0.25, 0.9, 0.8), 3.0)
    light("TW_Fill", "POINT", (0.0, -3.0, 0.6), 40, (1.0, 0.6, 0.3))

    cam_data = bpy.data.cameras.new("TW_Camera")
    cam_data.lens = 45
    cam = bpy.data.objects.new("TW_Camera", cam_data)
    cam.location = (6.4, -6.6, 3.3)
    cam.rotation_euler = (Vector((-0.2, 0, 1.25)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
    col.objects.link(cam)
    scene.camera = cam

    world = scene.world or bpy.data.worlds.new("World")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.006, 0.01, 0.012, 1.0)
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720


col = build()
stage(col)
meshes = [o for o in col.objects if o.type == "MESH"]
result = {
    "collection": col.name,
    "objects": len(col.objects),
    "meshes": len(meshes),
    "curves": len([o for o in col.objects if o.type == "CURVE"]),
    "polygons": sum(len(o.data.polygons) for o in meshes),
    "materials": sorted({m.name for o in col.objects if hasattr(o.data, "materials") for m in o.data.materials if m}),
}
print(result)
