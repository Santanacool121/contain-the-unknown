--!strict
-- The single list of every network remote in the game.
-- The server creates these at start-up (NetService); clients only look them up.
-- To add a remote: add it here, then register its server handler with a validator.
--
-- Direction:
--   "ClientToServer" - clients fire it, the server must validate every call.
--   "ServerToClient" - only the server fires it; client calls are ignored and logged.
--
-- RateLimit (ClientToServer only): at most `Max` calls per `Window` seconds per player.

export type Direction = "ClientToServer" | "ServerToClient"

export type EventSpec = {
	Direction: Direction,
	RateLimit: { Max: number, Window: number }?,
}

local Remotes = {
	FOLDER_NAME = "Remotes",

	Events = {
		-- Client tells the server it has finished starting up. No arguments.
		ClientReady = {
			Direction = "ClientToServer",
			RateLimit = { Max = 3, Window = 10 },
		} :: EventSpec,

		-- Server replies to ClientReady with session info: { Version: string }.
		SessionWelcome = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Client asks to start capturing an anomaly: (anomalyUid: string).
		-- The server checks equipment, cooldown, range, line of sight, locks and capacity.
		CaptureStart = {
			Direction = "ClientToServer",
			RateLimit = { Max = 6, Window = 3 },
		} :: EventSpec,

		-- Client released the capture button. No arguments.
		CaptureStop = {
			Direction = "ClientToServer",
			RateLimit = { Max = 10, Window = 3 },
		} :: EventSpec,

		-- Client reports its camera look direction (unit Vector3) while in an exploration
		-- zone, so the server can tell which anomalies a player is looking at. The server
		-- only accepts it together with its own range and line-of-sight checks.
		ObserveReport = {
			Direction = "ClientToServer",
			RateLimit = { Max = 14, Window = 2 },
		} :: EventSpec,

		-- Server tells one player about their capture: (kind: string, data: table).
		-- Kinds: Started, Interrupted, Success, Rejected, Disrupted, Archived, ArchiveRefused.
		CaptureFeedback = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Server sends a player their captured anomalies: ({ Capacity, Items = { { Uid, AnomalyId } } }).
		InventoryUpdate = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Phase 7E: Transfer to the Archive: (anomalyUid: string, anomalyId: string).
		-- Permanently removes one captured anomaly from the sender's inventory, after
		-- the client's confirmation dialog. The id must match the held specimen (the
		-- confirmation named it), the sender must be at their own facility, and nothing
		-- is paid. Replies with CaptureFeedback "Archived" or "ArchiveRefused".
		ArchiveSpecimen = {
			Direction = "ClientToServer",
			RateLimit = { Max = 4, Window = 5 },
		} :: EventSpec,

		-- Server asks the owner which captured anomaly to put in a chamber, after they used
		-- its transfer terminal: ({ FacilityId, Slot, Items = { { Uid, AnomalyId } } }).
		ContainmentChoose = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Owner picked one: (facilityId: number, slot: "A" | "B", anomalyUid: string).
		-- The server re-checks ownership, distance, inventory and that the chamber is empty.
		ContainmentStore = {
			Direction = "ClientToServer",
			RateLimit = { Max = 6, Window = 5 },
		} :: EventSpec,

		-- Server sends a facility owner the state of both chambers whenever it changes
		-- (at most once a second): ({ FacilityId, Chambers = { { Slot, State, AnomalyId,
		-- Stability, Status, Need, NeedActive, Security, Power } } }). Read by the dashboard.
		ContainmentDashboard = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Containment and breach messages for one player: (kind: string, data: table).
		-- Kinds: Stored, Retrieved, Maintained, Refused, Need, Status, Breach, Recaptured,
		-- BreachEnded, Hurt.
		ContainmentAlert = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Phase 5 economy and research.
		-- Buy an upgrade: (upgradeId: string). Price, funds, ownership and location are
		-- checked on the server; the client never sends amounts.
		PurchaseUpgrade = {
			Direction = "ClientToServer",
			RateLimit = { Max = 4, Window = 3 },
		} :: EventSpec,

		-- The scanner sees an anomaly: (anomalyUid: string). The server checks range and
		-- line of sight before recording a discovery.
		ScanDiscover = {
			Direction = "ClientToServer",
			RateLimit = { Max = 10, Window = 5 },
		} :: EventSpec,

		-- The player's economy state: { Balance, Earned, IncomePerMinute, Owned, Research }.
		EconomyUpdate = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Economy messages: (kind: string, data: table).
		-- Kinds: Purchased, Refused, ContractComplete, RankUp, Discovered.
		EconomyFeedback = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Phase 6: saved data. The player's profile state:
		-- (status: "Loading" | "Loaded" | "Retrying" | "Failed", data: { Message, Settings? }).
		ProfileStatus = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- The player asks to try loading their profile again after "Failed". No arguments.
		ProfileRetry = {
			Direction = "ClientToServer",
			RateLimit = { Max = 2, Window = 10 },
		} :: EventSpec,

		-- Change one player setting: (key: string, value: boolean | number), validated
		-- against ProfileSchema.SettingsSpec.
		UpdateSetting = {
			Direction = "ClientToServer",
			RateLimit = { Max = 10, Window = 5 },
		} :: EventSpec,

		-- Tutorial state: ({ Active, Step, Count, Title, Text, Done }).
		TutorialUpdate = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Tutorial input: (action: "Skip" | "OpenedShop" | "Restart").
		TutorialAction = {
			Direction = "ClientToServer",
			RateLimit = { Max = 6, Window = 5 },
		} :: EventSpec,

		-- Phase 7B: zone lift messages: (kind: string, data: table).
		-- Kinds: Denied { Zone, DisplayName, Lines }, Travel { Zone, DisplayName },
		-- Removed { Zone, DisplayName, Lines }.
		ZoneFeedback = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Phase 7D: world events: (kind: string, data: table).
		-- Kinds: State { Id, Name, Description, Color, Phase, StartsAt, EndsAt, Zone,
		-- ZoneName, Objectives = { { Label, Progress, Target } }, Score, MinScore }
		-- (times are workspace:GetServerTimeNow() values), Clear {}, Announce { Text, Color },
		-- Result { Name, Outcome, Credits, Xp, Score, Color }.
		WorldEvent = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Phase 7F: the player wants to sprint or stop: (wants: boolean). The server
		-- decides whether a sprint happens and owns the stamina (SprintService).
		SetSprint = {
			Direction = "ClientToServer",
			RateLimit = { Max = 16, Window = 2 },
		} :: EventSpec,
	},
}

return table.freeze(Remotes)
