--!strict
-- State of one anomaly. Pure (no engine calls) so it is unit-tested.
--
-- States: Idle, Roaming, Alerted, Fleeing, Hostile, Stunned, Captured.
-- Each definition lists which states it uses (the Blob never turns Hostile, the
-- Watcher never flees). Captured is final. Illegal changes are refused, not thrown,
-- so a behaviour bug cannot crash the AI loop; the caller logs the refusal.

local AnomalyDefinitions =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Anomalies.AnomalyDefinitions)

type State = AnomalyDefinitions.State

local ALL_STATES: { State } = { "Idle", "Roaming", "Alerted", "Fleeing", "Hostile", "Stunned", "Captured" }

-- From -> allowed next states (before the per-definition filter).
local TRANSITIONS: { [State]: { [State]: boolean } } = {
	Idle = { Roaming = true, Alerted = true, Fleeing = true, Hostile = true, Stunned = true, Captured = true },
	Roaming = { Idle = true, Alerted = true, Fleeing = true, Hostile = true, Stunned = true, Captured = true },
	Alerted = { Idle = true, Roaming = true, Fleeing = true, Hostile = true, Stunned = true, Captured = true },
	Fleeing = { Idle = true, Roaming = true, Alerted = true, Stunned = true, Captured = true },
	Hostile = { Idle = true, Roaming = true, Alerted = true, Fleeing = true, Stunned = true, Captured = true },
	Stunned = { Idle = true, Roaming = true, Alerted = true, Fleeing = true, Hostile = true, Captured = true },
	Captured = {},
}

local AnomalyStateMachine = {}
AnomalyStateMachine.__index = AnomalyStateMachine
AnomalyStateMachine.States = ALL_STATES
AnomalyStateMachine.Transitions = TRANSITIONS

export type StateMachine = typeof(setmetatable(
	{} :: {
		State: State,
		Since: number,
		Previous: State?,
		_allowed: { [State]: boolean },
	},
	AnomalyStateMachine
))

function AnomalyStateMachine.new(allowedStates: { State }, now: number, initial: State?): StateMachine
	local allowed = {}
	for _, state in allowedStates do
		assert(TRANSITIONS[state] ~= nil, `unknown state {state}`)
		allowed[state] = true
	end
	local start: State = initial or "Idle"
	assert(allowed[start], `initial state {start} not allowed`)
	return setmetatable({ State = start, Since = now, Previous = nil, _allowed = allowed }, AnomalyStateMachine)
end

function AnomalyStateMachine.CanEnter(self: StateMachine, state: State): (boolean, string?)
	if TRANSITIONS[state] == nil then
		return false, `unknown state {tostring(state)}`
	end
	if not self._allowed[state] then
		return false, `{state} not used by this anomaly`
	end
	if state == self.State then
		return true
	end
	if not TRANSITIONS[self.State][state] then
		return false, `{self.State} -> {state} not allowed`
	end
	return true
end

-- Changes state. Returns true if the state is now `state` (also when it already was).
function AnomalyStateMachine.Set(self: StateMachine, state: State, now: number): (boolean, string?)
	local ok, reason = self:CanEnter(state)
	if not ok then
		return false, reason
	end
	if state ~= self.State then
		self.Previous = self.State
		self.State = state
		self.Since = now
	end
	return true
end

function AnomalyStateMachine.TimeIn(self: StateMachine, now: number): number
	return now - self.Since
end

function AnomalyStateMachine.IsFinal(self: StateMachine): boolean
	return self.State == "Captured"
end

return AnomalyStateMachine
