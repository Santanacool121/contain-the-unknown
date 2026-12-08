--!strict
-- CTU-004 The Shade: a smoke figure that lives in the dark. It roams the unlit parts
-- of the forest, keeping away from lamps. Unlit, it is curious and creeps up to a
-- player (stopping at LingerDistance). A scanner lamp aimed at it (server-verified,
-- PlayerView.Lit) drives it back fast. A capture beam only slows it.
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> creep (Roaming)
-- any --lit by a scanner lamp--> Fleeing (away from that player) --unlit--> normal rules

local Common = require(script.Parent.Common)

local Shade = {}

local function nearLamp(p: Vector3, lamps: { Vector3 }?, radius: number): boolean
	for _, lamp in lamps or {} do
		if Common.flat(lamp - p).Magnitude < radius then
			return true
		end
	end
	return false
end

-- A point `distance` away from `from`, turned aside if it would end next to a lamp.
local function retreatTarget(agent: Common.Agent, from: Vector3, distance: number, lamps, rng): Vector3
	local t = agent.Def.Tuning
	local away = Common.direction(from, agent.Position, rng)
	for _, turn in { 0, 0.6, -0.6, 1.2, -1.2 } do
		local dir = CFrame.Angles(0, turn, 0):VectorToWorldSpace(away)
		local target = agent.Position + dir * distance
		if not nearLamp(target, lamps, t.LightAvoidRadius) then
			return target
		end
	end
	return agent.Position + away * distance
end

function Shade.decide(agent: Common.Agent, perception: Common.Perception, _now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local slow = if agent.BeingCaptured then agent.Def.Capture.SpeedWhileCaptured else 1

	for _, p in perception.Players do
		if p.Lit then
			return {
				State = "Fleeing",
				Target = retreatTarget(agent, p.Position, t.RetreatDistance, perception.Lamps, rng),
				SpeedMultiplier = t.RetreatSpeedMultiplier * slow,
			}
		end
	end

	local nearest = perception.Nearest
	if nearest and nearest.Distance <= agent.Def.DetectionRange then
		if agent.State ~= "Alerted" and agent.State ~= "Roaming" and agent.State ~= "Fleeing" then
			return { State = "Alerted", Hold = true }
		end
		if agent.State == "Alerted" and agent.StateTime < t.AlertTime then
			return { State = "Alerted", Hold = true }
		end
		-- Creep towards the player, but stop at a distance; never into lamp light.
		local toward = Common.direction(agent.Position, nearest.Position, rng)
		if nearest.Distance <= t.LingerDistance then
			return { State = "Roaming", Hold = true }
		end
		local target = nearest.Position - toward * t.LingerDistance
		if nearLamp(target, perception.Lamps, t.LightAvoidRadius) then
			return { State = "Roaming", Hold = true }
		end
		return { State = "Roaming", Target = target, SpeedMultiplier = t.CreepSpeedMultiplier * slow }
	end

	local decision = Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
	if decision.Target and decision.Target ~= agent.Target then
		for _ = 1, 4 do
			if not nearLamp(decision.Target :: Vector3, perception.Lamps, t.LightAvoidRadius) then
				break
			end
			decision.Target = rng:inDisc(agent.Home, t.RoamRadius)
		end
		if nearLamp(decision.Target :: Vector3, perception.Lamps, t.LightAvoidRadius) then
			return { State = "Idle", Hold = true }
		end
	end
	if decision.SpeedMultiplier == nil then
		decision.SpeedMultiplier = slow
	end
	return decision
end

return Shade
