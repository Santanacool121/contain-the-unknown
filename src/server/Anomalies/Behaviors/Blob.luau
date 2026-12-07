--!strict
-- CTU-001 The Blob: wanders near its spawn, startles when a player comes close,
-- then flees until everyone is far away. Held still by a capture beam.
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> Fleeing
-- Fleeing --all players beyond CalmDistance--> Roaming
-- any --capture beam--> Stunned --beam ends--> (normal rules)

local Common = require(script.Parent.Common)

local Blob = {}

local function fleeFrom(agent: Common.Agent, threat: Common.PlayerView, rng): Common.Decision
	local t = agent.Def.Tuning
	local away = Common.direction(threat.Position, agent.Position, rng)
	local side = Vector3.new(-away.Z, 0, away.X) * rng:range(-0.5, 0.5)
	return {
		State = "Fleeing",
		Target = agent.Position + (away + side).Unit * t.FleeDistance,
		SpeedMultiplier = t.FleeSpeedMultiplier,
	}
end

function Blob.decide(agent: Common.Agent, perception: Common.Perception, _now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	if agent.BeingCaptured then
		return { State = "Stunned", Hold = true }
	end

	local nearest = perception.Nearest
	if nearest and nearest.Distance <= agent.Def.DetectionRange then
		if agent.State ~= "Alerted" and agent.State ~= "Fleeing" then
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end
		return fleeFrom(agent, nearest, rng)
	end

	if agent.State == "Fleeing" and nearest and nearest.Distance < t.CalmDistance then
		if Common.reached(agent) then
			return fleeFrom(agent, nearest, rng)
		end
		return { State = "Fleeing", Target = agent.Target, SpeedMultiplier = t.FleeSpeedMultiplier }
	end

	return Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
end

return Blob
