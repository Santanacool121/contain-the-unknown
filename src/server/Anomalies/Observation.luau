--!strict
-- Server-side rules for "is this player looking at that anomaly?". Pure, unit-tested.
--
-- Only the client knows where its camera points, so the client reports a look
-- direction (ObserveReport). The server never takes "I am observing X" from a
-- client: it combines the reported direction with what it can check itself:
--   * the report is recent (stale reports count as not looking)
--   * the anomaly is within range of the player's head
--   * the anomaly is within a cone around the reported direction
--   * clear line of sight (raycast in AnomalyService, not here)
-- The remaining trust gap: a client could always report the direction of a Watcher it
-- has a clear view of. That only freezes it, which a legitimate player can do by
-- turning the camera, so the advantage is negligible.

local Observation = {}

Observation.REPORT_MAX_AGE = 0.75 -- seconds a look report stays valid

export type LookReport = {
	Direction: Vector3,
	At: number,
}

function Observation.isFresh(report: LookReport?, now: number): boolean
	return report ~= nil and now - report.At <= Observation.REPORT_MAX_AGE and now >= report.At
end

-- True if `target` is within `maxRange` of `eye` and inside a cone of `maxAngle`
-- degrees around `lookDirection`.
function Observation.inView(
	eye: Vector3,
	lookDirection: Vector3,
	target: Vector3,
	maxRange: number,
	maxAngle: number
): boolean
	local offset = target - eye
	local distance = offset.Magnitude
	if distance > maxRange then
		return false
	end
	if distance < 1 then
		return true
	end
	local look = lookDirection.Magnitude
	if look < 0.5 then
		return false
	end
	local cos = offset:Dot(lookDirection) / (distance * look)
	return cos >= math.cos(math.rad(maxAngle))
end

return Observation
