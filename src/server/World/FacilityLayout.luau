--!strict
-- Layout of a starting containment facility, in plot-local studs.
-- Every player's facility is built from this one table, so changing it here
-- changes all eight plots.
--
-- Plot space: origin at the centre of the plot at ground level. The plot's FRONT
-- (-Z) faces the avenue. X = Vector2.X, Z = Vector2.Y for the 2D values below.
--
-- Rooms are axis-aligned rectangles. Two rooms that touch can be joined with a
-- Connection (a door or a window cut through both walls); the builder works out
-- which walls they share. Connection.Offset slides the opening along the shared
-- wall from the middle of the shared section.

-- ExteriorDoors[].SecurityDoor: id of a future owner-controlled door fitted in that doorway.
export type RoomDef = {
	Name: string,
	Type: string, -- selects interior fixtures (see World/Fixtures)
	Label: string?, -- text for in-room signage
	Center: Vector2,
	Size: Vector2,
	WallStyle: string?,
	FloorStyle: string?,
	Lights: number?,
	ColdLights: boolean?,
	ExteriorDoors: {
		{
			Side: "Front" | "Back" | "Left" | "Right",
			Offset: number,
			Width: number,
			SecurityDoor: string?,
		}
	}?,
}

export type ConnectionDef = {
	A: string,
	B: string,
	Kind: "Door" | "Window",
	Width: number,
	Offset: number?,
	Bottom: number?, -- windows only
	Top: number?, -- windows only
}

export type ExpansionSlotDef = {
	Name: string,
	Center: Vector2,
	Size: Vector2,
	SignOffset: Vector2?, -- slot-local position of its "reserved" sign (default: front edge)
}

local v2 = Vector2.new

local FacilityLayout = {
	PlotSize = v2(120, 120),
	PadTop = 0.2, -- top of the plot's concrete pad above ground

	RoomHeight = 14,
	WallThickness = 1,
	DoorHeight = 9,
	DefaultWallStyle = "Concrete",
	DefaultFloorStyle = "MetalFloor",

	-- Building: x -40..40, z -36..28. Front row is 24 deep, back row 40 deep.
	Rooms = {
		{
			Name = "SecurityEntrance",
			Type = "Security",
			Label = "SECURITY CHECKPOINT",
			Center = v2(0, -24),
			Size = v2(28, 24),
			Lights = 2,
			ExteriorDoors = { { Side = "Front", Offset = 0, Width = 10, SecurityDoor = "MainEntrance" } },
		},
		{
			Name = "EquipmentArea",
			Type = "Equipment",
			Label = "EQUIPMENT",
			Center = v2(-27, -24),
			Size = v2(26, 24),
			Lights = 2,
		},
		{
			Name = "ControlRoom",
			Type = "Control",
			Label = "CONTROL ROOM",
			Center = v2(27, -24),
			Size = v2(26, 24),
			Lights = 2,
			ColdLights = true,
		},
		{
			Name = "ContainmentChamberA",
			Type = "Containment",
			Label = "CONTAINMENT A",
			Center = v2(-27, 8),
			Size = v2(26, 40),
			WallStyle = "ReinforcedConcrete",
			Lights = 2,
			ColdLights = true,
		},
		{
			Name = "ResearchStation",
			Type = "Research",
			Label = "RESEARCH",
			Center = v2(0, 8),
			Size = v2(28, 40),
			Lights = 3,
			ColdLights = true,
		},
		{
			Name = "ContainmentChamberB",
			Type = "Containment",
			Label = "CONTAINMENT B",
			Center = v2(27, 8),
			Size = v2(26, 40),
			WallStyle = "ReinforcedConcrete",
			Lights = 2,
			ColdLights = true,
		},
	} :: { RoomDef },

	Connections = {
		{ A = "SecurityEntrance", B = "EquipmentArea", Kind = "Door", Width = 8 },
		{ A = "SecurityEntrance", B = "ControlRoom", Kind = "Door", Width = 8 },
		{ A = "SecurityEntrance", B = "ResearchStation", Kind = "Door", Width = 10 },
		{ A = "ResearchStation", B = "ContainmentChamberA", Kind = "Door", Width = 6, Offset = -12 },
		{
			A = "ResearchStation",
			B = "ContainmentChamberA",
			Kind = "Window",
			Width = 16,
			Offset = 6,
			Bottom = 3,
			Top = 11,
		},
		{ A = "ResearchStation", B = "ContainmentChamberB", Kind = "Door", Width = 6, Offset = -12 },
		{
			A = "ResearchStation",
			B = "ContainmentChamberB",
			Kind = "Window",
			Width = 16,
			Offset = 6,
			Bottom = 3,
			Top = 11,
		},
		-- Observation window from the control room into chamber B.
		{ A = "ControlRoom", B = "ContainmentChamberB", Kind = "Window", Width = 14, Bottom = 4, Top = 10 },
	} :: { ConnectionDef },

	-- Reserved ground for future expansions (marked, empty). Must stay inside the plot.
	ExpansionSlots = {
		{ Name = "RearBay", Center = v2(0, 44), Size = v2(100, 24) },
		-- Phase 7E: widened to the side yard between the building and the plot edge for
		-- chambers E and F; the sign stands in the gap between them.
		{ Name = "EastWing", Center = v2(50, -4), Size = v2(20, 60), SignOffset = v2(0, 0) },
	} :: { ExpansionSlotDef },

	-- Containment chambers built in an expansion bay when bought (Phase 5 upgrades
	-- ThirdChamber / FourthChamber; Phase 7E FifthChamber / SixthChamber). Same
	-- fixtures as A and B; the door opens onto the yard. Must stay inside their bay
	-- (LayoutValidator). Turn: quarter turns about the vertical axis (1 = the room's
	-- front faces -X, the building); Size stays in the room's own frame (X = width
	-- along the device wall, Y = depth), so its footprint is Size swapped.
	ExpansionChambers = {
		C = {
			Name = "ContainmentChamberC",
			Type = "Containment",
			Label = "CONTAINMENT C",
			Bay = "RearBay",
			Center = v2(-25, 44),
			Size = v2(26, 22),
			WallStyle = "ReinforcedConcrete",
			Lights = 2,
			ColdLights = true,
			ExteriorDoors = { { Side = "Left", Offset = -5, Width = 6 } },
		},
		D = {
			Name = "ContainmentChamberD",
			Type = "Containment",
			Label = "CONTAINMENT D",
			Bay = "RearBay",
			Center = v2(25, 44),
			Size = v2(26, 22),
			WallStyle = "ReinforcedConcrete",
			Lights = 2,
			ColdLights = true,
			ExteriorDoors = { { Side = "Right", Offset = -5, Width = 6 } },
		},
		-- Phase 7E: the east wing, turned so the device wall backs onto chamber B and
		-- the door opens to the open yard at each end (E south, F north).
		E = {
			Name = "ContainmentChamberE",
			Type = "Containment",
			Label = "CONTAINMENT E",
			Bay = "EastWing",
			Center = v2(50, -20),
			Size = v2(26, 20),
			Turn = 1,
			WallStyle = "ReinforcedConcrete",
			Lights = 1,
			ColdLights = true,
			ExteriorDoors = { { Side = "Right", Offset = -2, Width = 6 } },
		},
		F = {
			Name = "ContainmentChamberF",
			Type = "Containment",
			Label = "CONTAINMENT F",
			Bay = "EastWing",
			Center = v2(50, 12),
			Size = v2(26, 20),
			Turn = 1,
			WallStyle = "ReinforcedConcrete",
			Lights = 1,
			ColdLights = true,
			ExteriorDoors = { { Side = "Left", Offset = -2, Width = 6 } },
		},
	} :: { [string]: RoomDef & { Bay: string, Turn: number? } },

	-- Owner sign in the front yard, facing the avenue.
	Sign = { Center = v2(-22, -54), Width = 18, Height = 5, Post = 3 },

	-- Where the owner appears, and the point they face.
	Spawn = { Position = v2(0, -48), LookAt = v2(0, 0) },

	-- Driveway from the plot's front edge to the security entrance.
	Driveway = { Width = 14 },

	-- Yard lamps (base positions); the lamp arm points toward -Z.
	Lamps = { v2(14, -54), v2(-50, -30) },
}

return FacilityLayout
