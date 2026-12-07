--!strict
-- Cheap obstacle avoidance for anomalies (pure; the caller supplies the probe).
--
-- Called once per AI decision (0.2-0.3 s), never per frame. If the straight line
-- towards the target is blocked within LookAhead studs, it tries a fan of turned
-- directions and returns a nearby waypoint on the first clear one. The side that
-- worked last is tried first, so an anomaly walks around an obstacle instead of
-- dithering left and right. Worst case: 1 + #ANGLES probes per decision.

local Steering = {}

Steering.LookAhead = 10 -- studs probed ahead of the anomaly
Steering.ANGLES = { 30, 60, 90, 130 } -- degrees, tried on the preferred side first

-- probe(origin, displacement) -> true when something blocks that path.
export type Probe = (origin: Vector3, displacement: Vector3) -> boolean
export type Memory = { SteerSide: number? }

local function rotateY(v: Vector3, degrees: number): Vector3
	local a = math.rad(degrees)
	local c, s = math.cos(a), math.sin(a)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

-- Returns the point to move towards (the target itself when the way is clear,
-- a detour waypoint, or `from` when boxed in) and whether it detoured.
function Steering.steer(
	from: Vector3,
	target: Vector3,
	probe: Probe,
	memory: Memory,
	lookAhead: number?
): (Vector3, boolean)
	local flat = Vector3.new(target.X - from.X, 0, target.Z - from.Z)
	local distance = flat.Magnitude
	if distance < 1 then
		return target, false
	end
	local reach = math.min(lookAhead or Steering.LookAhead, distance)
	local dir = flat / distance
	if not probe(from, dir * reach) then
		return target, false
	end
	local first = memory.SteerSide or 1
	for _, angle in Steering.ANGLES do
		for _, side in { first, -first } do
			local turned = rotateY(dir, angle * side)
			if not probe(from, turned * reach) then
				memory.SteerSide = side
				local waypoint = from + turned * reach
				return Vector3.new(waypoint.X, target.Y, waypoint.Z), true
			end
		end
	end
	return Vector3.new(from.X, target.Y, from.Z), true
end

return Steering
