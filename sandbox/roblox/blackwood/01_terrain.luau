-- Natural terrain: rolling ground, a flattened pad for the outpost, a pond and a mud track.
local Terrain = workspace.Terrain
for _, name in { "Phase8Demo", "SandboxFloor" } do
	local old = workspace:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end
Terrain:Clear()

local RES, Y0, Y1 = 4, -8, 84
local nx, ny, nz = HALF * 2 / RES, (Y1 - Y0) / RES, HALF * 2 / RES
local M = Enum.Material
local mats, occ = table.create(nx), table.create(nx)
for ix = 1, nx do
	local x = -HALF + (ix - 0.5) * RES
	local mx, ox = table.create(ny), table.create(ny)
	for iy = 1, ny do
		mx[iy], ox[iy] = table.create(nz, M.Air), table.create(nz, 0)
	end
	for iz = 1, nz do
		local z = -HALF + (iz - 0.5) * RES
		local h = height(x, z)
		local slope = math.max(math.abs(height(x + 3, z) - height(x - 3, z)), math.abs(height(x, z + 3) - height(x, z - 3))) / 6
		local patch = math.noise(x / 28 + 40.2, z / 28 + 13.9)
		local top
		if h < WATER_Y + 1.2 then
			top = M.Mud
		elseif onPath(x, z, 5) or (x - 64) ^ 2 + (z + 21) ^ 2 < 15 ^ 2 or (x > 44 and x < 64 and math.abs(z + 14) < 9) then
			top = M.Mud -- the track, the Blob's wallow and its trail stay clear of long grass
		elseif x * x + z * z < (PAD_R - 4) ^ 2 then
			top = if patch > 0.18 then M.Mud else M.Ground
		elseif slope > 0.8 then
			top = M.Rock
		elseif patch < -0.08 then
			top = M.Ground -- bare needle litter under the thickest trees
		else
			top = M.Grass -- (LeafyGrass drew as a flat mirror in this Studio build, so it is not used)
		end
		for iy = 1, ny do
			local y = Y0 + (iy - 0.5) * RES
			local fill = math.clamp((h - y) / RES, 0, 1) -- the drawn surface sits half a cell above the fill line
			if fill > 0 then
				mx[iy][iz] = if h - y > 9 then M.Rock else top
				ox[iy][iz] = fill
			elseif y < WATER_Y then
				mx[iy][iz] = M.Water
				ox[iy][iz] = 1
			end
		end
	end
	mats[ix], occ[ix] = mx, ox
	if ix % 20 == 0 then
		task.wait()
	end
end
Terrain:WriteVoxels(Region3.new(Vector3.new(-HALF, Y0, -HALF), Vector3.new(HALF, Y1, HALF)), RES, mats, occ)

-- Studio drew freshly written cells as a flat blue sheet until their material was touched again
local whole = Region3.new(Vector3.new(-HALF, Y0, -HALF), Vector3.new(HALF, Y1, HALF))
for _, m in { M.Grass, M.Ground, M.Mud } do
	Terrain:ReplaceMaterial(whole, RES, m, M.Salt)
	Terrain:ReplaceMaterial(whole, RES, M.Salt, m)
end
Terrain:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(46, 58, 34))
Terrain:SetMaterialColor(M.Grass, Color3.fromRGB(58, 74, 40))
Terrain:SetMaterialColor(M.Ground, Color3.fromRGB(52, 44, 34))
Terrain:SetMaterialColor(M.Mud, Color3.fromRGB(40, 33, 27))
Terrain:SetMaterialColor(M.Rock, Color3.fromRGB(66, 70, 72))
Terrain.WaterColor = Color3.fromRGB(14, 34, 36)
Terrain.WaterTransparency = 0.35
Terrain.WaterReflectance = 0.6
Terrain.WaterWaveSize = 0.05
Terrain.WaterWaveSpeed = 4
pcall(function()
	Terrain.Decoration = true
end)
return `terrain written: {nx}x{ny}x{nz} cells of {RES} studs; pad at {PAD_H}, water at {WATER_Y}`
