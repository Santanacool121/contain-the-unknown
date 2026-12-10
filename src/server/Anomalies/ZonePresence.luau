--!strict
-- Who counts as an eligible explorer of a zone (Phase 7E). Pure, unit-tested.
--
-- Legendary and Mythic respawn cooldowns run only while eligible players are in the
-- zone, and faster with more of them (AnomalySpawner, ActiveCooldown). To stop that
-- being gamed, a player counts only when they
--   * have been inside the zone for at least MinDwell seconds (hopping in and out
--     restarts it), and
--   * have moved at least MinTravel studs within the last ActivityWindow seconds
--     (an idle or AFK player, or an extra account parked in the zone, counts for
--     nothing).
-- Zone access itself (rank, discoveries, upgrades) is checked at the zone's lift.

export type Config = {
	MinDwell: number, -- seconds inside the zone before a player counts
	ActivityWindow: number, -- seconds of movement history kept
	MinTravel: number, -- studs moved within the window to count as active
	SampleEvery: number, -- seconds between stored position samples
}

type Sample = { At: number, Position: Vector3 }

type Entry = {
	Zone: string?,
	EnteredAt: number,
	Samples: { Sample },
	Position: Vector3,
}

local ZonePresence = {}
ZonePresence.__index = ZonePresence

export type Presence = typeof(setmetatable(
	{} :: {
		Config: Config,
		_entries: { [any]: Entry },
	},
	ZonePresence
))

function ZonePresence.new(config: Config): Presence
	return setmetatable({ Config = config, _entries = {} }, ZonePresence)
end

-- Records where a player is now. `zone` is nil outside every exploration zone.
function ZonePresence.Update(self: Presence, key: any, zone: string?, position: Vector3, now: number)
	local entry = self._entries[key]
	if entry == nil or entry.Zone ~= zone then
		entry = { Zone = zone, EnteredAt = now, Samples = {}, Position = position }
		self._entries[key] = entry
	end
	entry.Position = position
	local samples = entry.Samples
	local last = samples[#samples]
	if last == nil or now - last.At >= self.Config.SampleEvery then
		table.insert(samples, { At = now, Position = position })
	end
	while #samples > 0 and now - samples[1].At > self.Config.ActivityWindow do
		table.remove(samples, 1)
	end
end

-- Players that are not in the game any more (or have no character) are dropped.
function ZonePresence.Sync(self: Presence, present: { { Key: any, Zone: string?, Position: Vector3 } }, now: number)
	local seen = {}
	for _, p in present do
		seen[p.Key] = true
		self:Update(p.Key, p.Zone, p.Position, now)
	end
	for key in self._entries do
		if not seen[key] then
			self._entries[key] = nil
		end
	end
end

function ZonePresence.Remove(self: Presence, key: any)
	self._entries[key] = nil
end

-- True when the player counts as an eligible explorer of `zone` right now.
function ZonePresence.IsEligible(self: Presence, key: any, zone: string, now: number): boolean
	local entry = self._entries[key]
	if entry == nil or entry.Zone ~= zone then
		return false
	end
	if now - entry.EnteredAt < self.Config.MinDwell then
		return false
	end
	local travelled = 0
	for _, sample in entry.Samples do
		travelled = math.max(travelled, (entry.Position - sample.Position).Magnitude)
	end
	return travelled >= self.Config.MinTravel
end

-- Eligible explorers in `zone`.
function ZonePresence.Count(self: Presence, zone: string, now: number): number
	local n = 0
	for key in self._entries do
		if self:IsEligible(key, zone, now) then
			n += 1
		end
	end
	return n
end

return ZonePresence
