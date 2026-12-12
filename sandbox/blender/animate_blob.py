"""Phase 8B: the Pitch Blob's animations, and the export the Roblox sandbox reads.

Run after texture_blob.py. Four actions on Blob_Rig, bones moved and turned only (no scale):
  Blob_Idle     4.0 s loop   slow breathing, creeping lobes, one sharp twitch that holds
  Blob_Crawl    2.4 s loop   front lobes reach, body heaves after them, rear snaps up
  Blob_Flee     1.0 s loop   flattened, arch torn out of the ground and whipping behind
  Blob_Capture  5.0 s once   rears, thrashes, then is drawn in on its core and goes dim
Writes sandbox/blender/blob_rig_export.json: meshes with UVs, weights and opaque/see-through
split, the bones, and every animation sampled at 24 frames a second in Roblox axes and studs.
"""
import json
import math
import os

import bpy
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else bpy.path.abspath("//")
SCALE = 2.2  # studs per metre
FPS = 24
scene = bpy.data.scenes["CTU_Blob"]
bpy.context.window.scene = scene
rig = bpy.data.objects["Blob_Rig"]
rig.data.pose_position = "POSE"
BONES = [b.name for b in rig.data.bones]
TAU = math.tau


def s(x):
    return math.sin(TAU * x)


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def snap(p):
    """0..1..0 over one cycle: up fast (first quarter), down slowly."""
    p %= 1.0
    return smooth(0, 0.25, p) if p < 0.25 else 1 - smooth(0.25, 1.0, p)


def stepped(t, rate):
    return math.floor(t * rate) / rate


def blank():
    return {name: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0] for name in BONES}  # x y z move (m), x y z turn (degrees)


def idle(t):
    p, q = t / 4.0, stepped(t, 8) / 4.0
    b = blank()
    b["Belly"] = [0, 0, 0.035 * s(p), 0, 1.5 * s(p + 0.1), 0]
    b["Hump"] = [0, 0, 0.05 * s(p - 0.15), 2.5 * s(2 * p), 0, 0]
    b["Rear"] = [-0.06 * s(p - 0.3), 0, 0.03 * s(p - 0.25), 0, 0, 0]
    b["Core"] = [0.05 * s(p), 0.04 * s(2 * p + 0.2), 0.05 * s(p + 0.25), 0, 0, 8 * s(p)]
    twitch = smooth(2.60, 2.72, t) * (1 - smooth(3.2, 3.8, t))
    b["Arch1"] = [0, 0, 0, 0, 2 * s(p), 0]
    b["Arch2"] = [0, 0, 0, 3 * s(p + 0.2), 0, -8 * twitch]
    b["Arch3"] = [0, 0, 0, 14 * twitch, 3 * s(p + 0.4), 0]
    b["Arch4"] = [0.04 * s(p + 0.5), 0, 0, 0, 0, 0]
    b["LobeA"] = [0.10 * s(q), 0.06 * s(q + 0.1), 0, 0, 0, 0]
    b["LobeB"] = [-0.08 * s(q + 0.35), 0.09 * s(q + 0.4), 0, 0, 0, 0]
    b["LobeC"] = [-0.10 * s(q + 0.6), -0.05 * s(q + 0.65), 0, 0, 0, 0]
    b["LobeD"] = [0.07 * s(q + 0.8), -0.09 * s(q + 0.85), 0, 0, 0, 0]
    beat = math.exp(-((t % 2.0) / 0.12) ** 2) + 0.7 * math.exp(-(((t % 2.0) - 0.3) / 0.12) ** 2)
    return b, 0.75 + 0.5 * beat


def crawl(t):
    p = t / 2.4
    b = blank()
    b["LobeA"] = [0.42 * snap(p), 0.05 * s(p), 0, 0, 0, 0]
    b["LobeD"] = [0.42 * snap(p - 0.12), -0.05 * s(p), 0, 0, 0, 0]
    b["LobeB"] = [-0.36 * (1 - snap(p + 0.40)), 0, 0, 0, 0, 0]
    b["LobeC"] = [-0.36 * (1 - snap(p + 0.30)), 0, 0, 0, 0, 0]
    b["Belly"] = [0, 0, 0.10 * snap(p - 0.22), 0, 6 * s(p - 0.2), 0]
    b["Hump"] = [0.12 * s(p - 0.3), 0, 0.14 * snap(p - 0.3), 0, 0, 4 * s(p)]
    b["Rear"] = [-0.22 * (1 - snap(p + 0.35)), 0, 0.05 * snap(p + 0.35), 0, 0, 0]
    b["Arch1"] = [0, 0, 0, 0, 5 * s(p), 0]
    b["Arch2"] = [0, 0, 0, 0, 7 * s(p - 0.1), 0]
    b["Arch3"] = [0, 0, 0, 0, -9 * s(p - 0.2), 0]
    b["Arch4"] = [0.30 * snap(p - 0.05) - 0.1, 0, 0.20 * snap(p - 0.05) ** 2, 0, 0, 0]
    b["Core"] = [-0.12 * s(p - 0.1), 0, 0.05 * s(2 * p), 0, 0, 15 * s(p)]
    return b, 0.9 + 0.25 * snap(p - 0.2)


def flee(t):
    p = t / 1.0
    b = blank()
    b["Belly"] = [0, 0, -0.14 + 0.05 * s(2 * p), 0, 5, 0]
    b["Hump"] = [0.20, 0, -0.20 + 0.06 * s(2 * p + 0.2), 0, 8, 0]
    b["LobeA"] = [0.50 * snap(p), 0.10 * s(2 * p), 0, 0, 0, 0]
    b["LobeD"] = [0.50 * snap(p + 0.5), -0.10 * s(2 * p), 0, 0, 0, 0]
    b["LobeB"] = [-0.40 * (1 - snap(p + 0.25)), 0, 0, 0, 0, 0]
    b["LobeC"] = [-0.40 * (1 - snap(p + 0.75)), 0, 0, 0, 0, 0]
    b["Rear"] = [-0.15 + 0.1 * s(2 * p), 0, -0.05, 0, 0, 0]
    b["Arch1"] = [0, 0, 0, 0, -14 + 8 * s(2 * p), 0]
    b["Arch2"] = [0, 0, 0, 0, -10 + 10 * s(2 * p - 0.15), 0]
    b["Arch3"] = [0, 0, 0, 0, 0, 14 * s(2 * p - 0.3)]
    b["Arch4"] = [-0.3, 0, 0.26 + 0.08 * s(2 * p), 0, 0, 0]
    b["Core"] = [-0.30 + 0.04 * s(6 * p), 0.04 * s(5 * p), -0.05, 0, 0, 30 * s(3 * p)]
    return b, 1.3 + 0.3 * s(4 * p)


REST_XY = {name: Vector(rig.data.bones[name].head_local.xy) for name in ("LobeA", "LobeB", "LobeC", "LobeD")}


def capture(t):
    b = blank()
    up = smooth(0.0, 0.5, t)
    thrash = smooth(0.8, 1.1, t) * (1 - smooth(2.6, 3.0, t))
    fold = smooth(2.6, 3.8, t)
    quiver = fold * math.exp(-max(t - 3.8, 0) * 1.6) * math.sin(TAU * 9 * t)
    j = stepped(t, 12)  # the thrash moves on held frames
    a, a2 = thrash * math.sin(TAU * 3.2 * j), thrash * math.sin(TAU * 2.1 * j + 1.0)
    rear = up * (1 - fold)
    b["Belly"] = [0, 0, 0.05 * rear - 0.15 * fold, 0, 0, 10 * a]
    b["Hump"] = [0, 0, 0.35 * rear - 0.45 * fold + 0.03 * quiver, 8 * a2, -10 * rear, 16 * a]
    b["Rear"] = [0.5 * fold, 0.1 * a, 0.1 * rear, 0, 0, 0]
    b["Arch1"] = [0, 0, 0, 0, -12 * rear + 18 * fold, 0]
    b["Arch2"] = [0, 0, 0, 22 * a, -14 * rear + 26 * fold, 0]
    b["Arch3"] = [0, 0, 0, 0, -18 * rear + 20 * fold, -26 * a2]
    b["Arch4"] = [-0.2 * rear - 0.55 * fold, 0.15 * a, 0.38 * rear + 0.08 * fold, 0, 0, 0]
    for k, name in enumerate(("LobeA", "LobeB", "LobeC", "LobeD")):
        away = REST_XY[name].normalized()
        swing = thrash * math.sin(TAU * 3.2 * j + k * 1.7)
        pull = -0.55 * fold + 0.3 * swing + 0.03 * quiver
        b[name] = [away.x * pull, away.y * pull, 0.12 * abs(swing), 0, 0, 0]
    b["Core"] = [0.06 * a, 0.06 * a2, 0.10 * rear - 0.12 * fold, 0, 0, 40 * a]
    glow = 1.0 + 0.9 * thrash * (0.5 + 0.5 * math.sin(TAU * 7 * j)) - 0.85 * smooth(3.0, 4.8, t)
    return b, max(glow, 0.12)


ANIMS = {"Idle": (idle, 4.0, True), "Crawl": (crawl, 2.4, True), "Flee": (flee, 1.0, True), "Capture": (capture, 5.0, False)}


def to_roblox_point(v):
    return [round(v.x * SCALE, 4), round(v.z * SCALE, 4), round(-v.y * SCALE, 4)]


def apply(pose):
    for pb in rig.pose.bones:
        x, y, z, rx, ry, rz = pose[pb.name]
        pb.rotation_mode = "XYZ"
        # pose values are given in the rig's own axes; bones here are unrolled, pointing along +Y
        rest = rig.data.bones[pb.name].matrix_local.to_3x3()
        pb.location = rest.inverted() @ Vector((x, y, z))
        turn = Euler((math.radians(rx), math.radians(ry), math.radians(rz))).to_matrix()
        pb.rotation_euler = (rest.inverted() @ turn @ rest).to_euler("XYZ")


rig.animation_data_create()
export_anims = {}
for name, (fn, length, loop) in ANIMS.items():
    old = bpy.data.actions.get("Blob_" + name)
    if old:
        bpy.data.actions.remove(old)
    action = bpy.data.actions.new("Blob_" + name)
    action.use_fake_user = True
    rig.animation_data.action = action
    count = int(round(length * FPS)) + (0 if loop else 1)
    frames, glows = [], []
    for f in range(count):
        pose, glow = fn(f / FPS)
        apply(pose)
        for pb in rig.pose.bones:
            pb.keyframe_insert("location", frame=f + 1)
            pb.keyframe_insert("rotation_euler", frame=f + 1)
        bpy.context.view_layer.update()
        row = []
        for bone_name in BONES:
            pb = rig.pose.bones[bone_name]
            m = pb.matrix @ rig.data.bones[bone_name].matrix_local.inverted()  # rest space -> posed space
            q = m.to_quaternion()
            row += to_roblox_point(m.to_translation()) + [round(q.x, 5), round(q.z, 5), round(-q.y, 5), round(q.w, 5)]
        frames.append(row)
        glows.append(round(glow, 3))
    export_anims[name] = {"length": length, "loop": loop, "fps": FPS, "frames": frames, "glow": glows}

apply(blank())
rig.animation_data.action = None
bpy.context.view_layer.update()
rig.data.pose_position = "REST"
bpy.context.view_layer.update()


# ---------------------------------------------------------------- meshes
def mesh_data(obj, want_uv, want_color):
    m = obj.data
    out = {"v": [to_roblox_point(v.co) for v in m.vertices],
           "n": [[round(v.normal.x, 3), round(v.normal.z, 3), round(-v.normal.y, 3)] for v in m.vertices],
           "f": [list(p.vertices) for p in m.polygons],
           "w": []}
    assert all(len(f) == 3 for f in out["f"]), obj.name
    names = [g.name for g in obj.vertex_groups]
    for v in m.vertices:
        pairs = [(BONES.index(names[g.group]), g.weight) for g in v.groups if g.weight > 0.001]
        total = sum(w for _, w in pairs) or 1.0
        out["w"].append([[i, round(w / total, 4)] for i, w in pairs] or [[0, 1.0]])
    if want_uv:
        layer = m.uv_layers[0].data
        out["uv"] = [[[round(layer[li].uv.x, 5), round(1 - layer[li].uv.y, 5)] for li in p.loop_indices] for p in m.polygons]
    if want_color:
        attr = m.color_attributes["Col"]
        cols = [[0, 0, 0]] * len(m.vertices)
        if attr.domain == "POINT":
            cols = [[round(c, 3) for c in d.color[:3]] for d in attr.data]
        else:
            for loop in m.loops:
                cols[loop.vertex_index] = [round(c, 3) for c in attr.data[loop.index].color[:3]]
        out["c"] = cols
    gel = m.attributes.get("gel")
    if gel:
        out["gel"] = [d.value for d in gel.data]
    return out


export = {
    "scale": SCALE,
    "bones": [{"name": b.name, "parent": BONES.index(b.parent.name) if b.parent else -1, "head": to_roblox_point(b.head_local)} for b in rig.data.bones],
    "meshes": {
        "Body0": mesh_data(bpy.data.objects["Blob_LOD0"], True, False),
        "Body1": mesh_data(bpy.data.objects["Blob_LOD1"], True, False),
        "Body2": mesh_data(bpy.data.objects["Blob_LOD2"], True, False),
        "Strands": mesh_data(bpy.data.objects["Blob_Strands"], True, False),
        "Core": mesh_data(bpy.data.objects["Blob_Core"], False, True),
    },
    "anims": export_anims,
}
path = os.path.join(HERE, "blob_rig_export.json")
with open(path, "w") as handle:
    json.dump(export, handle, separators=(",", ":"))
result = {"bytes": os.path.getsize(path), "frames": {k: len(v["frames"]) for k, v in export_anims.items()},
          "triangles": {k: len(v["f"]) for k, v in export["meshes"].items()}}
