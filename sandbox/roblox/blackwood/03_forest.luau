-- Dense forest in streaming-sized cells, each with a near set (full trees, undergrowth) and a far set
-- (one-piece low-detail trees). _G.ctuForest.update() swaps sets by camera distance; the "Detail"
-- attribute on the Blackwood folder ("high" or "low") picks the distances.
local folder = section("Forest")
local rng = Random.new(42)
local counts = {}
local CELL = 48
local RANGES = { high = { near = 150, far = 460 }, low = { near = 58, far = 200 } }

-- materials give the vertex-coloured meshes a surface: bark grain, a soft matte weave for needles and leaves, stone
local MATERIAL = { trunk = Enum.Material.Wood, leaf = Enum.Material.Fabric, rock = Enum.Material.Slate, soft = Enum.Material.Fabric }
local KIND = {
	Pine_A = "trunk", Pine_B = "trunk", Pine_C = "trunk", Aspen = "trunk", Snag = "trunk", Log = "trunk", Stump = "trunk",
	Rock_A = "rock", Rock_B = "rock", Fungus = "rock",
}
for _, template in Kit:GetChildren() do
	if template:IsA("MeshPart") then
		local kind = KIND[template.Name] or (if string.find(template.Name, "_needles") or string.find(template.Name, "_far") then "leaf" else "soft")
		template.Material = MATERIAL[kind]
		template.DoubleSided = kind == "leaf" or kind == "soft" or template.Name == "Fungus"
	end
end

local cells = {}
local function cellAt(x, z)
	local cx, cz = math.floor(x / CELL), math.floor(z / CELL)
	local key = cx .. "_" .. cz
	local cell = cells[key]
	if not cell then
		local model = Instance.new("Model")
		model.Name = "Cell_" .. key
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local near, far = Instance.new("Folder"), Instance.new("Folder")
		near.Name, far.Name = "Near", "Far"
		near.Parent, far.Parent = model, model
		model.Parent = folder
		cell = { model = model, near = near, far = far, centre = Vector3.new((cx + 0.5) * CELL, 0, (cz + 0.5) * CELL), tris = { always = 0, near = 0, far = 0 } }
		cells[key] = cell
	end
	return cell
end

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

local function add(name, cf, scale, shadow, where)
	local cell = cellAt(cf.X, cf.Z)
	local part = stamp(name, cf, scale, if where == "always" then cell.model else cell[where])
	part.CastShadow = shadow
	counts[name] = (counts[name] or 0) + 1
	cell.tris[where] += part:GetAttribute("Triangles")
	return part
end

local function spot(x, z, sink, tilt)
	return CFrame.new(x, height(x, z) - sink, z)
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		* CFrame.Angles(rng:NextNumber(-tilt, tilt), 0, rng:NextNumber(-tilt, tilt))
end

local function fungusOn(x, z, radius, y0)
	local a = rng:NextNumber(0, math.pi * 2)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local p = Vector3.new(x, height(x, z) + y0, z) + dir * radius
	add("Fungus", CFrame.lookAt(p, p + dir), rng:NextNumber(0.8, 1.5), false, "near")
end

-- trees on a jittered grid, thinned by a slow noise so there are thickets and gaps
local GRID = 17
for gx = -HALF, HALF - GRID, GRID do
	for gz = -HALF, HALF - GRID, GRID do
		local x, z = gx + rng:NextNumber(2, GRID - 2), gz + rng:NextNumber(2, GRID - 2)
		local thick = math.noise(x / 90 + 21.3, z / 90 + 4.4)
		if clear(x, z, 9) and rng:NextNumber() < 0.74 + thick * 0.7 then
			local roll = rng:NextNumber()
			local pale = math.noise(x / 55 + 3.3, z / 55 + 40.1) > 0.28 -- aspens stand in loose groves
			local name = if roll > 0.92 then "Snag" elseif pale and roll < 0.55 then "Aspen" elseif roll < 0.36 then "Pine_A" elseif roll < 0.78 then "Pine_B" else "Pine_C"
			local cf, scale = spot(x, z, 0.6, 0.05), rng:NextNumber(0.82, 1.28)
			if name == "Snag" then
				add(name, cf, scale, true, "always")
				if rng:NextNumber() < 0.6 then
					fungusOn(x, z, 1.3 * scale, 2.5)
				end
			else
				add(name, cf, scale, true, "near")
				add(name .. "_needles", cf, scale, true, "near")
				add(name .. "_far", cf, scale, false, "far")
				if name ~= "Aspen" and rng:NextNumber() < 0.16 then
					fungusOn(x, z, 1.25 * scale, 2.0)
				end
			end
		end
	end
end
-- undergrowth (near only): ferns in lush patches, dying ferns and bushes between them
for _ = 1, 1700 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	local lush = math.noise(x / 40 + 8.8, z / 40 + 17.1)
	if clear(x, z, 1) then
		if lush > 0.02 then
			add("Fern", spot(x, z, 0.15, 0.12), rng:NextNumber(0.7, 1.5), false, "near")
		elseif lush > -0.22 then
			add("Fern_B", spot(x, z, 0.1, 0.15), rng:NextNumber(0.8, 1.4), false, "near")
		elseif lush < -0.3 and rng:NextNumber() < 0.5 then
			add("Bush", spot(x, z, 0.3, 0.06), rng:NextNumber(0.7, 1.5), false, "near")
		end
	end
end
for _ = 1, 260 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 4) then
		add("Sapling", spot(x, z, 0.3, 0.08), rng:NextNumber(0.8, 1.9), false, "near")
	end
end
-- reeds in the shallows and on the wet bank of the pond
for _ = 1, 1500 do
	local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(POND_R * 0.75, POND_R * 1.45)
	local x, z = POND.X + math.cos(a) * r, POND.Y + math.sin(a) * r
	local h = height(x, z)
	if h > WATER_Y - 1.6 and h < WATER_Y + 1.0 and (Vector2.new(x, z) - Vector2.new(64, -21)).Magnitude > 22 then
		add("Reeds", spot(x, z, 0.2, 0.1), rng:NextNumber(0.8, 1.6), false, "near")
	end
end
for _ = 1, 90 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 2) then
		add(if rng:NextNumber() < 0.45 then "Rock_A" else "Rock_B", spot(x, z, 0.9, 0.25), rng:NextNumber(0.6, 1.7), true, "always")
	end
end
for _ = 1, 30 do
	local x, z = rng:NextNumber(-HALF, HALF), rng:NextNumber(-HALF, HALF)
	if clear(x, z, 3) then
		add("Log", spot(x, z, 0.25, 0.04), rng:NextNumber(0.8, 1.3), true, "always")
		fungusOn(x, z, 0.9, 0.2)
	end
end
-- stumps ring the pad: the clearing was cut
for i = 1, 22 do
	local a = i / 22 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
	local r = PAD_R + rng:NextNumber(3, 16)
	local x, z = math.cos(a) * r, math.sin(a) * r
	if clear(x, z, 1) then
		local scale = rng:NextNumber(0.8, 1.4)
		add("Stump", spot(x, z, 0.2, 0.05), scale, true, "always")
		if i % 3 == 0 then
			fungusOn(x, z, 1.2 * scale, 0.4)
		end
	end
end

-- ------------------------------------------------------------------ distance-based detail
if _G.ctuForest and _G.ctuForest.conn then
	_G.ctuForest.conn:Disconnect()
end
local list = {}
for _, cell in cells do
	cell.centre = Vector3.new(cell.centre.X, height(cell.centre.X, cell.centre.Z), cell.centre.Z)
	cell.state = "near"
	table.insert(list, cell)
end
local function update(from)
	local range = RANGES[root():GetAttribute("Detail") or "high"]
	local eye = from or workspace.CurrentCamera.CFrame.Position
	local shown = { cells = 0, near = 0, triangles = 0 }
	for _, cell in list do
		local d = ((cell.centre - eye) * Vector3.new(1, 0, 1)).Magnitude
		local state = if d < range.near + CELL * 0.5 then "near" elseif d < range.far then "far" else "off"
		if state ~= cell.state then
			cell.model.Parent = if state == "off" then nil else folder
			cell.near.Parent = if state == "near" then cell.model else nil
			cell.far.Parent = if state == "far" then cell.model else nil
			cell.state = state
		end
		if state ~= "off" then
			shown.cells += 1
			shown.triangles += cell.tris.always + cell.tris[state]
			shown.near += if state == "near" then 1 else 0
		end
	end
	return shown
end
local clock = 0
_G.ctuForest = {
	update = update,
	cells = list,
	conn = game:GetService("RunService").Heartbeat:Connect(function(dt)
		clock += dt
		if clock > 0.25 then
			clock = 0
			update()
		end
	end),
}

-- streaming settings for when this runs as a game (they do nothing in Studio's edit view)
local streaming = {}
for key, value in { StreamingEnabled = true, StreamingMinRadius = 96, StreamingTargetRadius = 320, StreamOutBehavior = Enum.StreamOutBehavior.Opportunistic } do
	local ok = pcall(function()
		workspace[key] = value
	end)
	table.insert(streaming, key .. (if ok then " set" else " not settable from a script"))
end

local names, all = {}, { always = 0, near = 0, far = 0 }
for name, n in counts do
	table.insert(names, `{name} {n}`)
end
table.sort(names)
for _, cell in list do
	for k, v in cell.tris do
		all[k] += v
	end
end
folder:SetAttribute("Triangles", all.always + all.near)
folder:SetAttribute("TrianglesFar", all.always + all.far)
return table.concat(names, ", ") .. `\n{#list} cells; all near {all.always + all.near} triangles, all far {all.always + all.far}\n` .. table.concat(streaming, "; ")
