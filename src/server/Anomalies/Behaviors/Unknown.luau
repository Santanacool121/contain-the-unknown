--!strict
-- CTU-010 The Unknown: a shape that will not hold still. Its body is a cluster of
-- fragments around a hole in the world, and space bends where it looks.
--
-- Three distinct attacks, each announced on the ground for its whole wind-up and
-- each avoidable by walking (tests check the distances):
--   Rift     a circle of RiftRadius opens under the nearest player (centre fixed
--            when it starts): step out of it.
--   Fold     FoldLanes straight bands radiate from the Unknown, the first aimed at
--            the nearest player: step sideways out of the band.
--   Collapse space caves in around the Unknown itself (CollapseRadius): only used
--            when someone is close; walk away from it.
-- It never uses the same attack twice in a row. Between attacks it drifts and,
-- after a Collapse, slips sideways (a short teleport) unless a beam holds it.
--
-- In the wild an attack knocks back and disrupts equipment; escaped (data.Escaped)
-- BreachService turns hits into damage and it attacks more often.
--
-- Idle/Roaming --player within DetectionRange--> Alerted --AlertTime--> Hostile
-- Hostile: attack whenever the cooldown allows; otherwise keep KeepDistance away
-- Hostile --everyone beyond CalmDistance--> Roaming

local Common = require(script.Parent.Common)

local Unknown = {}

Unknown.Patterns = { "Rift", "Fold", "Collapse" }

local function cooldown(agent: Common.Agent): number
	local t = agent.Def.Tuning
	return if agent.Data.Escaped then t.BreachCooldown else t.AttackCooldown
end

-- The attack each pattern makes against `target` (a player position).
function Unknown.attack(agent: Common.Agent, pattern: string, target: Vector3): Common.Decision
	local t = agent.Def.Tuning
	if pattern == "Rift" then
		return {
			State = "Hostile",
			Hold = true,
			Windup = target,
			WindupTime = t.RiftWindup,
			SlamRadius = t.RiftRadius,
			AttackKind = "Rift",
		}
	elseif pattern == "Fold" then
		local aim = Common.flat(target - agent.Position)
		local base = if aim.Magnitude > 0.1 then math.atan2(aim.Z, aim.X) else 0
		local lanes = {}
		for i = 0, t.FoldLanes - 1 do
			table.insert(lanes, (base + i * (2 * math.pi / t.FoldLanes)) % (2 * math.pi))
		end
		return {
			State = "Hostile",
			Hold = true,
			Windup = agent.Position,
			WindupTime = t.FoldWindup,
			AttackKind = "Fold",
			Lanes = lanes,
			LaneWidth = t.FoldWidth,
			LaneLength = t.FoldLength,
		}
	end
	return {
		State = "Hostile",
		Hold = true,
		Windup = agent.Position,
		WindupTime = t.CollapseWindup,
		SlamRadius = t.CollapseRadius,
		AttackKind = "Collapse",
	}
end

-- Which attack to use now: never the last one, Collapse only with someone close.
function Unknown.choose(agent: Common.Agent, nearestDistance: number, rng): string
	local t = agent.Def.Tuning
	local options = {}
	for _, p in Unknown.Patterns do
		if p ~= agent.Data.LastPattern and (p ~= "Collapse" or nearestDistance <= t.CollapseRadius + 2) then
			table.insert(options, p)
		end
	end
	if #options == 0 then
		table.insert(options, if agent.Data.LastPattern == "Rift" then "Fold" else "Rift")
	end
	return rng:pick(options)
end

function Unknown.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data

	-- A wind-up always lands where it was announced.
	if data.StrikeAt then
		if now >= data.StrikeAt then
			local pending = data.Pending :: Common.Decision
			data.StrikeAt, data.Pending = nil, nil
			data.NextAttack = now + cooldown(agent)
			local strike: Common.Decision = {
				State = "Hostile",
				Hold = true,
				Slam = pending.Windup,
				SlamRadius = pending.SlamRadius,
				AttackKind = pending.AttackKind,
				Lanes = pending.Lanes,
				LaneWidth = pending.LaneWidth,
				LaneLength = pending.LaneLength,
				DisruptDuration = t.DisruptDuration,
			}
			if pending.AttackKind == "Collapse" and not agent.BeingCaptured then
				data.SlipAfter = now + 0.6
			end
			return strike
		end
		return { State = "Hostile", Hold = true }
	end

	-- Reality slips: a short sideways jump after a Collapse (never while held).
	if data.SlipAfter and now >= data.SlipAfter then
		data.SlipAfter = nil
		if not agent.BeingCaptured then
			return { State = "Hostile", Teleport = rng:inDisc(agent.Position, t.SlipDistance) }
		end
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
		if nearest.Distance <= t.AttackRange and now >= (data.NextAttack or 0) then
			local pattern = Unknown.choose(agent, nearest.Distance, rng)
			local decision = Unknown.attack(agent, pattern, nearest.Position)
			data.LastPattern = pattern
			data.Pending = decision
			data.StrikeAt = now + (decision.WindupTime or 1.5)
			return decision
		end
		if agent.BeingCaptured then
			return { State = "Hostile", Hold = true }
		end
		local away = Common.direction(nearest.Position, agent.Position, rng)
		local goal = nearest.Position + away * t.KeepDistance
		if Common.flat(goal - agent.Position).Magnitude < 3 then
			return { State = "Hostile", Hold = true }
		end
		return { State = "Hostile", Target = goal }
	end

	if agent.BeingCaptured then
		return { State = "Stunned", Hold = true }
	end
	return Common.wander(agent, rng, t.RoamRadius, t.IdleChance)
end

return Unknown
