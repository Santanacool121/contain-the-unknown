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
		-- Anomaly model: true while it is an escaped (breached) contained anomaly.
		Escaped = "Escaped",
		-- Anomaly model: true while a Mimic wears its disguise (scanners show it as staff).
		Disguised = "Disguised",
		-- Echo signal (Phase 7B): bumped when the Echo throws its voice from this model
		-- (clients play a call there); FalseSignal is set when a false signal is exposed.
		EchoCall = "EchoCall",
		FalseSignal = "FalseSignal",
		-- Colossus slam (Phase 7B): where it will land (Vector3, ground level), how wide
		-- and how long the wind-up lasts are set before SlamWarn is bumped; SlamCount
		-- is bumped when it lands. Clients draw the warning ring and the shockwave.
		SlamCenter = "SlamCenter",
		SlamRadius = "SlamRadius",
		SlamWindup = "SlamWindup",
		SlamWarn = "SlamWarn",
		SlamCount = "SlamCount",
		-- Phase 7C: the attack's name and shape for the same wind-up/strike pair
		-- (Shared/Anomalies/AttackShapes). AttackLanes is "" for a circle.
		AttackKind = "AttackKind",
		AttackLanes = "AttackLanes",
		AttackLaneWidth = "AttackLaneWidth",
		AttackLaneLength = "AttackLaneLength",
		-- Eclipse blackouts: radius and duration are set before the counters move.
		-- BlackoutWarn: the corona dims (a blackout is coming); BlackoutCount: lights out.
		BlackoutRadius = "BlackoutRadius",
		BlackoutDuration = "BlackoutDuration",
		BlackoutWarn = "BlackoutWarn",
		BlackoutCount = "BlackoutCount",
		-- Crystal growth part: uid of the Shard that grew it (scenery, never collectable).
		GrownBy = "GrownBy",

		-- Containment chamber room model (written by ContainmentService about once a second):
		ChamberSlot = "ChamberSlot", -- "A" / "B"
		ChamberState = "ChamberState", -- "Empty" / "Contained" / "Breached"
		ChamberAnomalyId = "ChamberAnomalyId", -- "" when empty
		ChamberUid = "ChamberUid",
		Stability = "Stability", -- 0-100, whole number
		StabilityStatus = "StabilityStatus", -- Secure / Stable / Warning / Critical / Breach / Empty
		ChamberNeed = "ChamberNeed", -- "" or the need name (Feeding / Surveillance / Power)
		NeedActive = "NeedActive", -- true while maintenance is overdue
		SecurityStatus = "SecurityStatus", -- "Nominal" / "Camera fault"
		PowerStatus = "PowerStatus", -- "Online" / "Fluctuating"
		Alarm = "Alarm", -- true during a breach: emergency lights and siren
		-- Chamber device part: which device it is (TransferTerminal, FeedingHatch, ...).
		ChamberDevice = "ChamberDevice",
		-- Phase 7D, on ReplicatedStorage: true during a Containment Crisis, when anyone
		-- may maintain anyone's chambers (clients then show those prompts to everyone).
		CrisisAssist = "CrisisAssist",
		-- Phase 7D, on ReplicatedStorage: id of the world event in its Active phase ("" when none).
		WorldEvent = "WorldEvent",
		-- Containment chamber room: research income it earns now, credits per minute.
		IncomeRate = "IncomeRate",
		IncomeMultiplier = "IncomeMultiplier", -- Phase 7E: duplicate research factor (1, 0.5, 0.25...)
		-- Room model built by an upgrade (expansion chamber).
		Expansion = "Expansion",
		-- Facility model: comma-separated ids of the facility upgrades its owner bought.
		Upgrades = "Upgrades",
		-- Terminal part: "Shop" (equipment area) or "Research" (research station).
		Terminal = "Terminal",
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
		-- Containment chamber room models, and the prompts on their devices.
		ContainmentChamber = "ContainmentChamber",
		ChamberPrompt = "ChamberPrompt",
		-- Shop / research terminal parts (opened with a local prompt on the owner's facility).
		Terminal = "Terminal",
		-- Visible parts added by an upgrade (removed when the facility is rebuilt).
		UpgradeVisual = "UpgradeVisual",
	}),
}

return table.freeze(Keys)
