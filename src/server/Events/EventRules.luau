--!strict
-- Phase 7D: the world-event decisions that depend on the world, as pure functions
-- (no engine calls) so they are unit-tested. EventService gathers the facts.

local EventDefinitions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Events.EventDefinitions)
local Rng = require(script.Parent.Parent.Util.Rng)

local EventRules = {}

-- What the server knows when it is time for an event.
export type Facts = {
	Players: number, -- players in the server with loaded data
	Veterans: number, -- of those, players who are not beginners
	VeteranChambers: number, -- contained chambers with maintenance in veterans' facilities
	Enterable: { [string]: number }, -- zone -> players who may enter it
}

-- A beginner is below Protection.MinRank or still in the tutorial.
function EventRules.isBeginner(rank: number, tutorialActive: boolean, minRank: number?): boolean
	return tutorialActive or rank < (minRank or EventDefinitions.Protection.MinRank)
end

-- Zones the surge may pick: in Tuning.Zones and enterable by at least one player.
local function surgeZones(facts: Facts): { [string]: number }
	local def = EventDefinitions.get("AnomalousSurge")
	local out: { [string]: number } = {}
	if def == nil then
		return out
	end
	for zone, weight in def.Tuning.Zones do
		if (facts.Enterable[zone] or 0) > 0 and weight > 0 then
			out[zone] = weight
		end
	end
	return out
end

-- Which events could run now. Every event needs MinPlayers; then:
--   PowerFailure       at least one veteran (someone whose facility it pressures)
--   ContainmentCrisis  at least one contained chamber in a veteran's facility
--   AnomalousSurge     at least one zone someone may enter
--   RealityCollapse    someone who may enter Site Zero
function EventRules.eligible(facts: Facts): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, def in EventDefinitions.List do
		local ok = facts.Players >= def.MinPlayers
		if ok then
			if def.Id == "PowerFailure" then
				ok = facts.Veterans > 0
			elseif def.Id == "ContainmentCrisis" then
				ok = facts.VeteranChambers > 0
			elseif def.Id == "AnomalousSurge" then
				ok = next(surgeZones(facts)) ~= nil
			elseif def.Id == "RealityCollapse" then
				ok = (facts.Enterable.SiteZero or 0) > 0
			end
		end
		out[def.Id] = ok
	end
	return out
end

-- The surge zone, by weight among zones someone may enter (nil if none).
function EventRules.pickSurgeZone(facts: Facts, rng: Rng.Rng): string?
	return rng:weighted(surgeZones(facts))
end

-- Crisis target: the scaled target, but never more than the chambers that will need
-- maintenance (so one player with one chamber can still finish it).
function EventRules.crisisTarget(players: number, chambers: number): number
	local def = EventDefinitions.get("ContainmentCrisis") :: EventDefinitions.Definition
	return math.max(1, math.min(EventDefinitions.scaled(def.Tuning.Target, players), chambers))
end

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

-- Collapse strike targets: up to `max` of the given positions, skipping anyone in
-- the safe entry (it is a rest area), in a random order.
function EventRules.strikeTargets(positions: { Vector3 }, max: number, safe: Rect, rng: Rng.Rng): { Vector3 }
	local pool = {}
	for _, p in positions do
		if not (p.X >= safe.MinX and p.X <= safe.MaxX and p.Z >= safe.MinZ and p.Z <= safe.MaxZ) then
			table.insert(pool, p)
		end
	end
	local out = {}
	while #pool > 0 and #out < max do
		table.insert(out, table.remove(pool, rng:int(1, #pool)) :: Vector3)
	end
	return out
end

-- Who a landed strike hits: players within `radius` studs of `center` on the ground plane.
function EventRules.inStrike(center: Vector3, radius: number, position: Vector3): boolean
	local dx, dz = position.X - center.X, position.Z - center.Z
	return dx * dx + dz * dz <= radius * radius
end

return EventRules
