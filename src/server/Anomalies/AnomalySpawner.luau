--!strict
-- Decides which anomaly spawns where. Pure (no engine calls) so it is unit-tested;
-- AnomalyService creates the models.
--
-- Rules, all enforced in Validate (and so in Choose):
--   * total alive in the zone < Config.MaxActive
--   * alive of that type < its Spawn.MaxActive
--   * the type's respawn cooldown has passed (set when one is removed or captured)
--   * the spawn point is in the type's zone, shares a tag with it, is not occupied,
--     its own cooldown has passed, and no player is within the type's MinPlayerDistance
--   * the point meets the type's Spawn.Conditions (light level, depth into the zone)
-- Choose picks a rarity tier by weight among tiers with an eligible type, then a type
-- of that tier (evenly), then a random valid point. Sharing a tier's weight between
-- its types keeps Commons as common when more Uncommon or Rare species are added.

local AnomalyDefinitions =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Anomalies.AnomalyDefinitions)
local Rng = require(script.Parent.Parent.Util.Rng)

type Definition = AnomalyDefinitions.Definition

export type SpawnPoint = {
	Id: string,
	Zone: string,
	Position: Vector3,
	Tags: { string },
	Light: number?, -- 0 (dark) to 1 (lit), measured from the zone's lamps
	Depth: number?, -- studs from the zone entrance
}

export type Config = {
	Zone: string,
	MaxActive: number,
	RarityWeights: { [string]: number },
	PointCooldown: number, -- seconds a point stays unused after a spawn there
}

-- What is alive right now, supplied by the caller each time.
export type WorldState = {
	ActiveByDef: { [string]: number },
	ActiveTotal: number,
	OccupiedPoints: { [string]: boolean },
	PlayerPositions: { Vector3 },
	ZonePlayers: number?, -- Phase 7C: players inside this zone right now (MinZonePlayers)
}

local AnomalySpawner = {}
AnomalySpawner.__index = AnomalySpawner

export type Spawner = typeof(setmetatable(
	{} :: {
		Config: Config,
		_defs: { Definition },
		_points: { SpawnPoint },
		_pointById: { [string]: SpawnPoint },
		_pointReadyAt: { [string]: number },
		_defReadyAt: { [string]: number },
		_rng: Rng.Rng,
		_weightMultipliers: { [string]: number }?,
	},
	AnomalySpawner
))

function AnomalySpawner.new(config: Config, defs: { Definition }, points: { SpawnPoint }, rng: Rng.Rng): Spawner
	assert(config.MaxActive >= 0, "MaxActive must be >= 0")
	local byId = {}
	for _, point in points do
		assert(byId[point.Id] == nil, `duplicate spawn point {point.Id}`)
		byId[point.Id] = point
	end
	return setmetatable({
		Config = config,
		_defs = defs,
		_points = points,
		_pointById = byId,
		_pointReadyAt = {},
		_defReadyAt = {},
		_rng = rng,
		_weightMultipliers = nil,
	}, AnomalySpawner)
end

local function hasAny(list: { string }, wanted: { string }): boolean
	for _, a in list do
		for _, b in wanted do
			if a == b then
				return true
			end
		end
	end
	return false
end

local function findDef(self: Spawner, defId: string): Definition?
	for _, def in self._defs do
		if def.Id == defId then
			return def
		end
	end
	return nil
end

-- Checks every rule for spawning `defId` at `pointId`. Returns ok, or false and a reason.
function AnomalySpawner.Validate(
	self: Spawner,
	defId: string,
	pointId: string,
	now: number,
	state: WorldState
): (boolean, string?)
	local def = findDef(self, defId)
	if def == nil then
		return false, "unknown anomaly"
	end
	local point = self._pointById[pointId]
	if point == nil then
		return false, "unknown spawn point"
	end
	if state.ActiveTotal >= self.Config.MaxActive then
		return false, "zone limit reached"
	end
	if (state.ActiveByDef[defId] or 0) >= def.Spawn.MaxActive then
		return false, "type limit reached"
	end
	if now < (self._defReadyAt[defId] or -math.huge) then
		return false, "type on cooldown"
	end
	if point.Zone ~= self.Config.Zone or not table.find(def.Spawn.Zones, point.Zone) then
		return false, "wrong zone"
	end
	if not hasAny(point.Tags, def.Spawn.SpawnTags) then
		return false, "spawn point tags do not match"
	end
	if state.OccupiedPoints[pointId] then
		return false, "spawn point occupied"
	end
	if now < (self._pointReadyAt[pointId] or -math.huge) then
		return false, "spawn point on cooldown"
	end
	local rules = def.Spawn.Conditions
	if rules then
		if rules.MaxLight and (point.Light == nil or point.Light > rules.MaxLight) then
			return false, "too bright"
		end
		if rules.MinLight and (point.Light == nil or point.Light < rules.MinLight) then
			return false, "too dark"
		end
		if rules.MinDepth and (point.Depth == nil or point.Depth < rules.MinDepth) then
			return false, "not deep enough"
		end
		if rules.MinZonePlayers and (state.ZonePlayers or 0) < rules.MinZonePlayers then
			return false, "not enough players in the zone"
		end
	end
	for _, position in state.PlayerPositions do
		if (position - point.Position).Magnitude < def.Spawn.MinPlayerDistance then
			return false, "player too close"
		end
	end
	return true
end

-- Picks a type and a point, or nil if nothing may spawn now.
function AnomalySpawner.Choose(self: Spawner, now: number, state: WorldState): (Definition?, SpawnPoint?)
	local validPoints: { [string]: { SpawnPoint } } = {}
	local byTier: { [string]: { string } } = {}
	for _, def in self._defs do
		-- Phase 7C: a species with Conditions.Chance is only considered on that share of
		-- checks (rolled here, once per check, not in Validate, which runs twice).
		local chance = def.Spawn.Conditions and def.Spawn.Conditions.Chance
		if chance and self._rng:next() >= chance then
			continue
		end
		local points = {}
		for _, point in self._points do
			if self:Validate(def.Id, point.Id, now, state) then
				table.insert(points, point)
			end
		end
		if #points > 0 and (self.Config.RarityWeights[def.Rarity] or 0) > 0 then
			validPoints[def.Id] = points
			byTier[def.Rarity] = byTier[def.Rarity] or {}
			table.insert(byTier[def.Rarity], def.Id)
		end
	end
	local tierWeights: { [string]: number } = {}
	local multipliers = self._weightMultipliers
	for tier in byTier do
		tierWeights[tier] = self.Config.RarityWeights[tier] * (if multipliers then multipliers[tier] or 1 else 1)
	end
	local tier = self._rng:weighted(tierWeights)
	if tier == nil then
		return nil, nil
	end
	local defId = self._rng:pick(byTier[tier])
	return findDef(self, defId), self._rng:pick(validPoints[defId])
end

-- Phase 7D (Anomalous Surge): multiplies rarity tier weights while set (nil clears).
-- Only the weights change: zones, tags, conditions, cooldowns, MaxActive and the
-- scanner a capture needs are untouched, so a surge never breaks a spawn rule.
function AnomalySpawner.SetWeightMultipliers(self: Spawner, multipliers: { [string]: number }?)
	if multipliers then
		for tier, m in multipliers do
			assert(typeof(m) == "number" and m > 0 and m <= 10, `bad multiplier for {tier}`)
		end
	end
	self._weightMultipliers = multipliers
end

function AnomalySpawner.GetWeightMultipliers(self: Spawner): { [string]: number }?
	return self._weightMultipliers
end

-- Record a spawn so the point rests for PointCooldown.
function AnomalySpawner.MarkSpawned(self: Spawner, pointId: string, now: number)
	self._pointReadyAt[pointId] = now + self.Config.PointCooldown
end

-- Record that an anomaly of this type left the world (captured or cleaned up).
function AnomalySpawner.MarkRemoved(self: Spawner, defId: string, now: number)
	local def = findDef(self, defId)
	if def then
		self._defReadyAt[defId] = now + def.Spawn.RespawnCooldown
	end
end

function AnomalySpawner.GetPoint(self: Spawner, pointId: string): SpawnPoint?
	return self._pointById[pointId]
end

return AnomalySpawner
