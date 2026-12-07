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
	}),

	Tags = table.freeze({
		Facility = "Facility",
		EmergencyLight = "EmergencyLight",
		ExpansionSlot = "ExpansionSlot",
		ExplorationEntrance = "ExplorationEntrance",
		SecurityDoor = "SecurityDoor",
	}),
}

return table.freeze(Keys)
