--!strict
-- Per-player, per-key call limiter: allows at most `max` calls in any `window`
-- seconds (sliding window). Used by NetService to drop remote spam.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

type Fields = {
	_max: number,
	_window: number,
	-- _calls[player][key] = timestamps of recent calls, oldest first
	_calls: { [Player]: { [string]: { number } } },
}

export type RateLimiter = typeof(setmetatable({} :: Fields, RateLimiter))

function RateLimiter.new(max: number, window: number): RateLimiter
	assert(max >= 1 and window > 0, "RateLimiter needs max >= 1 and window > 0")
	return setmetatable({ _max = max, _window = window, _calls = {} } :: Fields, RateLimiter)
end

function RateLimiter.Allow(self: RateLimiter, player: Player, key: string): boolean
	local now = os.clock()
	local byKey = self._calls[player]
	if byKey == nil then
		byKey = {}
		self._calls[player] = byKey
	end
	local stamps = byKey[key]
	if stamps == nil then
		stamps = {}
		byKey[key] = stamps
	end

	-- Drop timestamps that have left the window.
	local cutoff = now - self._window
	while #stamps > 0 and stamps[1] <= cutoff do
		table.remove(stamps, 1)
	end

	if #stamps >= self._max then
		return false
	end
	table.insert(stamps, now)
	return true
end

function RateLimiter.Clear(self: RateLimiter, player: Player)
	self._calls[player] = nil
end

return RateLimiter
