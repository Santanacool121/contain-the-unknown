--!strict
-- Sprint stamina rules (Phase 7F). Pure and unit-tested; the server runs them for
-- every player (SprintManager) and is the only authority. The client only displays
-- what the server replicates.
--
--   * Sprinting drains StaminaSeconds of stamina in StaminaSeconds of real time,
--     unless the player is somewhere with unlimited sprint (hub, facilities, zone
--     safe areas).
--   * Not sprinting recovers it from empty to full in RecoverSeconds (after
--     RecoverDelay).
--   * Running out stops the sprint; it may start again at RestartFraction.
--   * A sprint needs the player to want it, be eligible (alive, standing, not
--     travelling) and be pressing a direction.

local ZoneInfo = require(script.Parent.Parent.ZoneInfo)

export type Config = {
	WalkSpeed: number,
	SprintSpeed: number,
	StaminaSeconds: number,
	RecoverSeconds: number,
	RecoverDelay: number,
	RestartFraction: number,
	[string]: any,
}

export type State = {
	Stamina: number, -- seconds of sprint left (0..StaminaSeconds)
	Active: boolean, -- sprinting right now
	Exhausted: boolean, -- ran out; waiting for RestartFraction
	SinceSprint: number, -- seconds since the last sprint ended
}

export type Input = {
	Wants: boolean, -- the player is holding / toggled sprint
	Eligible: boolean, -- alive, not seated, not travelling
	Moving: boolean, -- pressing a direction
	Unlimited: boolean, -- hub, facility or zone safe area
}

local Stamina = {}

function Stamina.new(config: Config): State
	return { Stamina = config.StaminaSeconds, Active = false, Exhausted = false, SinceSprint = math.huge }
end

-- Stamina as a fraction 0..1.
function Stamina.fraction(state: State, config: Config): number
	return math.clamp(state.Stamina / config.StaminaSeconds, 0, 1)
end

-- Advances `state` by `dt` seconds. Returns the walk speed to apply.
function Stamina.step(state: State, config: Config, dt: number, input: Input): number
	dt = math.max(0, dt)
	local max = config.StaminaSeconds

	if state.Exhausted and state.Stamina >= max * config.RestartFraction then
		state.Exhausted = false
	end
	local canSprint = input.Wants and input.Eligible and input.Moving and not state.Exhausted
	if canSprint and not input.Unlimited and state.Stamina <= 0 then
		canSprint = false
	end

	if canSprint then
		state.Active = true
		state.SinceSprint = 0
		if not input.Unlimited then
			state.Stamina = math.max(0, state.Stamina - dt)
			if state.Stamina <= 0 then
				state.Exhausted = true
				state.Active = false -- out of stamina: back to walking from now
			end
		end
	else
		if state.Active then
			state.SinceSprint = 0
		end
		state.Active = false
	end

	-- Recovery whenever no stamina is being spent (also while sprinting for free).
	local spending = state.Active and not input.Unlimited
	if not spending then
		state.SinceSprint += dt
		local recoverTime = math.max(0, state.SinceSprint - config.RecoverDelay)
		local usable = math.min(dt, recoverTime)
		state.Stamina = math.min(max, state.Stamina + usable * max / config.RecoverSeconds)
	end

	return if state.Active then config.SprintSpeed else config.WalkSpeed
end

-- Unlimited sprint: anywhere outside the exploration zones (the hub, with HQ, the
-- plaza, the avenue and every player facility) and inside each zone's safe area.
function Stamina.isUnlimited(position: Vector3): boolean
	local zone = ZoneInfo.at(position)
	if zone == nil then
		return true
	end
	return ZoneInfo.inRect(position, zone.SafeZone)
end

return Stamina
