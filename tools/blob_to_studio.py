"""Builds the rigged, textured Pitch Blob in the open Studio SANDBOX place without uploading.

  python tools/blob_to_studio.py [--no-textures | --textures-only]

Reads sandbox/blender/blob_rig_export.json and sandbox/blender/tex/*_512.bin and creates
ReplicatedStorage.Phase8Kit.PitchBlob_LOD0/1/2: skinned MeshParts (Hide = opaque faces and
strands, Gel = see-through faces, Core) built through EditableMesh, textured through
EditableImage. Animation data goes to ReplicatedStorage.Phase8Kit.BlobAnims (a ModuleScript).
Preview route only: none of this is saved with the place.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BL = os.path.join(ROOT, "sandbox", "blender")
GUARD = 'assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")\n'


def run(code, label):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as handle:
        handle.write(GUARD + code)
    out = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "studio_mcp.py"), "luau", handle.name],
                         capture_output=True, text=True, encoding="utf-8")
    os.unlink(handle.name)
    print(label + ":", (out.stdout or out.stderr).strip()[-600:])


# ------------------------------------------------------------------ textures
if "--no-textures" not in sys.argv:
    for name in ("blob_color", "blob_normal", "blob_rough"):
        raw = open(os.path.join(BL, "tex", name + "_512.bin"), "rb").read()
        text = base64.b64encode(raw).decode()
        step = 360000
        run(f'_G.ctuTex = _G.ctuTex or {{}}\n_G.ctuTex["{name}"] = {{}}\nreturn "start"', name)
        for i in range(0, len(text), step):
            run(f'table.insert(_G.ctuTex["{name}"], "{text[i:i + step]}")\nreturn #_G.ctuTex["{name}"]', f"{name} part")
        run(f'''
local text = table.concat(_G.ctuTex["{name}"])
_G.ctuTex["{name}"] = nil
local lut = {{}}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for i = 1, 64 do lut[string.byte(alphabet, i)] = i - 1 end
local size = 512
local out = buffer.create(size * size * 4)
local o = 0
for i = 1, #text, 4 do
	local a, b, c, d = string.byte(text, i, i + 3)
	local n = lut[a] * 262144 + lut[b] * 4096 + (lut[c] or 0) * 64 + (lut[d] or 0)
	buffer.writeu8(out, o, bit32.rshift(n, 16))
	if o + 1 < size * size * 4 then buffer.writeu8(out, o + 1, bit32.band(bit32.rshift(n, 8), 255)) end
	if o + 2 < size * size * 4 then buffer.writeu8(out, o + 2, bit32.band(n, 255)) end
	o += 3
	if i % 400000 == 1 then task.wait() end
end
_G.ctuBlobImages = _G.ctuBlobImages or {{}}
-- reuse the image if it exists, so parts already showing it update in place
local img = _G.ctuBlobImages["{name}"] or game:GetService("AssetService"):CreateEditableImage({{ Size = Vector2.new(size, size) }})
img:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), out)
_G.ctuBlobImages["{name}"] = img
return "{name} ready " .. o .. " bytes"
''', name)

if "--textures-only" in sys.argv:
    sys.exit(0)

# ------------------------------------------------------------------ meshes
data = json.load(open(os.path.join(BL, "blob_rig_export.json")))
bones = data["bones"]


def pack(parts):
    """parts: list of (mesh dict, face filter or None). Returns vertex and face strings."""
    verts, faces = [], []
    for mesh, keep in parts:
        remap = {}
        for fi, face in enumerate(mesh["f"]):
            if keep is not None and mesh["gel"][fi] != keep:
                continue
            ids = []
            for vi in face:
                if vi not in remap:
                    remap[vi] = len(verts) + 1
                    rec = mesh["v"][vi] + mesh["n"][vi] + [x for pair in mesh["w"][vi] for x in pair]
                    if "c" in mesh:
                        rec = rec + ["c"] + mesh["c"][vi]
                    verts.append(",".join(str(x) for x in rec))
                ids.append(remap[vi])
            uv = [x for corner in mesh["uv"][fi] for x in corner] if "uv" in mesh else []
            faces.append(",".join(str(x) for x in ids + uv))
    return ";".join(verts), ";".join(faces), len(faces)


M = data["meshes"]
levels = {
    0: {"Hide": [(M["Body0"], 0), (M["Strands"], None)], "Gel": [(M["Body0"], 1)], "Core": [(M["Core"], None)]},
    1: {"Hide": [(M["Body1"], 0), (M["Strands"], None)], "Gel": [(M["Body1"], 1)], "Core": [(M["Core"], None)]},
    2: {"Hide": [(M["Body2"], 0)], "Gel": [(M["Body2"], 1)], "Core": [(M["Core"], None)]},
}
bone_lua = "{" + ",".join(f'{{"{b["name"]}",{b["parent"]},{b["head"][0]},{b["head"][1]},{b["head"][2]}}}' for b in bones) + "}"
for level, parts in levels.items():
    for part_name, sources in parts.items():
        vtext, ftext, count = pack(sources)
        run(f'''
local AssetService = game:GetService("AssetService")
local BONES = {bone_lua}
local mesh = AssetService:CreateEditableMesh()
local boneId = {{}}
for i, b in BONES do
	boneId[i] = mesh:AddBone({{ Name = b[1], ParentId = if b[2] >= 0 then boneId[b[2] + 1] else nil, CFrame = CFrame.new(b[3], b[4], b[5]), Virtual = false }})
end
local vid, nid, cid = {{}}, {{}}, {{}}
for i, rec in string.split("{vtext}", ";") do
	local p = string.split(rec, ",")
	vid[i] = mesh:AddVertex(Vector3.new(tonumber(p[1]), tonumber(p[2]), tonumber(p[3])))
	nid[i] = mesh:AddNormal(Vector3.new(tonumber(p[4]), tonumber(p[5]), tonumber(p[6])))
	local ids, weights, k = {{}}, {{}}, 7
	while p[k] and p[k] ~= "c" do
		table.insert(ids, boneId[tonumber(p[k]) + 1])
		table.insert(weights, tonumber(p[k + 1]))
		k += 2
	end
	mesh:SetVertexBones(vid[i], ids)
	mesh:SetVertexBoneWeights(vid[i], weights)
	if p[k] == "c" then
		cid[i] = mesh:AddColor(Color3.new(tonumber(p[k + 1]), tonumber(p[k + 2]), tonumber(p[k + 3])), 1)
	end
end
local n = 0
for _, rec in string.split("{ftext}", ";") do
	local p = string.split(rec, ",")
	local a, b, c = tonumber(p[1]), tonumber(p[2]), tonumber(p[3])
	local face = mesh:AddTriangle(vid[a], vid[b], vid[c])
	mesh:SetFaceNormals(face, {{ nid[a], nid[b], nid[c] }})
	if p[4] then
		mesh:SetFaceUVs(face, {{
			mesh:AddUV(Vector2.new(tonumber(p[4]), tonumber(p[5]))),
			mesh:AddUV(Vector2.new(tonumber(p[6]), tonumber(p[7]))),
			mesh:AddUV(Vector2.new(tonumber(p[8]), tonumber(p[9]))),
		}})
	end
	if cid[a] then
		mesh:SetFaceColors(face, {{ cid[a], cid[b], cid[c] }})
	end
	n += 1
end
local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {{ CollisionFidelity = Enum.CollisionFidelity.Box }})
part.Name = "{part_name}"
part.Anchored = true
part.CanCollide = false
part.CastShadow = false
part:SetAttribute("Triangles", n)
local kit = game.ReplicatedStorage:FindFirstChild("Phase8Kit") or Instance.new("Folder")
kit.Name = "Phase8Kit"
kit.Parent = game.ReplicatedStorage
local model = kit:FindFirstChild("PitchBlob_LOD{level}")
if not model then
	model = Instance.new("Model")
	model.Name = "PitchBlob_LOD{level}"
	model.Parent = kit
end
local old = model:FindFirstChild(part.Name)
if old then old:Destroy() end
local images = _G.ctuBlobImages
if "{part_name}" == "Core" then
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 236, 224)
elseif images then
	local sa = Instance.new("SurfaceAppearance")
	sa.ColorMapContent = Content.fromObject(images.blob_color)
	sa.NormalMapContent = Content.fromObject(images.blob_normal)
	sa.RoughnessMapContent = Content.fromObject(images.blob_rough)
	sa.AlphaMode = if "{part_name}" == "Gel" then Enum.AlphaMode.Transparency else Enum.AlphaMode.Overlay
	sa.Parent = part
end
-- Studio does not create Bone objects for a locally built skinned mesh; add them by name (flat, in mesh space)
for i, b in BONES do
	local bone = Instance.new("Bone")
	bone.Name = b[1]
	bone.CFrame = CFrame.new(b[3], b[4], b[5])
	bone.Parent = part
end
part.Parent = model
local boneCount = 0
for _, d in part:GetDescendants() do
	if d:IsA("Bone") then boneCount += 1 end
end
return n .. " triangles, " .. #vid .. " vertices, bones on part: " .. boneCount .. ", position " .. tostring(part.Position) .. ", size " .. tostring(part.Size)
''', f"LOD{level} {part_name}")

# ------------------------------------------------------------------ animations
lines = ["return {", "\tbones = {" + ",".join(f'"{b["name"]}"' for b in bones) + "},",
         "\theads = {" + ",".join("Vector3.new(%s,%s,%s)" % tuple(b["head"]) for b in bones) + "},", "\tanims = {"]
for name, anim in data["anims"].items():
    frames = ",".join("{" + ",".join(str(x) for x in row) + "}" for row in anim["frames"])
    lines.append(f'\t\t{name} = {{ length = {anim["length"]}, loop = {str(anim["loop"]).lower()}, fps = {anim["fps"]}, '
                 f'glow = {{{",".join(str(g) for g in anim["glow"])}}}, frames = {{{frames}}} }},')
lines += ["\t},", "}"]
source = "\n".join(lines)


step = 150000
run('_G.ctuAnimSrc = {}\nreturn "start"', "anims")
for i in range(0, len(source), step):
    chunk = source[i:i + step]
    run(f'table.insert(_G.ctuAnimSrc, [==[{chunk}]==])\nreturn #_G.ctuAnimSrc', "anims part")
run('''
local kit = game.ReplicatedStorage.Phase8Kit
local old = kit:FindFirstChild("BlobAnims")
if old then old:Destroy() end
local m = Instance.new("ModuleScript")
m.Name = "BlobAnims"
m.Source = table.concat(_G.ctuAnimSrc)
_G.ctuAnimSrc = nil
m.Parent = kit
return "BlobAnims module, " .. #m.Source .. " characters"
''', "anims")
