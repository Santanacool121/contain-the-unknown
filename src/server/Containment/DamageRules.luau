--!strict
-- When an escaped anomaly may hurt a player. Pure, unit-tested.
--
--   * per-anomaly-per-player cooldown and a per-player cooldown (no burst damage)
--   * spawn protection for a few seconds after every (re)spawn
--   * no damage inside safe areas (exploration checkpoint, HQ, facility spawn points)
--   * the amount comes from config per anomaly type; 0 means it never attacks

local ContainmentConfig = require(script.Parent.ContainmentConfig)

type DamageConfig = typeof(ContainmentConfig.Damage)

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
export type Circle = { Center: Vector3, Radius: number }
export type SafeArea = { Rect: Rect?, Circle: Circle? }

local DamageRules = {}
DamageRules.__index = DamageRules

export type Rules = typeof(setmetatable(
	{} :: {
		Config: DamageConfig,
		_lastByAttacker: { [any]: { [string]: number } },
		_lastAny: { [any]: number },
		_spawnedAt: { [any]: number },
	},
	DamageRules
))

function DamageRules.new(config: DamageConfig?): Rules
	return setmetatable({
		Config = config or ContainmentConfig.Damage,
		_lastByAttacker = {},
		_lastAny = {},
		_spawnedAt = {},
	}, DamageRules)
end

function DamageRules.inSafeArea(position: Vector3, areas: { SafeArea }): boolean
	for _, area in areas do
		local r = area.Rect
		if r and position.X >= r.MinX and position.X <= r.MaxX and position.Z >= r.MinZ and position.Z <= r.MaxZ then
			return true
		end
		local c = area.Circle
		if c then
			local d = Vector3.new(position.X - c.Center.X, 0, position.Z - c.Center.Z)
			if d.Magnitude <= c.Radius then
				return true
			end
		end
	end
	return false
end

function DamageRules.MarkSpawned(self: Rules, key: any, now: number)
	self._spawnedAt[key] = now
end

function DamageRules.RemovePlayer(self: Rules, key: any)
	self._lastByAttacker[key] = nil
	self._lastAny[key] = nil
	self._spawnedAt[key] = nil
end

-- How much damage `anomalyKey` (definition Key) attacking `key` would do now, or
-- 0 and a reason: NoDamage, SpawnProtected, SafeArea, Cooldown.
function DamageRules.Check(
	self: Rules,
	key: any,
	attackerUid: string,
	anomalyKey: string,
	now: number,
	position: Vector3,
	safeAreas: { SafeArea }
): (number, string?)
	local c = self.Config
	local amount = c.Amount[anomalyKey] or 0
	if amount <= 0 then
		return 0, "NoDamage"
	end
	local spawned = self._spawnedAt[key]
	if spawned and now - spawned < c.SpawnProtection then
		return 0, "SpawnProtected"
	end
	if DamageRules.inSafeArea(position, safeAreas) then
		return 0, "SafeArea"
	end
	local lastAny = self._lastAny[key]
	if lastAny and now - lastAny < c.PerPlayerCooldown then
		return 0, "Cooldown"
	end
	local byAttacker = self._lastByAttacker[key]
	local last = byAttacker and byAttacker[attackerUid]
	if last and now - last < c.PerAttackerCooldown then
		return 0, "Cooldown"
	end
	return amount
end

-- Checks and, if allowed, records the hit. Returns the damage to apply (0 = none) and a reason.
function DamageRules.TryHit(
	self: Rules,
	key: any,
	attackerUid: string,
	anomalyKey: string,
	now: number,
	position: Vector3,
	safeAreas: { SafeArea }
): (number, string?)
	local amount, reason = self:Check(key, attackerUid, anomalyKey, now, position, safeAreas)
	if amount > 0 then
		self._lastAny[key] = now
		local byAttacker = self._lastByAttacker[key]
		if byAttacker == nil then
			byAttacker = {}
			self._lastByAttacker[key] = byAttacker
		end
		byAttacker[attackerUid] = now
	end
	return amount, reason
end

return DamageRules
