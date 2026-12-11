-- Dense forest: pines, snags, saplings, ferns, rocks, logs and stumps scattered over the terrain.
local folder = section("Forest")
local rng = Random.new(42)
local counts, tris = {}, 0

local function clear(x, z, margin)
	if x * x + z * z < (PAD_R + margin) ^ 2 then
		return false
	end
	if onPath(x, z, 5 + margin) then
		return false
	end
	if height(x, z) < WATER_Y + 0.8 then
		return false
	end
	return math.abs(x) < HALF - 6 and math.abs(z) < HALF - 6
end

local function put(name, x, z, scale, sink, tilt, shadow)
	local cf = CFrame.new(x, height(x, z) - sink, z)
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		* CFrame.Angles(rng:NextNumber(-tilt, tilt), 0, rng:NextNumber(-tilt, tilt))
	local part = stamp(name, cf, scale, folder)
	part.CastShadow = shadow
	counts[name] = (counts[name] or 0) + 1
	tris += part:GetAttribute("Triangles")
	return part
end

-- trees on a jittered grid, thinned by a slow noise so there are thickets and gaps
local CELL = 17
for gx = -HALF, HALF - CELL, CELL do
	for gz = -HALF, HALF - CELL, CELL do
		local x, z = gx + rng:NextNumber(2, CELL - 2), gz + rng:NextNumber(2, CELL - 2)
		local thick = math.noise(x / 90 + 21.3, z / 90 + 4.4)
		if clear(x, z, 9) and rng:NextNumber() < 0.74 + thick * 0.7 then
			local roll = rng:NextNumber()
			local name = if roll < 0.46 then "Pine_A" elseif roll < 0.90 then "Pine_B" else "Snag"
			put(name, x, z, rng:NextNumber(0.82, 1.28), 0.6, 0.05, true)
		end
	end
end
-- undergrowth
for _ = 1, 1500 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	local lush = math.noise(x / 40 + 8.8, z / 40 + 17.1)
	if clear(x, z, 1) and lush > -0.12 and (x * x + z * z < 190 ^ 2) then
		put("Fern", x, z, rng:NextNumber(0.7, 1.5), 0.15, 0.12, false)
	end
end
for _ = 1, 260 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 4) then
		put("Sapling", x, z, rng:NextNumber(0.8, 1.9), 0.3, 0.08, false)
	end
end
for _ = 1, 90 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 2) then
		put(if rng:NextNumber() < 0.45 then "Rock_A" else "Rock_B", x, z, rng:NextNumber(0.6, 1.7), 0.9, 0.25, true)
	end
end
for _ = 1, 26 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 3) then
		put("Log", x, z, rng:NextNumber(0.8, 1.3), 0.25, 0.04, true)
	end
end
-- stumps ring the pad: the clearing was cut
for i = 1, 22 do
	local a = i / 22 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
	local r = PAD_R + rng:NextNumber(3, 16)
	local x, z = math.cos(a) * r, math.sin(a) * r
	if clear(x, z, 1) then
		put("Stump", x, z, rng:NextNumber(0.8, 1.4), 0.2, 0.05, true)
	end
end
local list = {}
for name, n in counts do
	table.insert(list, `{name} {n}`)
end
table.sort(list)
folder:SetAttribute("Triangles", tris)
return table.concat(list, ", ") .. `; {tris} triangles in total`
