--!strict
-- Placeholder interiors for each room type. A fixture function receives the room
-- model, the room's centre CFrame at wall base, its size (W, H, D) and its layout
-- entry. Room-local axes: Front = -Z, Back = +Z, Left = -X, Right = +X.
-- Everything here is set dressing only: no gameplay behaviour.

local Hazard = require(script.Parent.Components.Hazard)
local Lights = require(script.Parent.Components.Lights)
local Parts = require(script.Parent.Components.Parts)
local Room = require(script.Parent.Components.Room)
local Sign = require(script.Parent.Components.Sign)
local Theme = require(script.Parent.Theme)

export type FixtureFn = (model: Model, cf: CFrame, size: Vector3, def: any) -> ()

local S = Theme.Styles
local FLOOR = Room.FLOOR_TOP

local function box(model: Instance, name: string, cf: CFrame, size: Vector3, style: Theme.Style, collide: boolean?)
	return Parts.block({
		Name = name,
		Size = size,
		CFrame = cf,
		Style = style,
		Parent = model,
		CanCollide = collide,
	})
end

-- Box resting on the floor at room-local (x, z).
local function onFloor(
	model: Instance,
	name: string,
	cf: CFrame,
	x: number,
	z: number,
	size: Vector3,
	style: Theme.Style
)
	return box(model, name, cf * CFrame.new(x, FLOOR + size.Y / 2, z), size, style)
end

-- Sign mounted high on the inside of the back wall, facing into the room.
local function backWallSign(model: Instance, cf: CFrame, size: Vector3, text: string)
	local inside = size.Z / 2 - 1.3
	Sign.build(model, "RoomSign", cf * CFrame.new(0, size.Y - 3, inside), math.min(14, size.X - 4), 2.2, text)
end

local function console(model: Instance, cf: CFrame, x: number, z: number, width: number)
	-- Desk facing +Z (toward the back wall) with an angled screen.
	onFloor(model, "ConsoleDesk", cf, x, z, Vector3.new(width, 3, 3), S.MetalDark)
	box(
		model,
		"ConsoleScreen",
		cf * CFrame.new(x, FLOOR + 4.2, z + 0.8) * CFrame.Angles(math.rad(-20), 0, 0),
		Vector3.new(width - 1, 2.2, 0.2),
		S.Screen,
		false
	)
end

local Fixtures: { [string]: FixtureFn } = {}

Fixtures.Security = function(model, cf, size, def)
	local w, d = size.X, size.Z
	-- Scanner gate just inside the entrance.
	local gz = -d / 2 + 5
	for _, x in { -4, 4 } do
		onFloor(model, "ScannerPillar", cf, x, gz, Vector3.new(1, 8, 1.6), S.MetalPanel)
	end
	box(model, "ScannerHeader", cf * CFrame.new(0, FLOOR + 8.3, gz), Vector3.new(9, 0.6, 1.6), S.MetalPanel)
	box(model, "ScannerStrip", cf * CFrame.new(0, FLOOR + 7.9, gz), Vector3.new(7, 0.15, 0.8), S.LightCold, false)
	Hazard.floorStripes(model, cf * CFrame.new(0, FLOOR, gz), 7, 3, 1)

	-- Guard booth in the front-left corner with a tinted window.
	local bx, bz = -w / 2 + 4.5, -d / 2 + 5
	onFloor(model, "BoothCounter", cf, bx, bz, Vector3.new(6, 3.5, 6), S.MetalDark)
	box(model, "BoothGlass", cf * CFrame.new(bx + 3.05, FLOOR + 5.75, bz), Vector3.new(0.2, 4.5, 6), S.TintedGlass)
	box(model, "BoothRoof", cf * CFrame.new(bx, FLOOR + 8.2, bz), Vector3.new(6.4, 0.4, 6.4), S.MetalPanel)

	Lights.emergency(model, cf * CFrame.new(0, size.Y - 1.5, -d / 2 + 1.4) * CFrame.Angles(0, math.pi, 0))
	backWallSign(model, cf, size, def.Label or "SECURITY")
end

Fixtures.Control = function(model, cf, size, _def)
	local d = size.Z
	-- Consoles face the observation window in the back wall.
	console(model, cf, -5, d / 2 - 5, 8)
	console(model, cf, 5, d / 2 - 5, 8)
	for _, x in { -5, 5 } do
		onFloor(model, "Chair", cf, x, d / 2 - 9, Vector3.new(2, 2, 2), S.MetalPanel)
	end
	-- Wall monitor bank on the right wall, facing -X into the room.
	box(model, "MonitorBank", cf * CFrame.new(size.X / 2 - 1.15, FLOOR + 7, -2), Vector3.new(0.3, 4, 10), S.MetalDark)
	box(
		model,
		"MonitorScreens",
		cf * CFrame.new(size.X / 2 - 1.35, FLOOR + 7, -2),
		Vector3.new(0.1, 3.4, 9.4),
		S.Screen,
		false
	)
	Lights.emergency(model, cf * CFrame.new(-size.X / 2 + 1.4, size.Y - 1.5, 0) * CFrame.Angles(0, -math.pi / 2, 0))
end

Fixtures.Equipment = function(model, cf, size, def)
	local w, d = size.X, size.Z
	-- Lockers along the front wall.
	for i = 0, 3 do
		onFloor(model, "Locker", cf, -w / 2 + 3 + i * 3.2, -d / 2 + 2.2, Vector3.new(3, 7, 2.2), S.MetalPanel)
	end
	-- Shelving racks along the left wall.
	for _, z in { -3, 5 } do
		local rx = -w / 2 + 2.2
		for _, y in { 0.2, 3, 5.8 } do
			box(model, "Shelf", cf * CFrame.new(rx, FLOOR + y + 0.1, z), Vector3.new(2.4, 0.2, 7), S.MetalDark)
		end
		for _, dz in { -3.4, 3.4 } do
			onFloor(model, "RackPost", cf, rx, z + dz, Vector3.new(2.4, 6.4, 0.2), S.MetalDark)
		end
	end
	-- Crates.
	onFloor(model, "Crate", cf, 4, 4, Vector3.new(4, 3, 4), S.Rust)
	onFloor(model, "Crate", cf, 8, 5, Vector3.new(3, 2.5, 3), S.Rust)
	onFloor(model, "Crate", cf, 5.5, 4.5, Vector3.new(2.5, 2, 2.5), S.MetalPanel)
	backWallSign(model, cf, size, def.Label or "EQUIPMENT")
end

Fixtures.Research = function(model, cf, size, def)
	local w, d = size.X, size.Z
	-- Two lab benches down the middle.
	for _, x in { -5, 5 } do
		onFloor(model, "LabBench", cf, x, 6, Vector3.new(4, 3.2, 16), S.MetalPanel)
		box(model, "BenchTop", cf * CFrame.new(x, FLOOR + 3.3, 6), Vector3.new(4.4, 0.2, 16.4), S.MetalDark)
	end
	-- Analysis terminal at the back wall.
	console(model, cf, 0, d / 2 - 4, 10)
	-- Cabinets near the front corners.
	-- (kept clear of the chamber doors on the side walls)
	onFloor(model, "Cabinet", cf, -w / 2 + 2.5, -d / 2 + 3, Vector3.new(3, 6, 4), S.MetalDark)
	onFloor(model, "Cabinet", cf, w / 2 - 2.5, -d / 2 + 3, Vector3.new(3, 6, 4), S.MetalDark)
	backWallSign(model, cf, size, def.Label or "RESEARCH")
end

Fixtures.Containment = function(model, cf, size, def)
	local w, d = size.X, size.Z
	-- Empty chamber: striped hazard boundary, drain, two red beacons, status sign.
	Hazard.floorBorder(model, cf * CFrame.new(0, FLOOR, 2), w - 6, d - 10, 1.2, 3)
	Parts.block({
		Name = "Drain",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 5, 5),
		CFrame = cf * CFrame.new(0, FLOOR + 0.05, 2) * CFrame.Angles(0, 0, math.pi / 2),
		Style = S.MetalDark,
		Parent = model,
		CanCollide = false,
	})
	for _, x in { -w / 2 + 1.4, w / 2 - 1.4 } do
		local facing = if x < 0 then -math.pi / 2 else math.pi / 2
		Lights.emergency(model, cf * CFrame.new(x, size.Y - 1.5, d / 2 - 4) * CFrame.Angles(0, facing, 0))
	end
	-- Camera housing in a back corner.
	box(
		model,
		"Camera",
		cf * CFrame.new(w / 2 - 2, size.Y - 1.2, d / 2 - 2),
		Vector3.new(1, 1, 1.8),
		S.MetalDark,
		false
	)
	backWallSign(model, cf, size, `{def.Label or "CONTAINMENT"}\nSTATUS: EMPTY`)
end

return Fixtures
