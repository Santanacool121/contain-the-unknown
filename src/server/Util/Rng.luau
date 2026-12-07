--!strict
-- Small seeded random number generator (Park-Miller). Used instead of Roblox's
-- Random so world layout and AI decisions are reproducible in tests.

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { _state: number }, Rng))

local MOD = 2147483647
local MUL = 48271

function Rng.new(seed: number?): Rng
	local s = math.floor(math.abs(seed or os.clock() * 1e6)) % MOD
	if s == 0 then
		s = 1
	end
	return setmetatable({ _state = s }, Rng)
end

-- Number in [0, 1).
function Rng.next(self: Rng): number
	self._state = (self._state * MUL) % MOD
	return (self._state - 1) / (MOD - 1)
end

-- Number in [min, max).
function Rng.range(self: Rng, min: number, max: number): number
	return min + (max - min) * self:next()
end

-- Integer in [min, max].
function Rng.int(self: Rng, min: number, max: number): number
	return math.min(max, min + math.floor(self:next() * (max - min + 1)))
end

function Rng.chance(self: Rng, p: number): boolean
	return self:next() < p
end

function Rng.pick<T>(self: Rng, list: { T }): T?
	if #list == 0 then
		return nil
	end
	return list[self:int(1, #list)]
end

-- Picks a key from { [key] = weight }; weights <= 0 are skipped. Keys are sorted
-- first so the result does not depend on table iteration order.
function Rng.weighted(self: Rng, weights: { [string]: number }): string?
	local keys = {}
	local total = 0
	for key, weight in weights do
		if weight > 0 then
			table.insert(keys, key)
			total += weight
		end
	end
	if total <= 0 then
		return nil
	end
	table.sort(keys)
	local roll = self:next() * total
	for _, key in keys do
		roll -= weights[key]
		if roll < 0 then
			return key
		end
	end
	return keys[#keys]
end

-- Random point in a horizontal disc around `center` (keeps center.Y).
function Rng.inDisc(self: Rng, center: Vector3, radius: number): Vector3
	local angle = self:next() * math.pi * 2
	local r = radius * math.sqrt(self:next())
	return center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end

return Rng
