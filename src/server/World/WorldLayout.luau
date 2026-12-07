--!strict
-- Layout of the hub world, in world studs. Ground level is Y = 0.
-- North is -Z: headquarters at the south end, the avenue runs north past the
-- eight facility plots to the gate into the exploration zone.
--
--   z = -640  ===[ GATE ]===     perimeter wall
--             7 |avenue| 8
--             5 |      | 6
--             3 |      | 4
--             1 |      | 2
--   z =   20     [plaza]  spawn
--   z =   76     [  HQ  ]
--   z =  140  ==========        perimeter wall

local v2 = Vector2.new
local rgb = Color3.fromRGB

export type PlotDef = {
	Id: number,
	Position: Vector3, -- plot centre at ground level; the plot's front faces the avenue (x = 0)
}

local WorldLayout = {
	-- Ends at the north wall's outer face; the exploration zone (ZoneLayout) has its own ground beyond it.
	Ground = { MinX = -220, MaxX = 220, MinZ = -643, MaxZ = 160 },

	Perimeter = { MinX = -200, MaxX = 200, MinZ = -640, MaxZ = 140, Height = 28, Thickness = 6 },

	-- Main avenue along Z at x = 0.
	Avenue = { FromZ = 0, ToZ = -632, Width = 28, SidewalkWidth = 6, LampSpacing = 70, DashSpacing = 18 },

	Plaza = { Center = v2(0, 20), Size = v2(120, 40) },
	SpawnPad = { Position = Vector3.new(0, 0, 14), Size = 12 },

	Headquarters = { Center = v2(0, 76), Size = v2(100, 68), Height = 22, DoorWidth = 20, DoorHeight = 14 },

	Plots = {
		{ Id = 1, Position = Vector3.new(-90, 0, -70) },
		{ Id = 2, Position = Vector3.new(90, 0, -70) },
		{ Id = 3, Position = Vector3.new(-90, 0, -210) },
		{ Id = 4, Position = Vector3.new(90, 0, -210) },
		{ Id = 5, Position = Vector3.new(-90, 0, -350) },
		{ Id = 6, Position = Vector3.new(90, 0, -350) },
		{ Id = 7, Position = Vector3.new(-90, 0, -490) },
		{ Id = 8, Position = Vector3.new(90, 0, -490) },
	} :: { PlotDef },

	-- Entrance to the Blackwood Exclusion Zone, in the north perimeter wall.
	-- Open = false rebuilds it sealed (closed blast doors, red seal strip).
	Gate = { Width = 44, Height = 26, Open = true, Label = "BLACKWOOD EXCLUSION ZONE\nAUTHORISED PERSONNEL ONLY" },

	Lighting = {
		ClockTime = 0.2,
		Brightness = 1.2,
		Ambient = rgb(28, 30, 34),
		OutdoorAmbient = rgb(58, 62, 70),
		EnvironmentDiffuseScale = 0.25,
		EnvironmentSpecularScale = 0.4,
		ExposureCompensation = 0.1,
		GlobalShadows = true,
	},
	Atmosphere = {
		Density = 0.36,
		Offset = 0.1,
		Color = rgb(96, 102, 108),
		Decay = rgb(48, 52, 58),
		Glare = 0,
		Haze = 1.6,
	},
	ColorCorrection = { Brightness = 0.02, Contrast = 0.12, Saturation = -0.3, TintColor = rgb(222, 230, 236) },
	Bloom = { Intensity = 0.5, Size = 24, Threshold = 1.4 },
}

return WorldLayout
