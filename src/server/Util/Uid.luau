--!strict
-- Anomaly instance ids that stay unique across servers, so a saved anomaly can be
-- restored into any server without colliding with one spawned there.
-- Format: <prefix><server tag>-<counter>, e.g. "A7KQ2ZM-12" (at most 32 characters,
-- the limit the remotes accept). The tag is random per server.

local ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

local Uid = {}

local function makeTag(rng: Random, length: number): string
	local chars = table.create(length)
	for i = 1, length do
		local n = rng:NextInteger(1, #ALPHABET)
		chars[i] = string.sub(ALPHABET, n, n)
	end
	return table.concat(chars)
end

export type Generator = { Tag: string, Next: (self: any, prefix: string) -> string, _count: number }

-- A generator with its own random tag (pass a seed in tests for repeatable ids).
function Uid.generator(seed: number?): Generator
	local rng = if seed then Random.new(seed) else Random.new()
	local gen = { Tag = makeTag(rng, 6), _count = 0 } :: any
	function gen.Next(self: any, prefix: string): string
		self._count += 1
		return `{prefix}{self.Tag}-{self._count}`
	end
	return gen
end

local shared: Generator? = nil

-- Next id from this server's shared generator.
function Uid.new(prefix: string): string
	if shared == nil then
		shared = Uid.generator()
	end
	return (shared :: Generator):Next(prefix)
end

return Uid
