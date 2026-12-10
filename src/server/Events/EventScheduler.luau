--!strict
-- Phase 7D: when world events happen. Pure (no engine calls), unit-tested.
--
-- One major event at a time. The scheduler moves through:
--   Idle    -> waiting for NextAt
--   Warning -> announced, starts at StartAt (Schedule.WarningTime later)
--   Active  -> running until EndAt (EventService may finish it early)
-- and back to Idle when EventService calls Finish, which sets the next gap
-- (IntervalMin-IntervalMax) and that event's own Cooldown.
--
-- Begin refuses while another event is current, so events can never stack, and
-- Pick only offers events whose cooldown has passed and that the world says are
-- eligible right now (enough players, a zone someone may enter, ...).

local EventDefinitions = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Events.EventDefinitions)
local Rng = require(script.Parent.Parent.Util.Rng)

type Definition = EventDefinitions.Definition
type Schedule = typeof(EventDefinitions.Schedule)

export type Phase = "Idle" | "Warning" | "Active"

export type Current = {
	Def: Definition,
	RunId: string,
	Phase: Phase,
	WarnedAt: number,
	StartAt: number,
	EndAt: number,
}

local EventScheduler = {}
EventScheduler.__index = EventScheduler

export type Scheduler = typeof(setmetatable(
	{} :: {
		Schedule: Schedule,
		NextAt: number,
		Current: Current?,
		_defs: { Definition },
		_readyAt: { [string]: number },
		_rng: Rng.Rng,
		_count: number,
	},
	EventScheduler
))

function EventScheduler.new(schedule: Schedule, defs: { Definition }, rng: Rng.Rng, now: number): Scheduler
	assert(schedule.IntervalMin > 0 and schedule.IntervalMax >= schedule.IntervalMin, "bad interval")
	return setmetatable({
		Schedule = schedule,
		NextAt = now + rng:range(schedule.FirstMin, schedule.FirstMax),
		Current = nil,
		_defs = defs,
		_readyAt = {},
		_rng = rng,
		_count = 0,
	}, EventScheduler)
end

function EventScheduler.Phase(self: Scheduler): Phase
	return if self.Current then self.Current.Phase else "Idle"
end

-- True when it is time to pick the next event (and none is running).
function EventScheduler.Due(self: Scheduler, now: number): boolean
	return self.Current == nil and now >= self.NextAt
end

-- Seconds until `id` may run again (0 when ready).
function EventScheduler.CooldownLeft(self: Scheduler, id: string, now: number): number
	return math.max(0, (self._readyAt[id] or -math.huge) - now)
end

-- Picks an event by Weight among those off cooldown and marked eligible.
-- Returns nil (and pushes NextAt back by RetryDelay) when none is.
function EventScheduler.Pick(self: Scheduler, now: number, eligible: { [string]: boolean }): Definition?
	local weights: { [string]: number } = {}
	for _, def in self._defs do
		if eligible[def.Id] and self:CooldownLeft(def.Id, now) <= 0 and def.Weight > 0 then
			weights[def.Id] = def.Weight
		end
	end
	local id = self._rng:weighted(weights)
	if id == nil then
		self.NextAt = now + self.Schedule.RetryDelay
		return nil
	end
	return EventDefinitions.get(id)
end

-- Announces `def`: Warning now, Active after `warning` seconds (default WarningTime).
-- Refused ("Busy") while another event is current: events never stack.
function EventScheduler.Begin(self: Scheduler, def: Definition, now: number, warning: number?): (Current?, string?)
	if self.Current then
		return nil, "Busy"
	end
	self._count += 1
	local startAt = now + (warning or self.Schedule.WarningTime)
	local current: Current = {
		Def = def,
		RunId = `{def.Id}#{self._count}`,
		Phase = "Warning",
		WarnedAt = now,
		StartAt = startAt,
		EndAt = startAt + def.Duration,
	}
	self.Current = current
	return current
end

-- Moves the current event along. Returns "Started" when the warning ends,
-- "Expired" when the duration has run out (EventService then calls Finish), or nil.
function EventScheduler.Advance(self: Scheduler, now: number): string?
	local current = self.Current
	if current == nil then
		return nil
	end
	if current.Phase == "Warning" and now >= current.StartAt then
		current.Phase = "Active"
		return "Started"
	end
	if current.Phase == "Active" and now >= current.EndAt then
		return "Expired"
	end
	return nil
end

-- Ends the current event (success, failure or cancelled): starts its Cooldown and
-- the gap before the next one. Returns the event that ended.
function EventScheduler.Finish(self: Scheduler, now: number): Current?
	local current = self.Current
	if current == nil then
		return nil
	end
	self.Current = nil
	self._readyAt[current.Def.Id] = now + current.Def.Cooldown
	self.NextAt = now + self._rng:range(self.Schedule.IntervalMin, self.Schedule.IntervalMax)
	return current
end

return EventScheduler
