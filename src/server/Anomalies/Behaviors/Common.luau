--!strict
-- Types and helpers shared by anomaly behaviours.
--
-- A behaviour is a pure function `decide(agent, perception, now, rng) -> Decision`.
-- It reads a snapshot of the anomaly and the players around it and returns what the
-- anomaly should do next. AnomalyService applies the decision (state change through
-- the state machine, movement, effects). Keeping behaviours pure makes them cheap to
-- run only every ThinkInterval seconds and easy to unit-test.

local AnomalyDefinitions =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Anomalies.AnomalyDefinitions)
local Rng = require(script.Parent.Parent.Parent.Util.Rng)

export type State = AnomalyDefinitions.State

export type Agent = {
	Def: AnomalyDefinitions.Definition,
	State: State,
	StateTime: number, -- seconds in the current state
	Position: Vector3,
	Home: Vector3, -- its spawn point
	Target: Vector3?, -- where it is currently heading
	BeingCaptured: boolean,
	Data: { [string]: any }, -- behaviour memory, kept between decisions
}

export type PlayerView = {
	Key: any,
	Position: Vector3,
	Distance: number,
	Observing: boolean, -- validated by the server: looking at this anomaly, in range, clear line of sight
	Scanning: boolean?, -- Observing with the scanner equipped (Mimic reveal)
	Lit: boolean?, -- Scanning, so its scanner lamp shines on the anomaly (Shade)
}

export type Perception = {
	Players: { PlayerView }, -- nearest first
	Nearest: PlayerView?,
	Lamps: { Vector3 }?, -- the zone's light positions (the Shade avoids them)
}

export type Decision = {
	State: State,
	Target: Vector3?, -- move here
	Hold: boolean?, -- stay where it is
	SpeedMultiplier: number?, -- times Def.MoveSpeed
	Teleport: Vector3?, -- jump here instantly (only while nobody is watching)
	Pulse: boolean?, -- emit a disruption pulse
	Disrupt: { any }?, -- player keys whose equipment is disrupted
	DisruptDuration: number?,
	Grow: boolean?, -- grow a crystal here (Shard; scenery only, never an item)
	Disguised: boolean?, -- put the disguise on (true) or drop it (false) (Mimic, Echo)
	Echo: boolean?, -- project a false signal, or throw its voice from one (Echo)
	Dissolve: boolean?, -- this false signal was exposed: vanish (Echo decoy)
	Fade: boolean?, -- this false signal fades quietly (Echo decoy, expired)
	Collapse: boolean?, -- every false signal of this Echo vanishes (it was found)
	-- Colossus (Phase 7B): a telegraphed ground slam. Windup announces where it will
	-- land (clients show the ring for WindupTime); Slam is the impact: everyone within
	-- SlamRadius of that point at that moment is hit.
	Windup: Vector3?,
	WindupTime: number?,
	Slam: Vector3?,
	SlamRadius: number?,
	-- Phase 7C: the same wind-up / strike pair for the Eclipse and the Unknown, with a
	-- shape (Shared/Anomalies/AttackShapes) and a name the client shows. Lanes are
	-- straight bands from the centre along each angle; without Lanes it is a circle
	-- of SlamRadius. Set on both the Windup and the Slam decision.
	AttackKind: string?, -- "Flare", "Rift", "Fold", "Collapse" (nil: Colossus slam)
	Lanes: { number }?,
	LaneWidth: number?,
	LaneLength: number?,
	-- Eclipse blackout (never damaging): BlackoutWarn dims its corona for a moment,
	-- then Blackout puts out the lights within BlackoutRadius for BlackoutDuration
	-- and knocks out scanners there for DisruptDuration.
	BlackoutWarn: number?, -- seconds until the blackout
	Blackout: boolean?,
	BlackoutRadius: number?,
	BlackoutDuration: number?,
}

export type Behavior = {
	decide: (agent: Agent, perception: Perception, now: number, rng: Rng.Rng) -> Decision,
}

local Common = {}

local REACHED = 3

function Common.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Common.reached(agent: Agent): boolean
	local target = agent.Target
	return target == nil or Common.flat(agent.Position - target).Magnitude < REACHED
end

-- Horizontal unit vector from `from` to `to`; random if they coincide.
function Common.direction(from: Vector3, to: Vector3, rng: Rng.Rng): Vector3
	local d = Common.flat(to - from)
	if d.Magnitude < 0.01 then
		local a = rng:next() * math.pi * 2
		return Vector3.new(math.cos(a), 0, math.sin(a))
	end
	return d.Unit
end

-- Default wandering: pause now and then, otherwise walk to random points near home.
function Common.wander(agent: Agent, rng: Rng.Rng, radius: number, idleChance: number): Decision
	if agent.State == "Idle" and agent.StateTime < (agent.Data.IdleFor or 0) then
		return { State = "Idle", Hold = true }
	end
	if agent.State == "Roaming" and not Common.reached(agent) then
		return { State = "Roaming", Target = agent.Target }
	end
	if agent.State == "Roaming" and rng:chance(idleChance) then
		agent.Data.IdleFor = rng:range(2, 5)
		return { State = "Idle", Hold = true }
	end
	return { State = "Roaming", Target = rng:inDisc(agent.Home, radius) }
end

-- Is any player holding a scanner on it (server-verified)?
function Common.anyScanning(perception: Perception): boolean
	for _, p in perception.Players do
		if p.Scanning then
			return true
		end
	end
	return false
end

-- Continuous-scan timer shared by the Mimic and the Echo: true once players have
-- scanned it without a break for `seconds`. A break resets the timer.
function Common.scanComplete(data: { [string]: any }, scanned: boolean, now: number, seconds: number): boolean
	if not scanned then
		data.ScanSince = nil
		return false
	end
	data.ScanSince = data.ScanSince or now
	if now - data.ScanSince >= seconds then
		data.ScanSince = nil
		return true
	end
	return false
end

function Common.anyObserving(perception: Perception): boolean
	for _, p in perception.Players do
		if p.Observing then
			return true
		end
	end
	return false
end

return Common
