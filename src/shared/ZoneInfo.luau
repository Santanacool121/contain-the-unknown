--!strict
-- Public facts about exploration zones that clients need for presentation
-- (entering/leaving messages, fog). Server-only layout details, such as the hidden
-- anomaly spawn points, stay in Server/World/ZoneLayout.

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

export type Zone = {
	Name: string,
	DisplayName: string,
	Bounds: Rect,
	SafeZone: Rect,
	Atmosphere: { [string]: any },
	ColorCorrection: { [string]: any },
	Lighting: { [string]: any },
	Rain: { Rate: number }?,
	-- Enclosed zones (no sky, sealed walls): clients switch the zone's lights off
	-- while they are elsewhere. ModelName is the zone's model in the workspace.
	Enclosed: boolean?,
	ModelName: string?,
}

local rgb = Color3.fromRGB

local ZoneInfo = {}

ZoneInfo.Zones = {
	Blackwood = {
		Name = "Blackwood",
		DisplayName = "BLACKWOOD EXCLUSION ZONE",
		Bounds = { MinX = -200, MaxX = 200, MinZ = -1040, MaxZ = -643 },
		SafeZone = { MinX = -40, MaxX = 40, MinZ = -702, MaxZ = -643 },
		-- Inside the zone: dense blue-teal fog that swallows the tree line, cold
		-- moonlit ambient light (so the forest reads as silhouettes, not black),
		-- muted colours and a light drizzle (client-only particles).
		-- Tuned by eye in Studio against the owner's reference images.
		Atmosphere = {
			Density = 0.42,
			Offset = 0.12,
			Color = rgb(122, 152, 164),
			Decay = rgb(66, 92, 106),
			Haze = 2.6,
			Glare = 0,
		},
		ColorCorrection = { Brightness = 0.05, Saturation = -0.22, Contrast = 0.1, TintColor = rgb(192, 220, 232) },
		Lighting = { Ambient = rgb(70, 88, 100), OutdoorAmbient = rgb(128, 152, 168), ExposureCompensation = 1.1 },
		Rain = { Rate = 220 },
	} :: Zone,
	-- Phase 7B: underground, east of the hub, reached only by the mine lift at the
	-- hub's north-east corner (server-checked access). Close brown haze, warm and very
	-- dark ambient light: the mine's own lamps and crystals do the lighting.
	HollowMines = {
		Name = "HollowMines",
		DisplayName = "THE HOLLOW MINES",
		Enclosed = true,
		ModelName = "HollowMinesZone",
		Bounds = { MinX = 260, MaxX = 612, MinZ = -600, MaxZ = -168 },
		SafeZone = { MinX = 276, MaxX = 356, MinZ = -584, MaxZ = -520 },
		Atmosphere = {
			Density = 0.5,
			Offset = 0,
			Color = rgb(70, 56, 48),
			Decay = rgb(34, 26, 22),
			Haze = 1.2,
			Glare = 0,
		},
		ColorCorrection = { Brightness = 0.02, Saturation = -0.12, Contrast = 0.16, TintColor = rgb(236, 214, 198) },
		Lighting = { Ambient = rgb(48, 40, 36), OutdoorAmbient = rgb(38, 32, 28), ExposureCompensation = 0.6 },
	} :: Zone,
	-- Phase 7C: the abandoned original facility, west of the hub (mirroring the
	-- mines), reached only by the service elevator in the hub's north-west corner.
	-- Cold grey-blue haze and almost no ambient light: the red emergency lamps, the
	-- surviving ceiling strips and the reactor do the lighting.
	SiteZero = {
		Name = "SiteZero",
		DisplayName = "SITE ZERO",
		Enclosed = true,
		ModelName = "SiteZeroZone",
		Bounds = { MinX = -612, MaxX = -260, MinZ = -600, MaxZ = -168 },
		SafeZone = { MinX = -356, MaxX = -276, MinZ = -584, MaxZ = -520 },
		Atmosphere = {
			Density = 0.46,
			Offset = 0,
			Color = rgb(58, 66, 78),
			Decay = rgb(26, 28, 36),
			Haze = 1.1,
			Glare = 0,
		},
		ColorCorrection = { Brightness = 0.02, Saturation = -0.3, Contrast = 0.18, TintColor = rgb(206, 216, 236) },
		Lighting = { Ambient = rgb(36, 40, 48), OutdoorAmbient = rgb(30, 32, 40), ExposureCompensation = 0.6 },
	} :: Zone,
}

function ZoneInfo.inRect(p: Vector3, r: Rect): boolean
	return p.X >= r.MinX and p.X <= r.MaxX and p.Z >= r.MinZ and p.Z <= r.MaxZ
end

-- The zone containing `p`, or nil in the hub.
function ZoneInfo.at(p: Vector3): Zone?
	for _, zone in ZoneInfo.Zones do
		if ZoneInfo.inRect(p, zone.Bounds) then
			return zone
		end
	end
	return nil
end

return ZoneInfo
