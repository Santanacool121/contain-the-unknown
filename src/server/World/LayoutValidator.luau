--!strict
-- Checks the world and facility layout tables for mistakes before anything is
-- built. Pure function: returns a list of problems (empty = valid), so it can be
-- unit-tested and reused by WorldService.

local LayoutValidator = {}

function LayoutValidator.check(world: any, facility: any, expectedPlots: number?): { string }
	local problems: { string } = {}
	local function problem(message: string)
		table.insert(problems, message)
	end

	local plotW, plotD = facility.PlotSize.X, facility.PlotSize.Y
	local avenueEdge = world.Avenue.Width / 2 + world.Avenue.SidewalkWidth
	local per = world.Perimeter
	local ids: { [number]: boolean } = {}

	if expectedPlots and #world.Plots ~= expectedPlots then
		problem(`{#world.Plots} plots, expected {expectedPlots}`)
	end

	for i, a in world.Plots do
		if ids[a.Id] then
			problem(`duplicate plot id {a.Id}`)
		end
		ids[a.Id] = true
		local x, z = a.Position.X, a.Position.Z
		if math.abs(x) - plotW / 2 < avenueEdge then
			problem(`plot {a.Id} overlaps the avenue`)
		end
		if x - plotW / 2 < per.MinX + per.Thickness / 2 or x + plotW / 2 > per.MaxX - per.Thickness / 2 then
			problem(`plot {a.Id} crosses the perimeter wall`)
		end
		if z - plotD / 2 < per.MinZ + per.Thickness / 2 or z + plotD / 2 > per.MaxZ - per.Thickness / 2 then
			problem(`plot {a.Id} crosses the perimeter wall`)
		end
		for j = i + 1, #world.Plots do
			local b = world.Plots[j]
			if math.abs(x - b.Position.X) < plotW and math.abs(z - b.Position.Z) < plotD then
				problem(`plots {a.Id} and {b.Id} overlap`)
			end
		end
	end

	-- Rooms must stay inside the plot and must not overlap each other.
	local names: { [string]: boolean } = {}
	for i, room in facility.Rooms do
		if names[room.Name] then
			problem(`duplicate room name {room.Name}`)
		end
		names[room.Name] = true
		local hx, hz = room.Size.X / 2, room.Size.Y / 2
		if math.abs(room.Center.X) + hx > plotW / 2 or math.abs(room.Center.Y) + hz > plotD / 2 then
			problem(`room {room.Name} extends outside the plot`)
		end
		for j = i + 1, #facility.Rooms do
			local other = facility.Rooms[j]
			local overlapX = math.abs(room.Center.X - other.Center.X) < (room.Size.X + other.Size.X) / 2 - 1e-3
			local overlapZ = math.abs(room.Center.Y - other.Center.Y) < (room.Size.Y + other.Size.Y) / 2 - 1e-3
			if overlapX and overlapZ then
				problem(`rooms {room.Name} and {other.Name} overlap`)
			end
		end
	end

	for _, conn in facility.Connections do
		if not names[conn.A] or not names[conn.B] then
			problem(`connection {conn.A} -> {conn.B} refers to an unknown room`)
		end
	end

	for _, slot in facility.ExpansionSlots do
		local hx, hz = slot.Size.X / 2, slot.Size.Y / 2
		if math.abs(slot.Center.X) + hx > plotW / 2 or math.abs(slot.Center.Y) + hz > plotD / 2 then
			problem(`expansion slot {slot.Name} extends outside the plot`)
		end
	end

	-- Expansion chambers must sit inside their bay and not overlap each other.
	local bays = {}
	for _, slot in facility.ExpansionSlots do
		bays[slot.Name] = slot
	end
	local built = {}
	for slotId, room in facility.ExpansionChambers or {} do
		local bay = bays[room.Bay]
		if bay == nil then
			problem(`expansion chamber {slotId} uses unknown bay {tostring(room.Bay)}`)
			continue
		end
		if
			math.abs(room.Center.X - bay.Center.X) + room.Size.X / 2 > bay.Size.X / 2 + 1e-3
			or math.abs(room.Center.Y - bay.Center.Y) + room.Size.Y / 2 > bay.Size.Y / 2 + 1e-3
		then
			problem(`expansion chamber {slotId} extends outside bay {room.Bay}`)
		end
		for _, other in built do
			local overlapX = math.abs(room.Center.X - other.Center.X) < (room.Size.X + other.Size.X) / 2 - 1e-3
			local overlapZ = math.abs(room.Center.Y - other.Center.Y) < (room.Size.Y + other.Size.Y) / 2 - 1e-3
			if overlapX and overlapZ then
				problem(`expansion chambers {room.Name} and {other.Name} overlap`)
			end
		end
		table.insert(built, room)
	end

	return problems
end

local function inRect(p: Vector3, r: any): boolean
	return p.X >= r.MinX and p.X <= r.MaxX and p.Z >= r.MinZ and p.Z <= r.MaxZ
end

-- Checks an exploration zone layout (World/ZoneLayout). Returns a list of problems.
function LayoutValidator.checkZone(zone: any): { string }
	local problems: { string } = {}
	local function problem(message: string)
		table.insert(problems, message)
	end

	local b, safe, roam = zone.Bounds, zone.SafeZone, zone.AnomalyBounds
	if roam.MinX < b.MinX or roam.MaxX > b.MaxX or roam.MinZ < b.MinZ or roam.MaxZ > b.MaxZ then
		problem("anomaly bounds reach outside the zone")
	end
	if not (roam.MaxZ < safe.MinZ or roam.MinZ > safe.MaxZ or roam.MaxX < safe.MinX or roam.MinX > safe.MaxX) then
		problem("anomaly bounds overlap the safe zone")
	end

	local ids: { [string]: boolean } = {}
	for _, point in zone.SpawnPoints do
		if ids[point.Id] then
			problem(`duplicate spawn point {point.Id}`)
		end
		ids[point.Id] = true
		if not inRect(point.Position, roam) then
			problem(`spawn point {point.Id} outside the anomaly bounds`)
		end
		if inRect(point.Position, safe) then
			problem(`spawn point {point.Id} inside the safe zone`)
		end
		if #point.Tags == 0 then
			problem(`spawn point {point.Id} has no tags`)
		end
	end

	for i, trail in zone.Trails do
		if #trail < 2 then
			problem(`trail {i} needs at least two points`)
		end
		for _, p in trail do
			if not inRect(p, b) then
				problem(`trail {i} leaves the zone`)
				break
			end
		end
	end

	local names: { [string]: boolean } = {}
	for _, site in zone.Sites do
		if names[site.Name] then
			problem(`duplicate site {site.Name}`)
		end
		names[site.Name] = true
		if not inRect(site.Position, b) then
			problem(`site {site.Name} outside the zone`)
		end
		if inRect(site.Position, safe) then
			problem(`site {site.Name} inside the safe zone`)
		end
	end

	for i, pole in zone.PowerLine or {} do
		if not inRect(pole, b) or inRect(pole, safe) then
			problem(`power pole {i} must be inside the zone and outside the safe zone`)
		end
	end
	for i, fence in zone.Fences or {} do
		for _, p in fence do
			if not inRect(p, b) then
				problem(`fence {i} leaves the zone`)
				break
			end
		end
	end
	return problems
end

return LayoutValidator
