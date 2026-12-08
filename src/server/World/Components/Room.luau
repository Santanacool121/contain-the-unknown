--!strict
-- A rectangular room: floor plate, four walls (with door/window openings),
-- ceiling, and ceiling lights. Walls sit inside the room's footprint, so two
-- rooms placed edge to edge never overlap.
--
-- Room-local axes: Front = -Z, Back = +Z, Left = -X, Right = +X.
-- An opening's Offset is measured along its wall from the room's centre.

local Lights = require(script.Parent.Lights)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)
local Wall = require(script.Parent.Wall)

export type Side = "Front" | "Back" | "Left" | "Right"

export type RoomOpening = {
	Side: Side,
	Offset: number,
	Width: number,
	Bottom: number,
	Top: number,
	Fill: Theme.Style?,
}

export type RoomSpec = {
	Name: string,
	Size: Vector3, -- width (X), wall height (Y), depth (Z)
	WallThickness: number,
	WallStyle: Theme.Style,
	FloorStyle: Theme.Style,
	Ceiling: boolean?,
	Lights: number?, -- ceiling light count, spread along the room's longer axis
	ColdLights: boolean?,
}

local FLOOR_THICKNESS = 0.3

local Room = {
	FLOOR_TOP = FLOOR_THICKNESS,
}

-- cf: centre of the room at the base of the walls.
function Room.build(parent: Instance, cf: CFrame, spec: RoomSpec, openings: { RoomOpening }): Model
	local model = Parts.model(spec.Name, parent)
	local w, h, d, t = spec.Size.X, spec.Size.Y, spec.Size.Z, spec.WallThickness

	Parts.block({
		Name = "Floor",
		Size = Vector3.new(w, FLOOR_THICKNESS, d),
		CFrame = cf * CFrame.new(0, FLOOR_THICKNESS / 2, 0),
		Style = spec.FloorStyle,
		Parent = model,
	})

	local bySide: { [Side]: { Wall.Opening } } = { Front = {}, Back = {}, Left = {}, Right = {} }
	for _, o in openings do
		table.insert(
			bySide[o.Side],
			{ Offset = o.Offset, Width = o.Width, Bottom = o.Bottom, Top = o.Top, Fill = o.Fill }
		)
	end

	local walls = Parts.model("Walls", model)
	local inner = d - t * 2
	Wall.build(walls, cf * CFrame.new(0, 0, -d / 2 + t / 2), "X", w, h, t, spec.WallStyle, bySide.Front)
	Wall.build(walls, cf * CFrame.new(0, 0, d / 2 - t / 2), "X", w, h, t, spec.WallStyle, bySide.Back)
	Wall.build(walls, cf * CFrame.new(-w / 2 + t / 2, 0, 0), "Z", inner, h, t, spec.WallStyle, bySide.Left)
	Wall.build(walls, cf * CFrame.new(w / 2 - t / 2, 0, 0), "Z", inner, h, t, spec.WallStyle, bySide.Right)

	if spec.Ceiling ~= false then
		Parts.block({
			Name = "Ceiling",
			Size = Vector3.new(w, 1, d),
			CFrame = cf * CFrame.new(0, h + 0.5, 0),
			Style = Theme.Styles.ConcreteDark,
			Parent = model,
		})
	end

	local count = spec.Lights or 0
	if count > 0 then
		local alongZ = d >= w
		local span = (if alongZ then d else w) - t * 2
		local fixtureLength = math.min(8, (if alongZ then w else d) * 0.5)
		for i = 1, count do
			local p = -span / 2 + span * (i - 0.5) / count
			local pos = if alongZ then Vector3.new(0, h - 0.4, p) else Vector3.new(p, h - 0.4, 0)
			-- Fixture strips run across the long axis.
			local rot = if alongZ then CFrame.identity else CFrame.Angles(0, math.pi / 2, 0)
			Lights.ceiling(
				model,
				cf * CFrame.new(pos) * rot,
				fixtureLength,
				{ Cold = spec.ColdLights, Shadows = i == 1 } -- one shadow caster per room (Phase 6)
			)
		end
	end

	return model
end

-- Local position (room space) of the centre of a wall, at floor level.
function Room.wallCenter(size: Vector3, thickness: number, side: Side): Vector3
	local w, d = size.X, size.Z
	if side == "Front" then
		return Vector3.new(0, 0, -d / 2 + thickness / 2)
	elseif side == "Back" then
		return Vector3.new(0, 0, d / 2 - thickness / 2)
	elseif side == "Left" then
		return Vector3.new(-w / 2 + thickness / 2, 0, 0)
	else
		return Vector3.new(w / 2 - thickness / 2, 0, 0)
	end
end

-- True for walls that run along Z (Left/Right).
function Room.isSideWall(side: Side): boolean
	return side == "Left" or side == "Right"
end

return Room
