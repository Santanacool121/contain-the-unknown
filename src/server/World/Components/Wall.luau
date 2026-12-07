--!strict
-- A straight wall with rectangular openings (doors, windows). Solid segments are
-- generated around each opening; an opening with a Fill style gets a pane (glass).

local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)

export type Axis = "X" | "Z"

export type Opening = {
	Offset: number, -- centre of the opening along the wall, from the wall's centre
	Width: number,
	Bottom: number, -- 0 for a door
	Top: number,
	Fill: Theme.Style?, -- e.g. containment glass for a window
}

local Wall = {}

-- origin: centre of the wall's base. axis: which of origin's axes the wall runs along.
function Wall.build(
	parent: Instance,
	origin: CFrame,
	axis: Axis,
	length: number,
	height: number,
	thickness: number,
	style: Theme.Style,
	openings: { Opening }?
)
	local function segment(s0: number, s1: number, y0: number, y1: number, st: Theme.Style, thick: number, name: string)
		if s1 - s0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local along, mid, h, ymid = s1 - s0, (s0 + s1) / 2, y1 - y0, (y0 + y1) / 2
		Parts.block({
			Name = name,
			Size = if axis == "X" then Vector3.new(along, h, thick) else Vector3.new(thick, h, along),
			CFrame = origin * CFrame.new(if axis == "X" then Vector3.new(mid, ymid, 0) else Vector3.new(0, ymid, mid)),
			Style = st,
			Parent = parent,
		})
	end

	local sorted = table.clone(openings or {})
	table.sort(sorted, function(a: Opening, b: Opening)
		return a.Offset < b.Offset
	end)

	local half = length / 2
	local cursor = -half
	for _, o in sorted do
		local a = math.max(o.Offset - o.Width / 2, -half)
		local b = math.min(o.Offset + o.Width / 2, half)
		if a < cursor - 1e-3 then
			error(`Wall openings overlap near offset {o.Offset}`, 2)
		end
		if o.Top > height or o.Bottom < 0 or o.Top <= o.Bottom then
			error(`Wall opening at offset {o.Offset} has invalid Bottom/Top`, 2)
		end
		segment(cursor, a, 0, height, style, thickness, "Wall")
		segment(a, b, 0, o.Bottom, style, thickness, "Sill")
		segment(a, b, o.Top, height, style, thickness, "Header")
		if o.Fill then
			segment(a, b, o.Bottom, o.Top, o.Fill, math.max(thickness * 0.4, 0.2), "Pane")
		end
		cursor = b
	end
	segment(cursor, half, 0, height, style, thickness, "Wall")
end

return Wall
