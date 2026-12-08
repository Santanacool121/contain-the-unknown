--!strict
-- Visual palette for the paranormal research facility look: reinforced concrete,
-- dark metal, industrial lighting, yellow hazard markings, containment glass and
-- red emergency lights. Builders refer to styles by name so the whole look can be
-- retuned here.

export type Style = {
	Color: Color3,
	Material: Enum.Material,
	Transparency: number?,
	Reflectance: number?,
}

local rgb = Color3.fromRGB
local M = Enum.Material

local Styles: { [string]: Style } = {
	Ground = { Color = rgb(34, 36, 33), Material = M.Slate },
	Asphalt = { Color = rgb(30, 30, 32), Material = M.Asphalt },
	Sidewalk = { Color = rgb(74, 75, 76), Material = M.Concrete },

	Concrete = { Color = rgb(88, 89, 90), Material = M.Concrete },
	ConcreteDark = { Color = rgb(56, 58, 60), Material = M.Concrete },
	ReinforcedConcrete = { Color = rgb(66, 68, 70), Material = M.Slate },

	MetalFloor = { Color = rgb(50, 52, 55), Material = M.DiamondPlate },
	MetalDark = { Color = rgb(32, 33, 36), Material = M.Metal },
	MetalPanel = { Color = rgb(62, 64, 68), Material = M.Metal },
	Rust = { Color = rgb(82, 62, 50), Material = M.CorrodedMetal },

	HazardYellow = { Color = rgb(212, 168, 26), Material = M.SmoothPlastic },
	HazardBlack = { Color = rgb(20, 20, 20), Material = M.SmoothPlastic },
	LineYellow = { Color = rgb(190, 150, 30), Material = M.SmoothPlastic },

	-- SmoothPlastic, not Glass: Roblox does not draw transparent parts (anomaly bodies, beams)
	-- behind Glass-material parts, so contained anomalies would be invisible.
	ContainmentGlass = {
		Color = rgb(120, 165, 170),
		Material = M.SmoothPlastic,
		Transparency = 0.68,
		Reflectance = 0.12,
	},
	TintedGlass = { Color = rgb(60, 80, 85), Material = M.Glass, Transparency = 0.45, Reflectance = 0.1 },

	LightWarm = { Color = rgb(255, 230, 190), Material = M.Neon },
	LightCold = { Color = rgb(195, 225, 255), Material = M.Neon },
	Emergency = { Color = rgb(190, 22, 16), Material = M.Neon },
	Screen = { Color = rgb(36, 110, 100), Material = M.Neon },

	-- Blackwood Exclusion Zone: cold blue-green forest in fog. Colours are kept
	-- muted because the zone's atmosphere tints everything teal.
	ForestFloor = { Color = rgb(40, 47, 43), Material = M.Ground },
	Moss = { Color = rgb(42, 56, 46), Material = M.Grass },
	Mud = { Color = rgb(56, 52, 46), Material = M.Mud },
	Puddle = { Color = rgb(34, 46, 54), Material = M.SmoothPlastic, Reflectance = 0.35 },
	Bark = { Color = rgb(58, 40, 34), Material = M.Wood },
	DeadBark = { Color = rgb(40, 34, 30), Material = M.Wood },
	Needles = { Color = rgb(30, 48, 46), Material = M.Grass },
	NeedlesDark = { Color = rgb(23, 37, 38), Material = M.Grass },
	NeedlesFar = { Color = rgb(26, 40, 44), Material = M.SmoothPlastic },
	DeadFoliage = { Color = rgb(38, 46, 36), Material = M.Grass },
	Fern = { Color = rgb(52, 76, 62), Material = M.Grass },
	LilyPad = { Color = rgb(50, 72, 58), Material = M.SmoothPlastic },
	Bush = { Color = rgb(30, 44, 38), Material = M.Grass },
	Flower = { Color = rgb(44, 54, 150), Material = M.Neon, Transparency = 0.25 },
	Vine = { Color = rgb(44, 66, 40), Material = M.Grass },
	Rock = { Color = rgb(84, 92, 100), Material = M.Slate },
	RockDark = { Color = rgb(52, 58, 64), Material = M.Slate },
	Cliff = { Color = rgb(50, 55, 57), Material = M.Rock },
	Scorch = { Color = rgb(22, 18, 26), Material = M.Basalt },
	Residue = { Color = rgb(90, 255, 60), Material = M.Neon, Transparency = 0.45 },
	VoidResidue = { Color = rgb(70, 30, 120), Material = M.Neon, Transparency = 0.5 },
	Canvas = { Color = rgb(64, 66, 52), Material = M.Fabric },
	OldWood = { Color = rgb(72, 64, 56), Material = M.WoodPlanks },
	Corrugated = { Color = rgb(46, 66, 72), Material = M.Metal },
	RustDark = { Color = rgb(74, 54, 44), Material = M.Metal },
	BunkerSteel = { Color = rgb(78, 96, 108), Material = M.Metal },
	Grate = { Color = rgb(54, 58, 60), Material = M.DiamondPlate },
	SignYellow = { Color = rgb(206, 166, 40), Material = M.SmoothPlastic },
	SignWhite = { Color = rgb(196, 192, 180), Material = M.SmoothPlastic },

	-- The Hollow Mines (Phase 7B): brown rock, old timber, rusted steel.
	MineRock = { Color = rgb(62, 52, 46), Material = M.Rock },
	MineRockDark = { Color = rgb(42, 36, 32), Material = M.Slate },
	MineFloor = { Color = rgb(52, 44, 38), Material = M.Ground },
	Timber = { Color = rgb(86, 64, 44), Material = M.Wood },
	RailSteel = { Color = rgb(74, 70, 66), Material = M.Metal },
	DialGlow = { Color = rgb(255, 150, 60), Material = M.Neon },
	CrystalGlass = { Color = rgb(150, 70, 255), Material = M.Glass, Transparency = 0.25, Reflectance = 0.1 },
	CrystalCore = { Color = rgb(150, 70, 255), Material = M.Neon, Transparency = 0.1 },
}

local LightColors = {
	Warm = rgb(255, 222, 175),
	Cold = rgb(190, 220, 255),
	Emergency = rgb(255, 40, 28),
	Screen = rgb(60, 200, 180),
	Fluorescent = rgb(200, 235, 255),
	Beacon = rgb(255, 50, 36),
}

local Theme = {
	Styles = Styles,
	LightColors = LightColors,
	Fonts = {
		Sign = Enum.Font.RobotoMono,
	},
	SignText = rgb(225, 205, 140),
}

-- Returns a style by name and errors on an unknown name, so typos in layouts fail loudly.
function Theme.style(name: string): Style
	local style = Styles[name]
	if style == nil then
		error(`Unknown style "{name}" (see World/Theme)`, 2)
	end
	return style
end

return Theme
