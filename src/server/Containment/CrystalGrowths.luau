--!strict
-- Crystal growths of a contained Shard (Phase 7A). Pure, unit-tested.
--
-- When a Shard chamber's maintenance need starts, ContainmentService asks for a
-- set of growth ids and builds one crystal per id. Each id can be removed exactly
-- once; when the last one is gone the need is met (one Maintain call, so one
-- maintenance event and one contract step, however many crystals there were).
-- Growths are never items: removing one gives nothing, and an id that was already
-- removed (double trigger, lag, a cheat replaying the prompt) does nothing.

local CrystalGrowths = {}
CrystalGrowths.__index = CrystalGrowths

export type Tracker = typeof(setmetatable(
	{} :: {
		_open: { [string]: { [string]: boolean } }, -- chamber key -> growth ids still there
		_next: number,
	},
	CrystalGrowths
))

function CrystalGrowths.new(): Tracker
	return setmetatable({ _open = {}, _next = 0 }, CrystalGrowths)
end

-- Starts a new set of `count` growths for a chamber (replacing any old set).
-- Returns the new ids. Count is clamped to 1-8.
function CrystalGrowths.Start(self: Tracker, chamberKey: string, count: number): { string }
	local n = math.clamp(math.floor(count), 1, 8)
	local set, ids = {}, {}
	for _ = 1, n do
		self._next += 1
		local id = `G{self._next}`
		set[id] = true
		table.insert(ids, id)
	end
	self._open[chamberKey] = set
	return ids
end

-- Removes one growth. Returns (removed, remaining). removed is false for an id
-- that is unknown or already gone.
function CrystalGrowths.Remove(self: Tracker, chamberKey: string, id: string): (boolean, number)
	local set = self._open[chamberKey]
	if set == nil or not set[id] then
		return false, self:Remaining(chamberKey)
	end
	set[id] = nil
	local remaining = self:Remaining(chamberKey)
	if remaining == 0 then
		self._open[chamberKey] = nil
	end
	return true, remaining
end

function CrystalGrowths.Remaining(self: Tracker, chamberKey: string): number
	local n = 0
	for _ in self._open[chamberKey] or {} do
		n += 1
	end
	return n
end

function CrystalGrowths.Clear(self: Tracker, chamberKey: string)
	self._open[chamberKey] = nil
end

return CrystalGrowths
