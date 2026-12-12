"""Player-level captures of the Blackwood sandbox.

  python sandbox/roblox/blackwood/shots.py name:x,z:lookx,lookz[:look_dy[:eye]] ...

The camera stands on the terrain at (x, z) with the eye 5 studs up (a Roblox
character's head height) and looks at (lookx, lookz) on the ground plus look_dy.
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "sandbox", "screenshots")

shots = []
for arg in sys.argv[1:]:
    parts = arg.split(":")
    x, z = map(float, parts[1].split(","))
    lx, lz = map(float, parts[2].split(","))
    dy = float(parts[3]) if len(parts) > 3 else 4.0
    eye = float(parts[4]) if len(parts) > 4 else 5.0
    shots.append((parts[0], x, z, lx, lz, dy, eye))

points = ",".join(f"{{{s[1]},{s[2]}}},{{{s[3]},{s[4]}}}" for s in shots)
code = f'''
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = {{ workspace.Terrain }}
local ui = game:GetService("CoreGui"):FindFirstChild("DraggerUI")
for _, d in (if ui then ui:GetChildren() else {{}}) do
	if d:IsA("PVAdornment") then pcall(function() d.Visible = false end) end -- Studio's drag guides
end
local out = {{}}
for _, p in {{ {points} }} do
	local hit = workspace:Raycast(Vector3.new(p[1], 300, p[2]), Vector3.new(0, -600, 0), params)
	table.insert(out, string.format("%.2f", if hit then hit.Position.Y else 0))
end
return table.concat(out, " ")
'''
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as handle:
    handle.write(code)
res = subprocess.run([sys.executable, "tools/studio_mcp.py", "luau", handle.name], capture_output=True, text=True, cwd=REPO)
heights = [float(v) for v in res.stdout.split()]
for i, (name, x, z, lx, lz, dy, eye) in enumerate(shots):
    y, ly = heights[i * 2] + eye, heights[i * 2 + 1] + dy
    out = subprocess.run([sys.executable, "tools/studio_mcp.py", "shot", os.path.join(OUT, name + ".jpg"),
                          str(x), f"{y:.2f}", str(z), str(lx), f"{ly:.2f}", str(lz)], capture_output=True, text=True, cwd=REPO)
    print(name, f"eye y={y:.1f}", (out.stdout or out.stderr).strip()[-40:])
