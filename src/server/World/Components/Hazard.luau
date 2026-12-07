--!strict
-- Yellow/black hazard markings built from placeholder parts.
-- Performance: a striped run is one yellow base part with only the black stripes
-- laid on top, which halves the part count compared with alternating parts.

local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)

local Hazard = {}

local MARK = 0.05 -- thickness of floor markings
local STRIPE_LIFT = 0.012 -- black stripes sit just above the yellow base (no z-fighting)

-- Floor stripes along cf's X axis, centred on cf (cf's Y = the surface top).
function Hazard.floorStripes(parent: Instance, cf: CFrame, length: number, width: number, segment: number?)
	local seg = segment or 2
	local count = math.max(1, math.floor(length / seg))
	local actual = length / count
	Parts.decal("Hazard", parent, cf, length, width, Theme.Styles.HazardYellow)
	for i = 1, count - 1, 2 do
		local x = -length / 2 + actual * (i + 0.5)
		Parts.block({
			Name = "HazardStripe",
			Size = Vector3.new(actual, MARK, width),
			CFrame = cf * CFrame.new(x, MARK / 2 + STRIPE_LIFT, 0),
			Style = Theme.Styles.HazardBlack,
			Parent = parent,
			CanCollide = false,
			CastShadow = false,
		})
	end
end

-- Striped rectangle outline on the floor, centred on cf.
function Hazard.floorBorder(parent: Instance, cf: CFrame, sizeX: number, sizeZ: number, width: number, segment: number?)
	Hazard.floorStripes(parent, cf * CFrame.new(0, 0, -sizeZ / 2 + width / 2), sizeX, width, segment)
	Hazard.floorStripes(parent, cf * CFrame.new(0, 0, sizeZ / 2 - width / 2), sizeX, width, segment)
	local side = sizeZ - width * 2
	local turn = CFrame.Angles(0, math.pi / 2, 0)
	Hazard.floorStripes(parent, cf * CFrame.new(-sizeX / 2 + width / 2, 0, 0) * turn, side, width, segment)
	Hazard.floorStripes(parent, cf * CFrame.new(sizeX / 2 - width / 2, 0, 0) * turn, side, width, segment)
end

-- Solid painted line outline (cheaper than stripes, for large areas).
function Hazard.lineBorder(parent: Instance, cf: CFrame, sizeX: number, sizeZ: number, width: number)
	local style = Theme.Styles.LineYellow
	Parts.decal("Line", parent, cf * CFrame.new(0, 0, -sizeZ / 2 + width / 2), sizeX, width, style)
	Parts.decal("Line", parent, cf * CFrame.new(0, 0, sizeZ / 2 - width / 2), sizeX, width, style)
	Parts.decal("Line", parent, cf * CFrame.new(-sizeX / 2 + width / 2, 0, 0), width, sizeZ - width * 2, style)
	Parts.decal("Line", parent, cf * CFrame.new(sizeX / 2 - width / 2, 0, 0), width, sizeZ - width * 2, style)
end

-- Vertical bands on the -Z face of a box `sizeX` wide, centred on cf (for doors, pillars).
function Hazard.faceBands(parent: Instance, cf: CFrame, sizeX: number, sizeY: number, bands: number)
	local w = sizeX / bands
	Parts.block({
		Name = "HazardBand",
		Size = Vector3.new(sizeX, sizeY, 0.1),
		CFrame = cf,
		Style = Theme.Styles.HazardYellow,
		Parent = parent,
		CanCollide = false,
		CastShadow = false,
	})
	for i = 1, bands - 1, 2 do
		Parts.block({
			Name = "HazardBand",
			Size = Vector3.new(w, sizeY, 0.1),
			CFrame = cf * CFrame.new(-sizeX / 2 + w * (i + 0.5), 0, -0.03),
			Style = Theme.Styles.HazardBlack,
			Parent = parent,
			CanCollide = false,
			CastShadow = false,
		})
	end
end

return Hazard
