--!strict
-- CTU-005 The Shard: a slow crystalline creature. Wherever it rests it grows a
-- crystal (at most MaxGrowths at a time; growths are scenery: no item, no reward).
-- When a player comes close it braces and fires splinter bursts that knock out
-- nearby scanners. A capture beam holds it still, but the channel is long.
--
-- Idle/Roaming: wander slowly; Grow every GrowInterval while idle
-- --player within DetectionRange--> Alerted --AlertTime--> Hostile (hold, pulse)
-- Hostile --all players beyond CalmDistance--> Roaming

local Common = require(script.Parent.Common)

local Shard = {}

function Shard.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data
	if agent.BeingCaptured then
		return { State = "Stunned", Hold = true }
	end

	local nearest = perception.Nearest
	local engaged = nearest ~= nil
		and (
			nearest.Distance <= agent.Def.DetectionRange
			or (agent.State == "Hostile" and nearest.Distance <= t.CalmDistance)
		)
	if engaged then
		if agent.State ~= "Alerted" and agent.State ~= "Hostile" then
			data.PulseAt = now + t.AlertTime + rng:range(1, 2)
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end
		local decision: Common.Decision = { State = "Hostile", Hold = true }
		if now >= (data.PulseAt or math.huge) then
			decision.Pulse = true
			decision.DisruptDuration = t.DisruptDuration
			data.PulseAt = now + rng:range(t.PulseIntervalMin, t.PulseIntervalMax)
		end
		return decision
	end

	local decision = Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
	if decision.State == "Idle" and now >= (data.GrowAt or 0) then
		data.GrowAt = now + t.GrowInterval
		decision.Grow = true
	end
	return decision
end

return Shard
