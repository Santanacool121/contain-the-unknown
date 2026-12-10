--!strict
-- Shapes of telegraphed anomaly attacks (Phase 7C), shared by the server (who is
-- hit) and the client (where to draw the warning, and whether to shove your own
-- character). Pure: no engine calls beyond Vector3 maths.
--
--   Circle: everyone within Radius (flat distance) of Center.
--   Lanes:  straight bands Width studs wide and Length studs long that start at
--           Center and run along each angle in Angles (radians, 0 = +X, turning
--           towards +Z). The Unknown's "fold lines".
--
-- Every attack is announced for its whole wind-up before it lands. Tests check that
-- walking at the default speed always gets a player out of the shape in time
-- (AttackShapes.escapeDistance).

export type Shape = "Circle" | "Lanes"

export type Attack = {
	Shape: Shape,
	Center: Vector3,
	Radius: number?, -- Circle
	Angles: { number }?, -- Lanes
	Width: number?, -- Lanes
	Length: number?, -- Lanes
}

local AttackShapes = {}

AttackShapes.WALK_SPEED = 16 -- Roblox default walk speed, studs per second

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function AttackShapes.laneDirection(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- Is `point` inside the attack?
function AttackShapes.contains(attack: Attack, point: Vector3): boolean
	local d = flat(point - attack.Center)
	if attack.Shape == "Lanes" then
		local half = (attack.Width or 0) / 2
		local length = attack.Length or 0
		for _, angle in attack.Angles or {} do
			local dir = AttackShapes.laneDirection(angle)
			local along = d:Dot(dir)
			local side = math.abs(d.X * dir.Z - d.Z * dir.X)
			if along >= -half and along <= length and side <= half then
				return true
			end
		end
		return false
	end
	return d.Magnitude <= (attack.Radius or 0)
end

-- The furthest anyone standing inside the attack must walk to get out of it
-- (worst case over the whole shape). For lanes that is sideways out of the band,
-- or out of the crossing at the centre where lanes overlap.
function AttackShapes.escapeDistance(attack: Attack): number
	if attack.Shape == "Lanes" then
		return attack.Width or 0
	end
	return attack.Radius or 0
end

-- Angles travel as one attribute: "0.000,2.094,4.189".
function AttackShapes.encodeAngles(angles: { number }): string
	local parts = {}
	for _, a in angles do
		table.insert(parts, string.format("%.3f", a))
	end
	return table.concat(parts, ",")
end

function AttackShapes.decodeAngles(text: any): { number }
	local out = {}
	if typeof(text) ~= "string" then
		return out
	end
	for piece in string.gmatch(text, "[^,]+") do
		local n = tonumber(piece)
		if n then
			table.insert(out, n)
		end
	end
	return out
end

return AttackShapes
