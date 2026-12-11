"""Phase 8B: skeleton, weights, poses and export for the Blob.

Roblox skinned meshes move bones by position and rotation only (no bone scale)
and blend at most four bones per vertex, so the rig is built to that rule:
13 bones, four influences per vertex, and squash and stretch done by moving
bones apart instead of scaling them.

Run after build_blob.py. Writes sandbox/blender/blob_export.json.
"""
import json
import math
import os

import bpy
from mathutils import Euler, Vector

scene = bpy.data.scenes["CTU_Blob"]
col = scene.collection
HERE = os.path.dirname(os.path.abspath(__file__))
bpy.context.window.scene = scene

# name: (position, parent, falloff radius)
BONES = {
    "Root": ((0, 0, 0.0), None, 0.9),
    "Belly": ((-0.30, 0.00, 0.40), "Root", 0.75),
    "Hump": ((-0.62, 0.28, 1.00), "Belly", 0.55),
    "Rear": ((-1.35, -0.20, 0.55), "Belly", 0.60),
    "Core": ((0.18, -0.30, 0.56), "Belly", 0.42),
    "LobeA": ((1.35, 0.95, 0.10), "Root", 0.60),
    "LobeB": ((-1.25, 1.45, 0.10), "Root", 0.55),
    "LobeC": ((-2.05, -0.70, 0.10), "Root", 0.55),
    "LobeD": ((0.45, -1.30, 0.10), "Root", 0.50),
    "Arch1": ((-0.45, 0.05, 1.62), "Hump", 0.42),
    "Arch2": ((0.45, -0.20, 2.00), "Arch1", 0.40),
    "Arch3": ((1.28, -0.36, 1.45), "Arch2", 0.40),
    "Arch4": ((1.58, -0.46, 0.25), "Arch3", 0.48),
}

old = bpy.data.objects.get("Blob_Rig")
if old:
    bpy.data.objects.remove(old, do_unlink=True)
arm = bpy.data.armatures.new("Blob_Rig")
rig = bpy.data.objects.new("Blob_Rig", arm)
col.objects.link(rig)
bpy.context.view_layer.objects.active = rig
with bpy.context.temp_override(active_object=rig, object=rig, selected_objects=[rig]):
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (pos, parent, _) in BONES.items():
        b = arm.edit_bones.new(name)
        b.head = pos
        b.tail = Vector(pos) + Vector((0, 0.25, 0))  # +Y with no roll: bone axes match world axes
        b.roll = 0.0
    for name, (pos, parent, _) in BONES.items():
        if parent:
            arm.edit_bones[name].parent = arm.edit_bones[parent]
            arm.edit_bones[name].use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")

SKINNED = ["Blob_LOD0", "Blob_LOD1", "Blob_Strands", "Blob_Core", "Blob_High"]
names = list(BONES)


def weights_for(p, is_pod):
    if is_pod:
        return [("Core", 1.0)]
    ws = []
    for name in names:
        pos, _, sigma = BONES[name]
        d = (p - Vector(pos)).length
        ws.append((name, math.exp(-((d / sigma) ** 2))))
    ws.sort(key=lambda x: -x[1])
    ws = ws[:4]
    total = sum(w for _, w in ws) or 1.0
    return [(n, w / total) for n, w in ws if w / total > 0.01]


for oname in SKINNED:
    o = bpy.data.objects[oname]
    o.vertex_groups.clear()
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    groups = {n: o.vertex_groups.new(name=n) for n in names}
    core_at = Vector(BONES["Core"][0])
    for v in o.data.vertices:
        pod = oname == "Blob_Core" and (v.co - core_at).length < 0.42
        for n, w in weights_for(v.co, pod):
            groups[n].add([v.index], w, "REPLACE")
    mod = o.modifiers.new("Rig", "ARMATURE")
    mod.object = rig
    o.parent = rig

# pose: bone -> (move, rotate in degrees)
POSES = {
    "rest": {},
    "rear": {
        "Belly": ((-0.15, 0, 0.14), (0, 0, 0)), "Hump": ((-0.05, 0, 0.42), (0, -10, 0)),
        "Arch1": ((0, 0, 0.10), (0, -10, 0)), "Arch2": ((0, 0, 0), (0, -12, 4)),
        "Arch3": ((0, 0, 0), (0, -16, 0)), "Arch4": ((0, 0, 0), (0, -22, 0)),
        "LobeA": ((-0.42, -0.28, 0.04), (0, 0, 0)), "LobeD": ((-0.20, 0.30, 0.04), (0, 0, 0)),
        "Rear": ((-0.22, 0, 0.10), (0, 0, 0)), "Core": ((-0.10, 0.05, 0.30), (0, 0, 40)),
    },
    "surge": {
        "Belly": ((0.34, 0, -0.14), (0, 0, 0)), "Hump": ((0.42, -0.12, -0.42), (0, 14, 0)),
        "Arch1": ((0.10, 0, -0.16), (0, 10, 0)), "Arch2": ((0.20, 0, -0.26), (0, 8, 0)),
        "Arch3": ((0.22, 0, -0.10), (0, -6, 0)), "Arch4": ((0.30, 0, 0.05), (0, -12, 0)),
        "LobeA": ((0.85, 0.30, 0), (0, 0, 10)), "LobeD": ((0.62, -0.42, 0), (0, 0, -10)),
        "LobeB": ((-0.05, 0.42, 0), (0, 0, 0)), "LobeC": ((0.38, 0.05, 0), (0, 0, 0)),
        "Rear": ((0.46, 0, -0.14), (0, 0, 0)), "Core": ((0.48, 0.05, -0.16), (0, 0, -30)),
    },
    "wrench": {
        "Belly": ((-0.10, 0.12, 0.02), (0, 0, 14)), "Hump": ((-0.22, 0.20, 0.08), (0, 0, 30)),
        "Arch1": ((0, 0, 0), (22, 0, -26)), "Arch2": ((0, 0, 0), (24, 6, 0)),
        "Arch3": ((0, 0, 0), (10, -14, 0)), "Arch4": ((0, 0.1, 0.1), (0, -18, 0)),
        "LobeA": ((0.20, 0.52, 0), (0, 0, 18)), "LobeB": ((-0.42, 0.30, 0), (0, 0, 0)),
        "LobeC": ((-0.52, -0.30, 0), (0, 0, 0)), "LobeD": ((-0.25, -0.20, 0), (0, 0, 0)),
        "Core": ((-0.26, 0.22, 0.26), (30, 0, 80)),
    },
}


def apply_pose(pose):
    for pb in rig.pose.bones:
        move, rot = POSES[pose].get(pb.name, ((0, 0, 0), (0, 0, 0)))
        pb.rotation_mode = "XYZ"
        pb.location = move
        pb.rotation_euler = Euler([math.radians(a) for a in rot])
    bpy.context.view_layer.update()


# a held-pose action: the Blob snaps between poses and holds them (stepped keys)
action = bpy.data.actions.get("Blob_Snap") or bpy.data.actions.new("Blob_Snap")
rig.animation_data_create()
rig.animation_data.action = action
for frame, pose in [(1, "rest"), (24, "rear"), (40, "rear"), (46, "surge"), (70, "wrench"), (78, "rest")]:
    apply_pose(pose)
    for pb in rig.pose.bones:
        pb.keyframe_insert("location", frame=frame)
        pb.keyframe_insert("rotation_euler", frame=frame)


def snapshot(o):
    """Evaluated (posed) positions and normals."""
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    pos = [[round(c, 3) for c in v.co] for v in me.vertices]
    nor = [[round(c, 2) for c in v.normal] for v in me.vertices]
    ev.to_mesh_clear()
    return pos, nor


export = {"bones": {n: {"at": list(BONES[n][0]), "parent": BONES[n][1]} for n in names}, "meshes": {}, "poses": {}}
rig.animation_data.action = None
for oname in ("Blob_LOD0", "Blob_LOD1", "Blob_Strands", "Blob_Core"):
    o = bpy.data.objects[oname]
    me = o.data
    colors = me.color_attributes["Col"].data
    faces = []
    for p in me.polygons:
        vs = list(p.vertices)
        for i in range(1, len(vs) - 1):
            faces.append([vs[0], vs[i], vs[i + 1]])
    export["meshes"][oname] = {"c": [[round(c, 3) for c in colors[i].color[:3]] for i in range(len(me.vertices))], "f": faces}
for pose in POSES:
    apply_pose(pose)
    export["poses"][pose] = {}
    for oname in export["meshes"]:
        pos, nor = snapshot(bpy.data.objects[oname])
        export["poses"][pose][oname] = {"v": pos, "n": nor}
with open(os.path.join(HERE, "blob_export.json"), "w") as f:
    json.dump(export, f, separators=(",", ":"))

# static copies of each pose for a pose sheet (LOD0 game mesh)
for o in [x for x in scene.objects if x and x.name.startswith("BlobPose_")]:
    bpy.data.objects.remove(o, do_unlink=True)
for i, pose in enumerate(["rear", "surge", "wrench"]):
    apply_pose(pose)
    for oname in ("Blob_LOD0", "Blob_Strands", "Blob_Core"):
        src = bpy.data.objects[oname]
        mesh = bpy.data.meshes.new_from_object(src.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        c = bpy.data.objects.new(f"BlobPose_{pose}_{oname}", mesh)
        col.objects.link(c)
        c.location = (0, 0, 0)
        c["pose"] = pose
apply_pose("rest")
bpy.ops.wm.save_mainfile()

max_inf = 0
lod0 = bpy.data.objects["Blob_LOD0"]
for v in lod0.data.vertices:
    max_inf = max(max_inf, len(v.groups))
result = {"bones": len(names), "max_influences": max_inf, "poses": list(POSES), "action": action.name,
          "export_bytes": os.path.getsize(os.path.join(HERE, "blob_export.json"))}
