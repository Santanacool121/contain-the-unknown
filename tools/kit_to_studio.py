"""Sends meshes exported from Blender into the open Studio SANDBOX place.

  python tools/kit_to_studio.py <export.json> [--scale 1] [--pose rest]
                                [--suffix _rest] [--only A,B] [--double A,B]

Each mesh becomes a template MeshPart in ReplicatedStorage.Phase8Kit, built
through EditableMesh with positions, normals and vertex colours. This is a
preview route: nothing is uploaded, and the meshes are not saved with the place.
"""
import argparse
import json
import subprocess
import sys
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("export")
parser.add_argument("--scale", type=float, default=1.0)
parser.add_argument("--pose")
parser.add_argument("--suffix", default="")
parser.add_argument("--only", default="")
parser.add_argument("--double", default="")
args = parser.parse_args()

data = json.load(open(args.export))
only = set(filter(None, args.only.split(",")))
double = set(filter(None, args.double.split(",")))

for name, mesh in data["meshes"].items():
    if only and name not in only:
        continue
    source = data["poses"][args.pose][name] if args.pose else mesh
    s = args.scale
    verts = ";".join(f"{x * s:.2f},{z * s:.2f},{-y * s:.2f}" for x, y, z in source["v"])
    normals = ";".join(f"{x:.2f},{z:.2f},{-y:.2f}" for x, y, z in source["n"])
    colors = ";".join(f"{r:.3f},{g:.3f},{b:.3f}" for r, g, b in mesh["c"])
    faces = ";".join(f"{a + 1},{b + 1},{c + 1}" for a, b, c in mesh["f"])
    code = f'''
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")
local AssetService = game:GetService("AssetService")
local function nums(text)
	local out = {{}}
	for _, item in string.split(text, ";") do
		local p = string.split(item, ",")
		table.insert(out, {{ tonumber(p[1]), tonumber(p[2]), tonumber(p[3]) }})
	end
	return out
end
local V, N, C, F = nums("{verts}"), nums("{normals}"), nums("{colors}"), nums("{faces}")
local mesh = AssetService:CreateEditableMesh()
local vid, nid, cid = {{}}, {{}}, {{}}
for i, p in V do
	vid[i] = mesh:AddVertex(Vector3.new(p[1], p[2], p[3]))
	local n = N[i]
	nid[i] = mesh:AddNormal(Vector3.new(n[1], n[2], n[3]))
	local c = C[i]
	cid[i] = mesh:AddColor(Color3.new(c[1], c[2], c[3]), 1)
	if i % 4000 == 0 then task.wait() end
end
for i, f in F do
	local face = mesh:AddTriangle(vid[f[1]], vid[f[2]], vid[f[3]])
	mesh:SetFaceNormals(face, {{ nid[f[1]], nid[f[2]], nid[f[3]] }})
	mesh:SetFaceColors(face, {{ cid[f[1]], cid[f[2]], cid[f[3]] }})
	if i % 4000 == 0 then task.wait() end
end
local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {{ CollisionFidelity = Enum.CollisionFidelity.Box }})
part.Name = "{name}{args.suffix}"
part.Anchored = true
part.CanCollide = false
part.Color = Color3.new(1, 1, 1)
part.Material = Enum.Material.SmoothPlastic
part.DoubleSided = {"true" if name in double else "false"}
part:SetAttribute("Triangles", #F)
-- CreateMeshPartAsync keeps the mesh's own origin as the part position, so no pivot offset is needed
local kit = game.ReplicatedStorage:FindFirstChild("Phase8Kit")
if not kit then
	kit = Instance.new("Folder")
	kit.Name = "Phase8Kit"
	kit.Parent = game.ReplicatedStorage
end
local old = kit:FindFirstChild(part.Name)
if old then old:Destroy() end
part.Parent = kit
return part.Name .. ": " .. #V .. " vertices, " .. #F .. " triangles, size " .. tostring(part.Size) .. ", centre " .. tostring(part.Position)
'''
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as handle:
        handle.write(code)
    out = subprocess.run([sys.executable, "tools/studio_mcp.py", "luau", handle.name], capture_output=True, text=True)
    print((out.stdout or out.stderr).strip()[-400:])
