-- Phase 8B Blackwood prototype: shared layout. Prepended to every script by run.sh.
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")
local PAD_R, PAD_H = 46, 24
local POND, POND_R, WATER_Y = Vector2.new(98, -36), 30, 17.5
local HALF = 240

local function pathX(z)
	return 14 * math.sin(z / 38) + 6 * math.sin(z / 17)
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- ground height in studs at a world position
local function height(x, z)
	local h = 25 + 15 * math.noise(x / 170 + 3.1, z / 170 + 7.7) + 6 * math.noise(x / 60 + 11.5, z / 60 + 2.2) + 2.0 * math.noise(x / 17 + 5.5, z / 17 + 9.9)
	local t = smooth((math.sqrt(x * x + z * z) - PAD_R) / 34)
	h = PAD_H + (h - PAD_H) * t
	local tp = smooth(1 - (Vector2.new(x, z) - POND).Magnitude / (POND_R * 1.7))
	h = h + (WATER_Y - 5.5 - h) * tp
	if z > 30 then
		h -= 1.0 * smooth(1 - math.abs(x - pathX(z)) / 8)
	end
	return h
end

local function onPath(x, z, width)
	return z > 28 and math.abs(x - pathX(z)) < width
end

local function root()
	local folder = workspace:FindFirstChild("Blackwood")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Blackwood"
		folder.Parent = workspace
	end
	return folder
end

local function section(name)
	local old = root():FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = root()
	return folder
end

local Kit = game.ReplicatedStorage:FindFirstChild("Phase8Kit")

-- a copy of a kit mesh with its own origin at `cf`
local function stamp(name, cf, scale, parent)
	local part = Kit[name]:Clone()
	if scale and scale ~= 1 then
		part.Size *= scale
		part.PivotOffset = CFrame.new(part.PivotOffset.Position * scale)
	end
	part:PivotTo(cf)
	part.Parent = parent
	return part
end

-- remove forest pieces (near and far sets, shown or not) within `radius` studs of a spot
local function clearForest(pos, radius)
	local forest = _G.ctuForest
	if not forest then
		return
	end
	for _, cell in forest.cells do
		for _, group in { cell.model, cell.near, cell.far } do
			for _, item in group:GetChildren() do
				if item:IsA("MeshPart") and ((item:GetPivot().Position - pos) * Vector3.new(1, 0, 1)).Magnitude < radius then
					item:Destroy()
				end
			end
		end
	end
end

-- Studio's drag tool draws white guide lines over whatever the mouse last touched; keep them out of captures.
local function hideStudioGuides()
	local ui = game:GetService("CoreGui"):FindFirstChild("DraggerUI")
	for _, d in (if ui then ui:GetChildren() else {}) do
		if d:IsA("PVAdornment") then
			pcall(function()
				d.Visible = false
			end)
		end
	end
end
hideStudioGuides()
