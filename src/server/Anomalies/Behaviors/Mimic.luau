--!strict
-- CTU-006 The Mimic: disguised as generic research staff (no name, no chat: it
-- never pretends to be a real player). Disguised, it strolls between nearby spots
-- and stands about like a worker, ignoring people. Visual mistakes (client
-- animation) are the only clue.
--
-- A player holding a scanner on it (server-verified, PlayerView.Scanning) builds up
-- a reveal; RevealTime seconds of continuous scanning reveal it. Revealed, it can be
-- discovered and captured: it flees fast and blinks short distances while nobody is
-- looking. Left alone for RevealedFor seconds it puts its disguise back on.
--
-- Disguised: Idle/Roaming (slow) --scanned RevealTime--> Alerted (reveal) --> Fleeing
-- Fleeing --nobody within CalmDistance for RevealedFor--> disguise again

local Common = require(script.Parent.Common)

local Mimic = {}

function Mimic.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data
	local slow = if agent.BeingCaptured then agent.Def.Capture.SpeedWhileCaptured else 1

	local scanned = false
	for _, p in perception.Players do
		if p.Scanning then
			scanned = true
			break
		end
	end

	if not data.Revealed then
		if scanned then
			data.ScanSince = data.ScanSince or now
			if now - data.ScanSince >= t.RevealTime then
				data.Revealed = true
				data.ScanSince = nil
				data.CalmSince = nil
				return { State = "Alerted", Hold = true, Disguised = false }
			end
			-- Being looked at: freeze and turn to face them, like a person would.
			return { State = "Idle", Hold = true }
		end
		data.ScanSince = nil
		local decision = Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
		decision.SpeedMultiplier = 0.6
		return decision
	end

	-- Revealed.
	local nearest = perception.Nearest
	if nearest == nil or nearest.Distance > t.CalmDistance then
		data.CalmSince = data.CalmSince or now
		if now - data.CalmSince >= t.RevealedFor and not agent.BeingCaptured then
			data.Revealed = false
			data.CalmSince = nil
			return { State = "Idle", Hold = true, Disguised = true }
		end
		return Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
	end
	data.CalmSince = nil
	if agent.State == "Alerted" and agent.StateTime < 0.8 then
		return { State = "Alerted", Hold = true }
	end
	local away = Common.direction(nearest.Position, agent.Position, rng)
	if not scanned and now >= (data.BlinkAt or 0) and not agent.BeingCaptured then
		data.BlinkAt = now + t.BlinkInterval
		local side = Vector3.new(-away.Z, 0, away.X) * rng:range(-0.6, 0.6)
		return { State = "Fleeing", Teleport = agent.Position + (away + side).Unit * t.BlinkDistance }
	end
	if agent.State ~= "Fleeing" or Common.reached(agent) then
		local side = Vector3.new(-away.Z, 0, away.X) * rng:range(-0.5, 0.5)
		return {
			State = "Fleeing",
			Target = agent.Position + (away + side).Unit * t.FleeDistance,
			SpeedMultiplier = t.FleeSpeedMultiplier * slow,
		}
	end
	return { State = "Fleeing", Target = agent.Target, SpeedMultiplier = t.FleeSpeedMultiplier * slow }
end

return Mimic
