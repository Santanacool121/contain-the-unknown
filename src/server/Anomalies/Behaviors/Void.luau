--!strict
-- CTU-003 The Void: drifts erratically, changing course every second or two. When
-- players come near it turns hostile, darting around them and emitting disruption
-- pulses that knock out nearby capture equipment. A capture beam only slows it.
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> Hostile
-- Hostile: jitter around the nearest player; pulse every PulseInterval
-- Hostile --all players beyond CalmDistance--> Roaming

local Common = require(script.Parent.Common)

local Void = {}

local function nextPulse(t, now: number, rng): number
	return now + rng:range(t.PulseIntervalMin, t.PulseIntervalMax)
end

function Void.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data
	local speed = if agent.BeingCaptured then agent.Def.Capture.SpeedWhileCaptured else 1

	local nearest = perception.Nearest
	local engaged = nearest ~= nil
		and (
			nearest.Distance <= agent.Def.DetectionRange
			or (agent.State == "Hostile" and nearest.Distance <= t.CalmDistance)
		)

	if engaged and nearest then
		if agent.State ~= "Alerted" and agent.State ~= "Hostile" then
			data.PulseAt = nextPulse(t, now, rng)
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end

		local decision: Common.Decision = { State = "Hostile", Target = agent.Target, SpeedMultiplier = speed }
		if agent.Target == nil or now >= (data.NextJitter or 0) or Common.reached(agent) then
			decision.Target = rng:inDisc(nearest.Position, t.JitterRadius)
			data.NextJitter = now + rng:range(t.JitterMin, t.JitterMax)
		end
		if now >= (data.PulseAt or math.huge) then
			decision.Pulse = true
			decision.DisruptDuration = t.DisruptDuration
			data.PulseAt = nextPulse(t, now, rng)
		end
		return decision
	end

	-- Unpredictable drifting around home.
	if agent.State ~= "Roaming" or now >= (data.NextJitter or 0) or Common.reached(agent) then
		data.NextJitter = now + rng:range(t.JitterMin, t.JitterMax) * 2
		return { State = "Roaming", Target = rng:inDisc(agent.Home, t.RoamRadius), SpeedMultiplier = 0.6 * speed }
	end
	return { State = "Roaming", Target = agent.Target, SpeedMultiplier = 0.6 * speed }
end

return Void
