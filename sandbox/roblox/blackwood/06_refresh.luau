-- Run last, before taking captures. In this Studio build, terrain cells drew as a flat blue
-- sheet after the lighting objects were rebuilt; touching each material redraws them properly.
local M = Enum.Material
local whole = Region3.new(Vector3.new(-HALF, -8, -HALF), Vector3.new(HALF, 84, HALF))
for _, m in { M.Grass, M.Ground, M.Mud } do
	workspace.Terrain:ReplaceMaterial(whole, 4, m, M.Salt)
	workspace.Terrain:ReplaceMaterial(whole, 4, M.Salt, m)
end
return "terrain redrawn"
