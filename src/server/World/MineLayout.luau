--!strict
-- Layout of the second exploration zone, The Hollow Mines (Phase 7B), in world studs.
-- An enclosed underground complex east of the hub (x 260..612), reached only by the
-- mine lift in the hub's north-east corner. Server-only: clients never see the
-- hidden spawn points.
--
-- The mine is drawn on a grid of Cell-stud squares (Map). Each character is a cell:
--   #  solid rock            .  tunnel (low ceiling)       C  central cavern (high)
--   R  research station      M  machinery hall             c  crystal grotto
--   S  safe checkpoint (lift, extraction; anomalies never go here)
-- MineBuilder puts a floor and ceiling over every open cell and a rock wall wherever
-- an open cell meets rock, so tunnels and junctions need no hand-placed walls.
-- Row 0 is the north edge (z = Origin.Z); columns run east from Origin.X.
--
--   checkpoint (SW) --main haulage--> machinery hall / east shaft
--        |                                   |
--   west shaft ----- central cavern ------ east pocket (hidden)
--        |                 |                 |
--   north drift --- research station --- crystal grotto (NE)

local ZoneInfo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").ZoneInfo)

local info = ZoneInfo.Zones.HollowMines

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
export type CellRef = { number } -- { row, column }, 0-based

local CELL = 16
local ORIGIN = Vector3.new(260, 0, -168)

-- Centre of a cell at floor level.
local function cell(row: number, col: number, y: number?): Vector3
	return Vector3.new(ORIGIN.X + col * CELL + CELL / 2, y or 0, ORIGIN.Z - row * CELL - CELL / 2)
end

local MineLayout = {
	Name = info.Name,
	DisplayName = info.DisplayName,
	Bounds = info.Bounds :: Rect,
	SafeZone = info.SafeZone :: Rect,
	-- Rows 0-21 only: the checkpoint rows (22+) and the haulage tunnel next to them
	-- stay free of anomalies.
	AnomalyBounds = { MinX = 260, MaxX = 612, MinZ = -516, MaxZ = -168 } :: Rect,

	Cell = CELL,
	Origin = ORIGIN,
	cell = cell,

	Map = {
		"######################",
		"##.......#####.......#",
		"##.#####.#RRR#.#####.#",
		"##.#####..RRR..#ccc#.#",
		"##.####.###.####ccc#.#",
		"#...###.###.###.#.##.#",
		"#.#.###.....###.#.##.#",
		"#.#.######.####...##.#",
		"#.#..###CCCCCC###.##.#",
		"#.##.##CCCCCCCC##.##.#",
		"#.##...CCCCCCCC.....##",
		"#.####.CCCCCCCC##.####",
		"#..###.CCCCCCCC##.#..#",
		"##.###.CCCCCCCC...#..#",
		"##.....CCCCCCCC##.#..#",
		"##.###..CCCCCC###.##.#",
		"##.#####.####.###.##.#",
		"##.#MMM#.####.###....#",
		"##..MMM...###.####.###",
		"##.#MMM##.###.####.###",
		"##.####...###......###",
		"##.####.#####.####.###",
		"#SSSSS#.......####.###",
		"#SSSSS.........###...#",
		"#SSSSS####.#.....#...#",
		"#SSSSS####...##.....##",
		"######################",
	},

	-- Ceiling height (studs above the floor) by cell kind. The cavern reaches the cap.
	Heights = { ["."] = 13, C = 30, R = 16, M = 18, c = 14, S = 18 } :: { [string]: number },
	CapHeight = 30, -- one rock slab over the whole mine: no sky anywhere
	WallThickness = 4,

	-- Depth for anomaly spawn rules is measured from here (the bottom of the lift).
	Entrance = cell(25, 2),
	-- Spawn point light: 1 at a lamp, 0 at this distance (lamps are close together here).
	LightReach = 30,

	-- Lift: hub headframe (north-east corner of the hub, by the perimeter wall) and
	-- the cage at the bottom. Players arrive standing in front of the cage.
	HubLift = { Position = Vector3.new(172, 0, -598), Facing = Vector3.new(-1, 0, 0) },
	MineLift = { Position = cell(25, 1), Facing = Vector3.new(1, 0, 0) },

	-- Hidden anomaly spawn locations (no markers). Tags: Tunnel, Cavern, Crystal,
	-- Research, Machinery (anomaly definitions pick by tag).
	SpawnPoints = {
		{ Id = "HM01", Position = cell(1, 5), Tags = { "Tunnel" } },
		{ Id = "HM02", Position = cell(1, 18), Tags = { "Tunnel" } },
		{ Id = "HM03", Position = cell(3, 17), Tags = { "Crystal" } },
		{ Id = "HM04", Position = cell(4, 18), Tags = { "Crystal" } },
		{ Id = "HM05", Position = cell(2, 11), Tags = { "Research" } },
		{ Id = "HM06", Position = cell(9, 9), Tags = { "Cavern" } },
		{ Id = "HM07", Position = cell(11, 12), Tags = { "Cavern", "Crystal" } },
		{ Id = "HM08", Position = cell(14, 10), Tags = { "Cavern" } },
		{ Id = "HM09", Position = cell(12, 20), Tags = { "Tunnel", "Crystal" } },
		{ Id = "HM10", Position = cell(17, 6), Tags = { "Machinery" } },
		{ Id = "HM11", Position = cell(6, 1), Tags = { "Tunnel" } },
		{ Id = "HM12", Position = cell(10, 18), Tags = { "Tunnel" } },
		{ Id = "HM13", Position = cell(20, 15), Tags = { "Tunnel" } },
	},

	-- Mine-cart rails (cell polylines): the main haulage way and the cavern spur.
	Rails = {
		{ { 23, 6 }, { 23, 13 }, { 20, 13 }, { 20, 18 }, { 17, 18 } },
		{ { 22, 7 }, { 20, 7 }, { 20, 9 }, { 18, 9 }, { 18, 8 }, { 15, 8 } },
	} :: { { CellRef } },

	-- Glowing crystal formations: cell, size (1 = small), colour key (Crystals table).
	-- Work-light towers in the central cavern (cells), left behind by the miners.
	WorkLights = { { 9, 8 }, { 9, 13 }, { 14, 8 }, { 14, 13 } } :: { CellRef },

	Crystals = {
		{ Cell = { 3, 17 }, Size = 1.4, Color = "Violet", Light = true },
		{ Cell = { 3, 18 }, Size = 1, Color = "Violet" },
		{ Cell = { 4, 16 }, Size = 1.2, Color = "Teal" },
		{ Cell = { 4, 18 }, Size = 0.9, Color = "Violet" },
		{ Cell = { 11, 10 }, Size = 3, Color = "Violet", Light = true }, -- the great formation
		{ Cell = { 9, 8 }, Size = 1.2, Color = "Teal" },
		{ Cell = { 14, 13 }, Size = 1.5, Color = "Teal", Light = true },
		{ Cell = { 8, 12 }, Size = 1, Color = "Violet" },
		{ Cell = { 13, 19 }, Size = 1.1, Color = "Teal", Light = true },
		{ Cell = { 12, 20 }, Size = 0.8, Color = "Violet" },
		{ Cell = { 1, 3 }, Size = 0.7, Color = "Teal" },
		{ Cell = { 6, 9 }, Size = 0.8, Color = "Violet" },
	},
	CrystalColors = {
		Violet = Color3.fromRGB(150, 70, 255),
		Teal = Color3.fromRGB(70, 220, 200),
	} :: { [string]: Color3 },

	-- Props and set pieces (MineBuilder site builders). Facing: the side the front faces.
	Sites = {
		{ Kind = "Checkpoint", Cell = { 23, 3 } },
		{ Kind = "ResearchStation", Cell = { 2, 11 } },
		{ Kind = "Machinery", Cell = { 18, 5 } },
		{ Kind = "Collapse", Cell = { 25, 12 } },
		{ Kind = "Collapse", Cell = { 7, 17 } },
		{ Kind = "Cart", Cell = { 23, 9 } },
		{ Kind = "Cart", Cell = { 20, 16 }, Tipped = true },
		{ Kind = "Cart", Cell = { 17, 8 } },
		{ Kind = "Camp", Cell = { 24, 20 } },
		{ Kind = "Barricade", Cell = { 21, 7 } },
		{ Kind = "Drill", Cell = { 13, 8 } },
	},

	-- Story signs: cell, wall the sign hangs on ("N", "S", "E", "W"), text.
	Notes = {
		{
			Cell = { 22, 5 },
			Wall = "N",
			Text = "HOLLOW MINES // LIFT 2\nCHECKPOINT - SAFE AREA\nEXTRACTION: LIFT ONLY",
		},
		{ Cell = { 23, 7 }, Wall = "S", Text = "SHIFT 3 LOG\nVOICES IN THE EAST SHAFT.\nNOBODY WAS THERE." },
		{ Cell = { 18, 8 }, Wall = "S", Text = "DRILL 4 STOPPED AT 03:40\nCREW REFUSED TO GO BACK\nFOR THE TOOLS." },
		{ Cell = { 10, 6 }, Wall = "N", Text = "COUNT THE SIGNALS.\nIF THERE ARE TWO,\nONE OF THEM IS LYING." },
		{ Cell = { 3, 12 }, Wall = "S", Text = "RESEARCH STATION HOLLOW-2\nEVACUATED\nSAMPLES LEFT IN PLACE" },
		{ Cell = { 5, 17 }, Wall = "E", Text = "CRYSTAL YIELD UP 400%\nHEADACHES, RINGING EARS.\nKEEP SHIFTS SHORT." },
		{ Cell = { 12, 19 }, Wall = "N", Text = "DEAD END\nIT SOUNDED LIKE\nTHE CAGE COMING DOWN" },
	},
}

return MineLayout
