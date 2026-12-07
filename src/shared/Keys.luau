--!strict
-- Names of attributes and CollectionService tags used by both server and client.
-- Use these constants instead of string literals so a typo is a nil error, not a silent bug.
--
-- Attributes on Players and facility models are written by the server only.
-- Clients may read them for display, but the server never trusts a value a client sets.

local Keys = {
	Attributes = table.freeze({
		-- Player: id of the facility the server assigned (0 = none available).
		FacilityId = "FacilityId",
		-- Facility model: its plot id, and current owner (0 / "" when vacant).
		PlotId = "PlotId",
		OwnerUserId = "OwnerUserId",
		OwnerName = "OwnerName",
		-- Room model: the room's type from the facility layout (e.g. "Containment").
		RoomType = "RoomType",
		-- Exploration gate marker: true while the zone is not open.
		Sealed = "Sealed",
		-- Security door slot: its id within the facility, and whether it is locked.
		DoorId = "DoorId",
		Locked = "Locked",
		-- Anomaly model: definition id (e.g. "CTU-001"), unique instance id, current state,
		-- UserId of the player capturing it (0 = nobody), and a counter bumped on each
		-- disruption pulse (clients play the effect when it changes).
		AnomalyId = "AnomalyId",
		AnomalyUid = "AnomalyUid",
		AnomalyState = "AnomalyState",
		CapturingUserId = "CapturingUserId",
		PulseCount = "PulseCount",
		-- Exploration zone: name of the zone a marker or region belongs to.
		Zone = "Zone",
	}),

	Tags = table.freeze({
		Facility = "Facility",
		EmergencyLight = "EmergencyLight",
		ExpansionSlot = "ExpansionSlot",
		ExplorationEntrance = "ExplorationEntrance",
		SecurityDoor = "SecurityDoor",
		Anomaly = "Anomaly",
		ContainmentScanner = "ContainmentScanner",
		FlickerLight = "FlickerLight",
	}),
}

return table.freeze(Keys)
