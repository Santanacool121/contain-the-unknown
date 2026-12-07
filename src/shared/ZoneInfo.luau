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
}

local rgb = Color3.fromRGB

local ZoneInfo = {}

ZoneInfo.Zones = {
	Blackwood = {
		Name = "Blackwood",
		DisplayName = "BLACKWOOD EXCLUSION ZONE",
		Bounds = { MinX = -200, MaxX = 200, MinZ = -1040, MaxZ = -643 },
		SafeZone = { MinX = -40, MaxX = 40, MinZ = -702, MaxZ = -643 },
		-- Inside the zone the fog closes in and colours go cold and green.
		Atmosphere = { Density = 0.5, Offset = 0.05, Color = rgb(70, 82, 74), Decay = rgb(30, 38, 34), Haze = 2.4 },
		ColorCorrection = { Saturation = -0.35, Contrast = 0.16, TintColor = rgb(205, 228, 215) },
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
