--!strict
-- CTU-009 The Eclipse: a floating disc of absolute dark inside a burning corona.
--
-- It drifts after players at a distance and does two things:
--   * Blackout (never damaging): its corona dims for BlackoutWarnTime, then every
--     light within BlackoutRadius goes out for BlackoutDuration and scanners there
--     are knocked out for DisruptDuration. Capture between blackouts.
--   * Flare (the damaging attack, always telegraphed): when someone is within
--     FlareTrigger it holds still and its corona swells over a ring on the ground
--     for FlareWindup seconds; then the flare bursts over FlareRadius. In the wild a
--     flare knocks back and disrupts; escaped (a breach) BreachService turns it into
--     damage. The centre is fixed when the wind-up starts, and FlareRadius is far
--     inside what a walking player covers in FlareWindup, so it is avoidable.
--
-- A wind-up (flare or blackout) always finishes. Escaped (data.Escaped) it blacks
-- out more often (BreachBlackoutCooldown).
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> Hostile
-- Hostile: hover KeepDistance from the nearest player; blackout and flare on timers
-- Hostile --everyone beyond CalmDistance--> Roaming

local Common = require(script.Parent.Common)

local Eclipse = {}

local function blackoutCooldown(agent: Common.Agent): number
	local t = agent.Def.Tuning
	return if agent.Data.Escaped then t.BreachBlackoutCooldown else t.BlackoutCooldown
end

function Eclipse.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data

	-- Committed wind-ups finish first, even if everyone has left.
	if data.FlareAt then
		if now >= data.FlareAt then
			local at = data.FlareCenter or agent.Position
			data.FlareAt, data.FlareCenter = nil, nil
			data.NextFlare = now + t.FlareCooldown
			return {
				State = "Hostile",
				Hold = true,
				Slam = at,
				SlamRadius = t.FlareRadius,
				AttackKind = "Flare",
				DisruptDuration = t.FlareDisrupt,
			}
		end
		return { State = "Hostile", Hold = true }
	end
	if data.BlackoutAt and now >= data.BlackoutAt then
		data.BlackoutAt = nil
		data.NextBlackout = now + blackoutCooldown(agent)
		return {
			State = "Hostile",
			Hold = true,
			Blackout = true,
			BlackoutRadius = t.BlackoutRadius,
			BlackoutDuration = t.BlackoutDuration,
			DisruptDuration = t.ScannerDisrupt,
		}
	end

	local nearest = perception.Nearest
	local engaged = nearest ~= nil
		and (
			nearest.Distance <= agent.Def.DetectionRange
			or (agent.State == "Hostile" and nearest.Distance <= t.CalmDistance)
		)
	if engaged and nearest then
		if agent.State ~= "Alerted" and agent.State ~= "Hostile" then
			data.NextBlackout = data.NextBlackout or now + t.FirstBlackoutDelay
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end
		if nearest.Distance <= t.FlareTrigger and now >= (data.NextFlare or 0) and data.BlackoutAt == nil then
			data.FlareAt = now + t.FlareWindup
			data.FlareCenter = agent.Position
			return {
				State = "Hostile",
				Hold = true,
				Windup = agent.Position,
				WindupTime = t.FlareWindup,
				SlamRadius = t.FlareRadius,
				AttackKind = "Flare",
			}
		end
		if now >= (data.NextBlackout or 0) and data.BlackoutAt == nil and nearest.Distance <= t.BlackoutRadius then
			data.BlackoutAt = now + t.BlackoutWarnTime
			return {
				State = "Hostile",
				Hold = true,
				BlackoutWarn = t.BlackoutWarnTime,
				BlackoutRadius = t.BlackoutRadius,
			}
		end
		if agent.BeingCaptured then
			return { State = "Hostile", Hold = true }
		end
		-- Hover at KeepDistance: never presses into players, never runs away.
		local away = Common.direction(nearest.Position, agent.Position, rng)
		local goal = nearest.Position + away * t.KeepDistance
		if Common.flat(goal - agent.Position).Magnitude < 3 then
			return { State = "Hostile", Hold = true }
		end
		return { State = "Hostile", Target = goal, SpeedMultiplier = t.HoverSpeed }
	end

	if agent.BeingCaptured then
		return { State = "Stunned", Hold = true }
	end
	return Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
end

return Eclipse
