--!strict
-- Metal frames around doorways and windows, with a hazard-striped threshold for doors.

local Hazard = require(script.Parent.Hazard)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)

local Trim = {}

local FRAME = 0.6

-- cf: centre of the opening at floor level; the wall runs along cf's X axis.
-- depth: total wall depth to cover (both walls when two rooms share a boundary).
function Trim.frame(parent: Instance, cf: CFrame, width: number, bottom: number, top: number, depth: number)
	local style = Theme.Styles.MetalPanel
	local d = depth + 0.3
	local h = top - bottom
	for _, side in { -1, 1 } do
		Parts.block({
			Name = "Jamb",
			Size = Vector3.new(FRAME, h, d),
			CFrame = cf * CFrame.new(side * (width / 2 - FRAME / 2), bottom + h / 2, 0),
			Style = style,
			Parent = parent,
		})
	end
	Parts.block({
		Name = "Lintel",
		Size = Vector3.new(width, FRAME, d),
		CFrame = cf * CFrame.new(0, top - FRAME / 2, 0),
		Style = style,
		Parent = parent,
	})
	if bottom > 0 then
		Parts.block({
			Name = "Sill",
			Size = Vector3.new(width, FRAME, d),
			CFrame = cf * CFrame.new(0, bottom + FRAME / 2, 0),
			Style = style,
			Parent = parent,
		})
	end
end

-- Door frame plus a hazard-striped threshold on the floor.
function Trim.door(parent: Instance, cf: CFrame, width: number, height: number, depth: number, floorY: number)
	Trim.frame(parent, cf, width, 0, height, depth)
	Hazard.floorStripes(parent, cf * CFrame.new(0, floorY, 0), width - FRAME * 2, depth + 1.2, 1.5)
end

return Trim
