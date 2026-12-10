--!strict
-- CTU-007 The Echo: a floating spectral figure that throws its voice.
--
-- Concealed (the scanner shows every Echo signal as "UNVERIFIED SIGNAL"), it drifts
-- slowly and, every DecoyInterval seconds, either projects a false signal (a decoy:
-- the same model, the same sounds, up to MaxDecoys alive) or throws its voice from
-- one of its signals (a call sound somewhere it may not be). The service runs the
-- decoys with this same module (agent.Data.Decoy).
--
-- Scanning a signal without a break for RevealTime verifies it:
--   * a false signal dissolves ("FALSE SIGNAL"),
--   * the real Echo is revealed: every false signal collapses and it can be
--     discovered and captured (Advanced Scanner). It keeps away from people, and
--     left alone for RevealedFor seconds it conceals itself again.
--
-- Concealed: Idle/Roaming --scanned RevealTime--> Alerted (revealed) --> Fleeing
-- Fleeing --nobody within CalmDistance for RevealedFor--> concealed again
-- Decoy:     Idle/Roaming --scanned RevealTime--> Dissolve; DecoyLifetime --> Fade
--
-- Escaped (a containment breach, data.Escaped) it is already known and never hides,
-- but it keeps throwing false signals around the facility every DecoyInterval, so
-- responders must still find the real one (the service places those inside the
-- facility bounds; they look like the real Echo and can never be captured).

local Common = require(script.Parent.Common)

local Echo = {}

local function decoy(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data
	local scanned = Common.anyScanning(perception)
	if Common.scanComplete(data, scanned, now, t.RevealTime) then
		return { State = "Alerted", Hold = true, Dissolve = true }
	end
	if data.ExpireAt and now >= data.ExpireAt and not scanned then
		return { State = "Idle", Hold = true, Fade = true }
	end
	if scanned then
		return { State = "Idle", Hold = true }
	end
	local decision = Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
	decision.SpeedMultiplier = t.DriftSpeed
	return decision
end

function Echo.decide(agent: Common.Agent, perception: Common.Perception, now: number, rng): Common.Decision
	local data = agent.Data
	if data.Decoy then
		return decoy(agent, perception, now, rng)
	end
	local t = agent.Def.Tuning
	local scanned = Common.anyScanning(perception)

	if not data.Revealed then
		if Common.scanComplete(data, scanned, now, t.RevealTime) then
			data.Revealed = true
			data.CalmSince = nil
			return { State = "Alerted", Hold = true, Disguised = false, Collapse = true }
		end
		if scanned then
			-- Holds still under the beam, exactly like its false signals do.
			return { State = "Idle", Hold = true }
		end
		local decision = Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
		decision.SpeedMultiplier = t.DriftSpeed
		if now >= (data.EchoAt or 0) and not agent.BeingCaptured then
			data.EchoAt = now + t.DecoyInterval
			decision.Echo = true
		end
		return decision
	end

	-- Revealed.
	local slow = if agent.BeingCaptured then agent.Def.Capture.SpeedWhileCaptured else 1
	local breachEcho = false
	if data.Escaped and now >= (data.EchoAt or 0) and not agent.BeingCaptured then
		data.EchoAt = now + t.DecoyInterval
		breachEcho = true
	end
	local decision = Echo.revealed(agent, perception, now, rng, slow)
	if breachEcho then
		decision.Echo = true
	end
	return decision
end

function Echo.revealed(
	agent: Common.Agent,
	perception: Common.Perception,
	now: number,
	rng,
	slow: number
): Common.Decision
	local t = agent.Def.Tuning
	local data = agent.Data
	local nearest = perception.Nearest
	if nearest == nil or nearest.Distance > t.CalmDistance then
		data.CalmSince = data.CalmSince or now
		if now - data.CalmSince >= t.RevealedFor and not agent.BeingCaptured and not data.Escaped then
			data.Revealed = false
			data.CalmSince = nil
			data.EchoAt = now + t.DecoyInterval
			return { State = "Idle", Hold = true, Disguised = true }
		end
		return Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
	end
	data.CalmSince = nil
	if agent.State == "Alerted" and agent.StateTime < 1 then
		return { State = "Alerted", Hold = true }
	end
	if nearest.Distance > t.FleeDistance and agent.State ~= "Fleeing" then
		local decision = Common.wander(agent, rng, t.WanderRadius, t.IdleChance)
		decision.SpeedMultiplier = slow
		return decision
	end
	if agent.State ~= "Fleeing" or Common.reached(agent) then
		local away = Common.direction(nearest.Position, agent.Position, rng)
		local side = Vector3.new(-away.Z, 0, away.X) * rng:range(-0.6, 0.6)
		return {
			State = "Fleeing",
			Target = agent.Position + (away + side).Unit * t.FleeDistance,
			SpeedMultiplier = t.FleeSpeedMultiplier * slow,
		}
	end
	return { State = "Fleeing", Target = agent.Target, SpeedMultiplier = t.FleeSpeedMultiplier * slow }
end

return Echo
