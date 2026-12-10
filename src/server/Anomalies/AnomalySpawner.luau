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
-- Choose picks a rarity tier by weight among the tiers the zone has species of, then
-- a type of that tier (evenly), then a random valid point. Sharing a tier's weight
-- between its types keeps Commons as common when more Uncommon or Rare species are
-- added.
--
-- Phase 7E (approved balance pass, docs/BALANCE_REPORT.md):
--   * Tier weights are fixed per zone. A tier whose species are all capped or on
--     cooldown keeps its share: that check spawns nothing, instead of handing the
--     roll to the rarer tiers (which made Blackwood 35 % Rare against an 8 % weight).
--   * Active cooldowns (Config.ActiveCooldown, Legendary and Mythic): the respawn
--     cooldown runs only while eligible players are in the zone (state.EligiblePlayers,
--     see ZonePresence), faster with more of them (x min(MaxScale, 1 + PerExtraPlayer
--     x (players - 1))), with a random upward Jitter, and a fresh server starts it
--     part-way (InitialMin..InitialMax), so hopping servers or waiting outside the
--     zone never makes these species come sooner.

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

export type ActiveCooldownConfig = {
	Tiers: { [string]: boolean }, -- rarities whose cooldown is an active cooldown
	PerExtraPlayer: number, -- speed-up per eligible player beyond the first
	MaxScale: number, -- never faster than this
	Jitter: number, -- a cooldown is RespawnCooldown x (1 + random 0..Jitter)
	InitialMin: number, -- a new server starts with RespawnCooldown x random(InitialMin, InitialMax) left
	InitialMax: number,
	MaxStep: number, -- seconds counted at most between two checks (gaps are not eligible time)
}

export type Config = {
	Zone: string,
	MaxActive: number,
	RarityWeights: { [string]: number },
	PointCooldown: number, -- seconds a point stays unused after a spawn there
	ActiveCooldown: ActiveCooldownConfig?, -- Phase 7E (nil: plain wall-clock cooldowns)
}

-- What is alive right now, supplied by the caller each time.
export type WorldState = {
	ActiveByDef: { [string]: number },
	ActiveTotal: number,
	OccupiedPoints: { [string]: boolean },
	PlayerPositions: { Vector3 },
	ZonePlayers: number?, -- Phase 7C: players inside this zone right now (MinZonePlayers)
	EligiblePlayers: number?, -- Phase 7E: active players in the zone (ZonePresence); default ZonePlayers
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
		_zoneTiers: { [string]: boolean },
		_activeLeft: { [string]: number },
		_lastAdvance: number?,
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
	-- Tiers the zone has species of (their weight is always in the roll).
	local zoneTiers = {}
	local activeLeft = {}
	local active = config.ActiveCooldown
	for _, def in defs do
		if table.find(def.Spawn.Zones, config.Zone) then
			zoneTiers[def.Rarity] = true
			if active and active.Tiers[def.Rarity] then
				activeLeft[def.Id] = def.Spawn.RespawnCooldown * rng:range(active.InitialMin, active.InitialMax)
			end
		end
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
		_zoneTiers = zoneTiers,
		_activeLeft = activeLeft,
		_lastAdvance = nil,
	}, AnomalySpawner)
end

-- Phase 7E: how much faster active cooldowns run with `players` eligible players.
function AnomalySpawner.scaleFor(active: ActiveCooldownConfig, players: number): number
	if players <= 0 then
		return 0
	end
	return math.min(active.MaxScale, 1 + active.PerExtraPlayer * (players - 1))
end

local function isActive(self: Spawner, def: Definition): boolean
	local active = self.Config.ActiveCooldown
	return active ~= nil and active.Tiers[def.Rarity] == true
end

-- Runs active cooldowns forward to `now` (called once per spawn check, from Choose).
function AnomalySpawner.Advance(self: Spawner, now: number, state: WorldState)
	local active = self.Config.ActiveCooldown
	local last = self._lastAdvance
	self._lastAdvance = now
	if active == nil or last == nil then
		return
	end
	local dt = math.clamp(now - last, 0, active.MaxStep)
	local players = state.EligiblePlayers or state.ZonePlayers or 0
	local step = dt * AnomalySpawner.scaleFor(active, players)
	if step <= 0 then
		return
	end
	for id, left in self._activeLeft do
		self._activeLeft[id] = math.max(0, left - step)
	end
end

-- Seconds of eligible single-player time left on an active cooldown (0 = ready).
function AnomalySpawner.ActiveCooldownLeft(self: Spawner, defId: string): number
	return self._activeLeft[defId] or 0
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
	if (self._activeLeft[defId] or 0) > 0 then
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
	self:Advance(now, state)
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
	-- Phase 7E: every tier the zone has keeps its weight; a roll that lands on a tier
	-- with nothing eligible right now spawns nothing this check.
	local tierWeights: { [string]: number } = {}
	local multipliers = self._weightMultipliers
	for tier in self._zoneTiers do
		local weight = (self.Config.RarityWeights[tier] or 0) * (if multipliers then multipliers[tier] or 1 else 1)
		if weight > 0 then
			tierWeights[tier] = weight
		end
	end
	local tier = self._rng:weighted(tierWeights)
	if tier == nil or byTier[tier] == nil then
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
	if def == nil then
		return
	end
	local active = self.Config.ActiveCooldown
	if active and isActive(self, def) then
		-- Eligible time, never shorter than RespawnCooldown for one player.
		self._activeLeft[defId] = def.Spawn.RespawnCooldown * (1 + self._rng:next() * active.Jitter)
	else
		self._defReadyAt[defId] = now + def.Spawn.RespawnCooldown
	end
end

function AnomalySpawner.GetPoint(self: Spawner, pointId: string): SpawnPoint?
	return self._pointById[pointId]
end

return AnomalySpawner
