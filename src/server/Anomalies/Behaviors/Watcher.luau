--!strict
-- CTU-002 The Watcher: cannot move while any nearby player is looking at it
-- (observation is validated by the server, see AnomalyService). Unobserved, it
-- closes in on the nearest player quickly. If it reaches someone it disrupts their
-- scanner and vanishes to somewhere else while nobody is looking.
--
-- observed --> Stunned (frozen)
-- unobserved, player within DetectionRange --> Hostile (stalking)
-- reached a player --> Alerted + disrupt + teleport away, then a short rest
-- nobody near --> Idle/Roaming slowly

local Common = require(script.Parent.Common)

local Watcher = {}

local REST_AFTER_REACH = 6 -- seconds it wanders before stalking again

function Watcher.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning

	if Common.anyObserving(perception) then
		return { State = "Stunned", Hold = true }
	end

	local nearest = perception.Nearest
	local resting = now < (agent.Data.RestUntil or -math.huge)
	if nearest and nearest.Distance <= agent.Def.DetectionRange and not resting then
		if nearest.Distance <= t.ReachDistance then
			agent.Data.RestUntil = now + REST_AFTER_REACH
			local away = Common.direction(nearest.Position, agent.Position, rng)
			return {
				State = "Alerted",
				Hold = true,
				Disrupt = { nearest.Key },
				DisruptDuration = t.DisruptDuration,
				Teleport = agent.Position + away * t.RelocateDistance,
			}
		end
		return {
			State = "Hostile",
			Target = nearest.Position,
			SpeedMultiplier = t.StalkSpeed / agent.Def.MoveSpeed,
		}
	end

	return Common.wander(agent, rng, t.RoamRadius, 0.5)
end

return Watcher
