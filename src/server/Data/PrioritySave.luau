--!strict
-- Early saves for irreversible actions (Phase 7F). Pure, unit-tested.
--
-- A Transfer to the Archive cannot be undone, so it should not wait for the next
-- autosave (up to 2 min): a crash in between would bring the specimen back on rejoin.
-- DataService asks for an early save of that player's profile, and this scheduler
-- decides when, within the DataStore budget:
--   * Delay: a short wait, so several archives in a row share one write.
--   * MinInterval: at most one early save per player per MinInterval seconds; a
--     request inside the interval is served when it ends (never dropped).
--   * MinBudget: no early save while the server's UpdateAsync budget is below this.
--     The request stays pending, and the autosave still covers it.
--
-- Worst case: 8 players each archiving non-stop adds 8 x 60 / MinInterval writes a
-- minute (16 at 30 s), next to the autosave's 4 and a budget of 60 + 10 x players.

export type Config = {
	Delay: number,
	MinInterval: number,
	MinBudget: number,
}

type Entry = { DueAt: number?, Last: number? }

local PrioritySave = {}
PrioritySave.__index = PrioritySave

export type Scheduler = typeof(setmetatable(
	{} :: {
		Config: Config,
		_entries: { [any]: Entry },
	},
	PrioritySave
))

function PrioritySave.new(config: Config): Scheduler
	return setmetatable({ Config = config, _entries = {} }, PrioritySave)
end

-- Asks for an early save of `key`. Returns when it is due.
function PrioritySave.Request(self: Scheduler, key: any, now: number): number
	local entry = self._entries[key]
	if entry == nil then
		entry = {}
		self._entries[key] = entry
	end
	local due = now + self.Config.Delay
	if entry.Last then
		due = math.max(due, entry.Last + self.Config.MinInterval)
	end
	if entry.DueAt then
		due = math.min(entry.DueAt, due) -- an earlier pending request stands
	end
	entry.DueAt = due
	return due
end

-- Keys whose early save is due now (and the budget allows). Each returned key is
-- marked as saved at `now`; call Request again if that save fails or is skipped.
function PrioritySave.Due(self: Scheduler, now: number, budget: number): { any }
	local out = {}
	if budget < self.Config.MinBudget then
		return out
	end
	for key, entry in self._entries do
		if entry.DueAt and now >= entry.DueAt then
			entry.DueAt = nil
			entry.Last = now
			table.insert(out, key)
		end
	end
	return out
end

-- A regular save (autosave) also covers a pending request.
function PrioritySave.Saved(self: Scheduler, key: any)
	local entry = self._entries[key]
	if entry then
		entry.DueAt = nil
	end
end

function PrioritySave.IsPending(self: Scheduler, key: any): boolean
	local entry = self._entries[key]
	return entry ~= nil and entry.DueAt ~= nil
end

function PrioritySave.Forget(self: Scheduler, key: any)
	self._entries[key] = nil
end

return PrioritySave
