--!strict
-- Layout of the third exploration zone, Site Zero (Phase 7C), in world studs: the
-- abandoned original research facility, an enclosed complex west of the hub
-- (x -612..-260, mirroring the Hollow Mines), reached only by the service elevator
-- in the hub's north-west corner. Server-only: clients never see the spawn points.
--
-- Drawn on the same kind of grid as the mines (MineBuilder builds the shell, so
-- LayoutValidator.checkMine checks both). Each character is a cell:
--   #  solid wall        .  corridor               L  laboratory
--   K  security checkpoint                          D  destroyed containment chamber
--   X  reactor hall (full height)                   S  safe entry / extraction
--   v  maintenance vent (low, hidden passage)       R  records room (hidden)
-- Row 0 is the north edge (z = Origin.Z); columns run east from Origin.X.
--
--   NW labs --- north checkpoint --- north chambers (destroyed)
--     |  \vent                                 |
--     |   west chambers           ring corridor round the reactor --- east lab
--     |                                        |
--   SW wreck ---- ring ----(vent)-- records room (hidden)
--                                              |
--                                south checkpoint --- safe entry (elevator)
--
-- Hidden passages: two low vents behind false wall panels (no collision; a vent
-- grille gives them away to anyone looking closely). One links the north-west labs
-- to the west chambers, the other leads from the ring into the sealed records room.

local ZoneInfo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").ZoneInfo)

local info = ZoneInfo.Zones.SiteZero

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
export type CellRef = { number } -- { row, column }, 0-based

local CELL = 16
local ORIGIN = Vector3.new(-612, 0, -168)

-- Centre of a cell at floor level.
local function cell(row: number, col: number, y: number?): Vector3
	return Vector3.new(ORIGIN.X + col * CELL + CELL / 2, y or 0, ORIGIN.Z - row * CELL - CELL / 2)
end

local SiteZeroLayout = {
	Name = info.Name,
	DisplayName = info.DisplayName,
	Bounds = info.Bounds :: Rect,
	SafeZone = info.SafeZone :: Rect,
	-- Rows 0-21 only: the safe entry (rows 22-25) stays free of anomalies.
	AnomalyBounds = { MinX = -612, MaxX = -260, MinZ = -516, MaxZ = -168 } :: Rect,

	Cell = CELL,
	Origin = ORIGIN,
	cell = cell,

	Map = {
		"######################",
		"#LLLLL########DDDDD###",
		"#LLLLL..KKK...DDDDD###",
		"#LLLLL########DDDDD###",
		"#v##.###########.#####",
		"#v##.###########.#####",
		"#v##.###########.#####",
		"#v##..............####",
		"#v##.#####..#####.####",
		"#DD#.##XXXXXXXX##.#LL#",
		"#DD#.##XXXXXXXX##..LL#",
		"#DD..##XXXXXXXX##.#LL#",
		"#DD#...XXXXXXXX...#LL#",
		"####.##XXXXXXXX##.####",
		"####.##XXXXXXXX##.####",
		"####.##XXXXXXXX##.####",
		"####.#####..#####.####",
		"####..............####",
		"####.###v########.####",
		"####.##RRR#######.####",
		"####.##RRR#######.####",
		"#DDDD###########KKK###",
		"#DDDD###########SSSSS#",
		"#DDDD###########SSSSS#",
		"################SSSSS#",
		"################SSSSS#",
		"######################",
	},

	-- Ceiling height by cell kind. The reactor hall reaches the cap.
	Heights = {
		["."] = 12,
		L = 14,
		K = 12,
		D = 16,
		X = 30,
		S = 16,
		v = 7,
		R = 14,
	} :: { [string]: number },
	CapHeight = 30,
	WallThickness = 4,

	-- Depth for spawn rules is measured from here (in front of the elevator).
	Entrance = cell(24, 19),
	-- Spawn point light: 1 at a lamp, 0 at this distance.
	LightReach = 30,

	-- Elevator: the hub head house (north-west corner of the hub, mirroring the mine
	-- lift) and the car at the bottom. Named MineLift so the shared lift code and
	-- LayoutValidator.checkMine read both zones the same way.
	HubLift = { Position = Vector3.new(-172, 0, -598), Facing = Vector3.new(1, 0, 0) },
	MineLift = { Position = cell(24, 20), Facing = Vector3.new(-1, 0, 0) },

	-- Hidden anomaly spawn locations. Tags: Lab, Chamber, Reactor, Corridor,
	-- Checkpoint, Sealed (the hidden records room).
	SpawnPoints = {
		{ Id = "SZ01", Position = cell(2, 3), Tags = { "Lab" } },
		{ Id = "SZ02", Position = cell(10, 19), Tags = { "Lab" } },
		{ Id = "SZ03", Position = cell(2, 16), Tags = { "Chamber" } },
		{ Id = "SZ04", Position = cell(10, 1), Tags = { "Chamber" } },
		{ Id = "SZ05", Position = cell(21, 2), Tags = { "Chamber" } },
		{ Id = "SZ06", Position = cell(10, 9), Tags = { "Reactor" } },
		{ Id = "SZ07", Position = cell(14, 8), Tags = { "Reactor" } },
		{ Id = "SZ08", Position = cell(10, 13), Tags = { "Reactor" } },
		{ Id = "SZ09", Position = cell(7, 9), Tags = { "Corridor" } },
		{ Id = "SZ10", Position = cell(17, 6), Tags = { "Corridor" } },
		{ Id = "SZ11", Position = cell(13, 17), Tags = { "Corridor" } },
		{ Id = "SZ12", Position = cell(2, 9), Tags = { "Checkpoint" } },
		{ Id = "SZ13", Position = cell(20, 8), Tags = { "Sealed" } },
	},

	-- Emergency lamps (red, cells): the only power left in most of the site.
	-- Kept away from the corridor spawn points (the Shade needs the dark).
	EmergencyLights = {
		{ 7, 4 },
		{ 7, 14 },
		{ 4, 16 },
		{ 11, 4 },
		{ 17, 11 },
		{ 17, 17 },
		{ 20, 4 },
		{ 18, 17 },
		{ 10, 18 },
		{ 5, 4 },
		{ 2, 7 },
		{ 2, 12 },
	} :: { CellRef },

	-- Ceiling strips still working (cold white), in the safe entry and a few rooms.
	CeilingLights = {
		{ 23, 17 },
		{ 23, 19 },
		{ 25, 18 },
		{ 2, 9 },
		{ 21, 17 },
		{ 11, 20 },
	} :: { CellRef },

	Crystals = {},
	Rails = {},

	-- Set pieces (SiteZeroBuilder site builders). Wall: for a HiddenPanel, the side of
	-- the cell the vent opens on.
	Sites = {
		{ Kind = "SafeEntry", Cell = { 23, 18 } },
		{ Kind = "Checkpoint", Cell = { 21, 17 }, Facing = "N" },
		{ Kind = "Checkpoint", Cell = { 2, 9 }, Facing = "W" },
		{ Kind = "Lab", Cell = { 2, 3 } },
		{ Kind = "Lab", Cell = { 10, 19 } },
		{ Kind = "DestroyedChamber", Cell = { 2, 16 } },
		{ Kind = "DestroyedChamber", Cell = { 10, 1 } },
		{ Kind = "DestroyedChamber", Cell = { 22, 2 } }, -- SW wreck (its south half is outside AnomalyBounds)
		{ Kind = "Reactor", Cell = { 12, 10 } },
		{ Kind = "Records", Cell = { 19, 8 } },
		{ Kind = "Debris", Cell = { 7, 12 } },
		{ Kind = "Debris", Cell = { 15, 4 } },
		{ Kind = "Debris", Cell = { 17, 14 } },
		{ Kind = "HiddenPanel", Cell = { 3, 1 }, Wall = "S" },
		{ Kind = "HiddenPanel", Cell = { 9, 1 }, Wall = "N" },
		{ Kind = "HiddenPanel", Cell = { 17, 8 }, Wall = "S" },
	},

	-- Story signs: cell, wall ("N", "S", "E", "W"), text. Each must hang on a wall.
	Notes = {
		{
			Cell = { 25, 17 },
			Wall = "S",
			Text = "SITE ZERO // SERVICE ELEVATOR\nSAFE AREA - EXTRACTION\nRIDE THE ELEVATOR UP",
		},
		{ Cell = { 20, 17 }, Wall = "E", Text = "CHECKPOINT SOUTH\nALL STAFF SCANNED\nNO EXCEPTIONS" },
		{ Cell = { 1, 2 }, Wall = "N", Text = "LAB 1 // FIELD THEORY\nSUBJECT ZERO RESPONDS\nTO OBSERVATION" },
		{ Cell = { 9, 20 }, Wall = "N", Text = "LAB 4 // SPECTROMETRY\nREADINGS ARE NOT WRONG.\nTHE ROOM IS." },
		{ Cell = { 1, 16 }, Wall = "N", Text = "CHAMBER 2 BREACHED 02:14\nSEALS HELD 0 SECONDS\nCHAMBERS 3-5 LOST" },
		{ Cell = { 12, 2 }, Wall = "S", Text = "LIGHTS FAILED FIRST.\nTHEN THE SCANNERS.\nTHEN IT WAS HERE." },
		{
			Cell = { 16, 10 },
			Wall = "W",
			Text = "REACTOR OUTPUT 340%\nNOTHING IS DRAWING\nTHE POWER. NOTHING WE BUILT.",
		},
		{ Cell = { 20, 9 }, Wall = "E", Text = "PERSONNEL RECORDS\nSHIFT CHANGE 02:00\nNOBODY SIGNED OUT" },
		{
			Cell = { 23, 1 },
			Wall = "W",
			Text = "IF YOU CAN READ THIS\nDO NOT LOOK FOR THE SHAPE.\nIT IS LOOKING FOR YOU.",
		},
		{ Cell = { 7, 9 }, Wall = "N", Text = "REACTOR RING\nAUTHORISED STAFF ONLY\n<- LABS   CHAMBERS ->" },
	},
}

return SiteZeroLayout
