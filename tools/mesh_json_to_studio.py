"""Sends a mesh exported from Blender (sandbox/blender/*.json: world-space
vertices and triangles tagged with a material name) into the open Studio SANDBOX
place as EditableMesh-backed MeshParts, one per material.

Preview only: EditableMesh content is not saved with the place. A real game
asset would be imported through Studio's importer instead.
"""
import json
import subprocess
import sys
import tempfile

SCALE = 2.2  # Blender metres -> studs
LOOK = {
    "TW_Shell": ("Color3.fromRGB(26, 34, 44)", "Enum.Material.SmoothPlastic", 0.18),
    "TW_Hide": ("Color3.fromRGB(58, 46, 40)", "Enum.Material.Sand", 0.0),
    "TW_Sac": ("Color3.fromRGB(255, 150, 40)", "Enum.Material.Neon", 0.0),
    "TW_Eye": ("Color3.fromRGB(225, 240, 255)", "Enum.Material.Neon", 0.0),
}

data = json.load(open(sys.argv[1]))
origin = sys.argv[2] if len(sys.argv) > 2 else "Vector3.new(0, 1, 0)"
by_material = {}
for a, b, c, mat in data["faces"]:
    by_material.setdefault(mat, []).append((a, b, c))

for mat, faces in by_material.items():
    remap, verts = {}, []
    tri = []
    for face in faces:
        for index in face:
            if index not in remap:
                x, y, z = data["vertices"][index]
                remap[index] = len(verts) + 1
                verts.append(f"{x * SCALE:.2f},{z * SCALE:.2f},{-y * SCALE:.2f}")
        tri.append(",".join(str(remap[i]) for i in face))
    color, material, reflectance = LOOK.get(mat, ("Color3.new(1,1,1)", "Enum.Material.Plastic", 0))
    code = f'''
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")
local AssetService = game:GetService("AssetService")
local V = string.split("{';'.join(verts)}", ";")
local T = string.split("{';'.join(tri)}", ";")
local mesh = AssetService:CreateEditableMesh()
local ids = table.create(#V)
for i, s in V do
	local p = string.split(s, ",")
	ids[i] = mesh:AddVertex(Vector3.new(tonumber(p[1]), tonumber(p[2]), tonumber(p[3])))
	if i % 3000 == 0 then task.wait() end
end
for i, s in T do
	local p = string.split(s, ",")
	mesh:AddTriangle(ids[tonumber(p[1])], ids[tonumber(p[2])], ids[tonumber(p[3])])
	if i % 3000 == 0 then task.wait() end
end
local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh))
part.Name = "{mat}"
part.Anchored = true
part.Color = {color}
part.Material = {material}
part.Reflectance = {reflectance}
local demo = workspace:FindFirstChild("Phase8Demo") or workspace
local model = demo:FindFirstChild("TidewickTest")
if not model then
	model = Instance.new("Model")
	model.Name = "TidewickTest"
	model.Parent = demo
end
local old = model:FindFirstChild("{mat}")
if old then old:Destroy() end
part.Position = part.Position + {origin}
part.Parent = model
return "{mat}: " .. #V .. " vertices, " .. #T .. " triangles, size " .. tostring(part.Size)
'''
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as handle:
        handle.write(code)
    out = subprocess.run([sys.executable, "tools/studio_mcp.py", "luau", handle.name], capture_output=True, text=True)
    print((out.stdout or out.stderr).strip()[:400])
