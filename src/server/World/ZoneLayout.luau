--!strict
-- Layout of the first exploration zone, the Blackwood Exclusion Zone, in world
-- studs. It lies north of the hub, behind the exploration gate (z = -640).
--
--   z = -1040  ===== cliffs ===[ sealed bunker ]=====
--              Relay 9 (Void site, beacon tower)   Birch station (east, catwalk)
--     Scorched clearing     winding trail
--              Outpost Alder (west)
--   z = -702   [ checkpoint: safe zone + extraction ]
--   z = -640   ===[ GATE ]===  (hub)
--
-- Server-only (ServerScriptService): clients never see the hidden spawn points.
-- Trees, rocks and undergrowth are scattered by a seeded generator (ZoneBuilder),
-- avoiding the trails, sites, power line and spawn points, so the layout is
-- identical on every server.

local ZoneInfo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").ZoneInfo)

local v3 = Vector3.new
local info = ZoneInfo.Zones.Blackwood

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

export type SpawnPointDef = {
	Id: string,
	Position: Vector3, -- ground level
	Tags: { string }, -- Forest, Clearing, Outpost, Ruins (anomaly definitions pick by tag)
}

export type SiteDef = {
	Name: string,
	Kind: string, -- builder in ZoneBuilder: Alder, Birch, Relay, Bunker, Clearing, Truck, Barrels, Floodlight
	Position: Vector3,
	Facing: Vector3, -- direction the site's front faces
	Clearance: number, -- radius kept free of trees and rocks
}

local ZoneLayout = {
	-- Name, bounds and safe zone are public (Shared/ZoneInfo) so clients can react
	-- to entering the zone.
	Name = info.Name,
	DisplayName = info.DisplayName,
	Bounds = info.Bounds :: Rect,

	-- Checkpoint behind the gate. Anomalies never spawn or move here.
	SafeZone = info.SafeZone :: Rect,

	-- Anomalies spawn and move only inside this rectangle.
	AnomalyBounds = { MinX = -186, MaxX = 186, MinZ = -1026, MaxZ = -716 } :: Rect,

	CliffHeight = 46,
	TrailWidth = 9,

	-- Winding trails (polylines). The first is the main trail from the checkpoint.
	Trails = {
		{
			v3(0, 0, -702),
			v3(-14, 0, -745),
			v3(-46, 0, -790),
			v3(-52, 0, -840),
			v3(-24, 0, -885),
			v3(18, 0, -915),
			v3(44, 0, -955),
			v3(58, 0, -984),
		},
		{ v3(-46, 0, -790), v3(-80, 0, -797), v3(-104, 0, -800) },
		{ v3(18, 0, -915), v3(58, 0, -903), v3(90, 0, -886) },
		{ v3(-52, 0, -840), v3(-96, 0, -880), v3(-122, 0, -936) },
		-- Up to the sealed bunker in the north cliff.
		{ v3(-24, 0, -885), v3(-36, 0, -935), v3(-56, 0, -975), v3(-50, 0, -1016) },
	},

	Sites = {
		{ Name = "OutpostAlder", Kind = "Alder", Position = v3(-124, 0, -800), Facing = v3(1, 0, 0), Clearance = 20 },
		{ Name = "OutpostBirch", Kind = "Birch", Position = v3(114, 0, -886), Facing = v3(-1, 0, 0), Clearance = 20 },
		{ Name = "Relay9", Kind = "Relay", Position = v3(62, 0, -1006), Facing = v3(0, 0, 1), Clearance = 20 },
		{ Name = "SealedBunker", Kind = "Bunker", Position = v3(-50, 0, -1032), Facing = v3(0, 0, 1), Clearance = 18 },
		{
			Name = "ScorchedClearing",
			Kind = "Clearing",
			Position = v3(-134, 0, -956),
			Facing = v3(1, 0, 1),
			Clearance = 22,
		},
		{ Name = "WreckedTruck", Kind = "Truck", Position = v3(-30, 0, -730), Facing = v3(0.4, 0, -1), Clearance = 12 },
		{ Name = "LeakingBarrels", Kind = "Barrels", Position = v3(-66, 0, -822), Facing = v3(1, 0, 0), Clearance = 8 },
		{
			Name = "ToppledFloodlight",
			Kind = "Floodlight",
			Position = v3(46, 0, -922),
			Facing = v3(-1, 0, 0),
			Clearance = 9,
		},
	} :: { SiteDef },

	-- Hidden anomaly spawn locations (no markers in the world).
	-- Spawn point light level: 1 at a lamp, 0 at this distance or more (studs).
	LightReach = 60,

	SpawnPoints = {
		{ Id = "BW01", Position = v3(-92, 0, -742), Tags = { "Forest" } },
		{ Id = "BW02", Position = v3(70, 0, -760), Tags = { "Forest" } },
		{ Id = "BW03", Position = v3(142, 0, -802), Tags = { "Forest" } },
		{ Id = "BW04", Position = v3(6, 0, -836), Tags = { "Clearing" } },
		{ Id = "BW05", Position = v3(-112, 0, -822), Tags = { "Outpost" } },
		{ Id = "BW06", Position = v3(104, 0, -868), Tags = { "Outpost" } },
		{ Id = "BW07", Position = v3(-162, 0, -872), Tags = { "Forest" } },
		{ Id = "BW08", Position = v3(150, 0, -944), Tags = { "Forest" } },
		{ Id = "BW09", Position = v3(-134, 0, -956), Tags = { "Clearing", "Ruins" } },
		{ Id = "BW10", Position = v3(66, 0, -998), Tags = { "Ruins" } },
		{ Id = "BW11", Position = v3(-40, 0, -1000), Tags = { "Forest" } },
		{ Id = "BW12", Position = v3(112, 0, -1010), Tags = { "Forest" } },
		{ Id = "BW13", Position = v3(-170, 0, -1010), Tags = { "Forest" } },
		{ Id = "BW14", Position = v3(96, 0, -944), Tags = { "Clearing" } },
	} :: { SpawnPointDef },

	-- Wooden power poles beside the main trail, carrying sagging cables. The line
	-- is broken after the fifth pole; the last pole leans.
	PowerLine = {
		v3(0.6, 0, -726),
		v3(-23.5, 0, -772),
		v3(-41, 0, -816),
		v3(-31, 0, -858),
		v3(1.6, 0, -893.5),
		v3(58, 0, -966),
	},
	PowerLineBreak = 5, -- no cable from this pole to the next

	-- Old wooden fences (polylines); a few rails are missing.
	Fences = {
		{ v3(-54, 0, -782), v3(-78, 0, -788), v3(-100, 0, -792) },
	},

	-- Seeded scatter. Trees are layered conifers (2-3 pyramid tiers); Snags are
	-- dead trees; RidgeTrees stand on the cliff tops as silhouettes in the fog.
	Scatter = {
		Seed = 1337,
		Trees = 110,
		Snags = 14,
		RidgeTrees = 44,
		Rocks = 48,
		Ferns = 52,
		Bushes = 26,
		GroundCover = 22, -- clusters of broad leaves
		Flowers = 30,
		Puddles = 12,
		TreeSpacing = 7, -- minimum distance between trunks
		TrailClearance = 8, -- from the trail centre line
		SpawnClearance = 8, -- spawn points sit in small pockets
		SafeZoneMargin = 8,
		EdgeMargin = 6,
	},

	-- Story signs: { Text, Position, Facing } (text faces Facing).
	Notes = {
		{
			Text = "FIELD LOG 7\nCONTAINMENT FIELD FAILED AT 02:14.\nWE LEFT THE TRUCK.",
			Position = v3(-112, 3, -806),
			Facing = v3(1, 0, 0),
		},
		{
			Text = "IT ONLY MOVES\nWHEN YOU LOOK AWAY",
			Position = v3(100, 3.5, -876),
			Facing = v3(-1, 0, 0),
		},
		{
			Text = "RELAY 9 // EVENT 03\nELECTRONICS FAIL NEAR THE SPHERE\nDO NOT APPROACH",
			Position = v3(52, 3, -989),
			Facing = v3(0, 0, 1),
		},
		{
			Text = "WARNING\nANOMALOUS ACTIVITY\nBEYOND THIS POINT",
			Position = v3(9, 3, -712),
			Facing = v3(0, 0, 1),
		},
	},
}

return ZoneLayout
