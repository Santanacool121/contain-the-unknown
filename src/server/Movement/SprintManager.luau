--!strict
-- Every player's sprint state on the server (Phase 7F). Pure and unit-tested:
-- SprintService feeds it what it sees (wants, alive, moving, position) and applies
-- the speeds it returns. Clients can only say whether they *want* to sprint; how
-- much stamina is left and whether a sprint is allowed is decided here.

local Stamina = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Movement.Stamina)

export type Probe = {
	Eligible: boolean, -- alive, not seated, not travelling
	Moving: boolean,
	Position: Vector3?,
}

export type Report = {
	Speed: number,
	Fraction: number, -- stamina 0..1
	Active: boolean,
	Unlimited: boolean,
}

type Entry = { State: Stamina.State, Wants: boolean, Unlimited: boolean }

local SprintManager = {}
SprintManager.__index = SprintManager

export type Manager = typeof(setmetatable(
	{} :: {
		Config: Stamina.Config,
		_entries: { [any]: Entry },
		_isUnlimited: (Vector3) -> boolean,
	},
	SprintManager
))

function SprintManager.new(config: Stamina.Config, isUnlimited: ((Vector3) -> boolean)?): Manager
	return setmetatable({
		Config = config,
		_entries = {},
		_isUnlimited = isUnlimited or Stamina.isUnlimited,
	}, SprintManager)
end

local function entryOf(self: Manager, key: any): Entry
	local entry = self._entries[key]
	if entry == nil then
		entry = { State = Stamina.new(self.Config), Wants = false, Unlimited = true }
		self._entries[key] = entry
	end
	return entry
end

-- The client's request (validated as a boolean by the remote).
function SprintManager.SetWants(self: Manager, key: any, wants: boolean)
	entryOf(self, key).Wants = wants == true
end

-- New character (join or respawn): full stamina, walking, request cleared.
function SprintManager.Reset(self: Manager, key: any)
	self._entries[key] = { State = Stamina.new(self.Config), Wants = false, Unlimited = true }
end

function SprintManager.Remove(self: Manager, key: any)
	self._entries[key] = nil
end

-- Advances one player by `dt` seconds.
function SprintManager.Step(self: Manager, key: any, dt: number, probe: Probe): Report
	local entry = entryOf(self, key)
	local unlimited = if probe.Position then self._isUnlimited(probe.Position) else true
	entry.Unlimited = unlimited
	local speed = Stamina.step(entry.State, self.Config, dt, {
		Wants = entry.Wants,
		Eligible = probe.Eligible,
		Moving = probe.Moving,
		Unlimited = unlimited,
	})
	return {
		Speed = speed,
		Fraction = Stamina.fraction(entry.State, self.Config),
		Active = entry.State.Active,
		Unlimited = unlimited,
	}
end

function SprintManager.StateOf(self: Manager, key: any): Stamina.State?
	local entry = self._entries[key]
	return if entry then entry.State else nil
end

return SprintManager
