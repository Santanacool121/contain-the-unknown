--!strict
-- CTU-008 The Colossus: a slow giant of mine rock with glowing seams.
--
-- It plods towards anyone who comes close (slower than a walking player) and, when
-- someone is within SlamTrigger, plants its feet and raises both arms: the wind-up.
-- The slam lands WindupTime seconds later on the spot it chose when the wind-up
-- began; everyone inside SlamRadius at that moment is hit. The wind-up is announced
-- to clients (a glowing ring on the ground, grinding sound, raised arms), and a
-- player walking away covers the radius well inside the wind-up, so every slam
-- can be avoided. It never moves during a wind-up.
--
-- A capture beam roots it (HoldsTarget) but does not stop the slams: capture from
-- outside the ring (Capture.MaxRange is longer than SlamRadius).
--
-- Escaped (data.Escaped, set by AnomalyService for breaches) it slams more often and
-- wider (BreachCooldown, BreachRadius); BreachService turns its slams into damage and
-- knocked-out chamber equipment.
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> Hostile
-- Hostile: approach; player within SlamTrigger and cooldown over --> wind-up (Hold)
--          wind-up over --> Slam (Hold) --> cooldown
-- Hostile --all players beyond CalmDistance--> Roaming

local Common = require(script.Parent.Common)

local Colossus = {}

-- Radius and cooldown for this agent (wider and faster during a breach).
function Colossus.slamRadius(agent: Common.Agent): number
	local t = agent.Def.Tuning
	return if agent.Data.Escaped then t.BreachRadius else t.SlamRadius
end

local function cooldown(agent: Common.Agent): number
	local t = agent.Def.Tuning
	return if agent.Data.Escaped then t.BreachCooldown else t.SlamCooldown
end

function Colossus.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data

	-- A wind-up always finishes, even if everyone has left: the slam is committed.
	if data.SlamAt then
		if now >= data.SlamAt then
			local at = data.SlamCenter
			data.SlamAt = nil
			data.SlamCenter = nil
			data.NextSlam = now + cooldown(agent)
			return {
				State = "Hostile",
				Hold = true,
				Slam = at or agent.Position,
				SlamRadius = Colossus.slamRadius(agent),
				DisruptDuration = t.DisruptDuration,
			}
		end
		return { State = "Hostile", Hold = true }
	end

	local nearest = perception.Nearest
	local engaged = nearest ~= nil
		and (
			nearest.Distance <= agent.Def.DetectionRange
			or (agent.State == "Hostile" and nearest.Distance <= t.CalmDistance)
		)
	if engaged and nearest then
		if agent.State ~= "Alerted" and agent.State ~= "Hostile" then
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end
		if nearest.Distance <= t.SlamTrigger and now >= (data.NextSlam or 0) then
			data.SlamAt = now + t.WindupTime
			data.SlamCenter = agent.Position
			return {
				State = "Hostile",
				Hold = true,
				Windup = agent.Position,
				SlamRadius = Colossus.slamRadius(agent),
				WindupTime = t.WindupTime,
			}
		end
		if agent.BeingCaptured then
			return { State = "Hostile", Hold = true }
		end
		-- Close in, but stop a little short so players can always walk round it.
		if nearest.Distance <= 6 then
			return { State = "Hostile", Hold = true }
		end
		return { State = "Hostile", Target = nearest.Position, SpeedMultiplier = t.ChaseSpeed }
	end

	if agent.BeingCaptured then
		return { State = "Stunned", Hold = true }
	end
	return Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
end

return Colossus
