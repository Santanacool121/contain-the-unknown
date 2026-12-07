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
		-- Kinds: Started, Interrupted, Success, Rejected, Disrupted.
		CaptureFeedback = {
			Direction = "ServerToClient",
		} :: EventSpec,

		-- Server sends a player their captured anomalies: ({ Capacity, Items = { { Uid, AnomalyId } } }).
		InventoryUpdate = {
			Direction = "ServerToClient",
		} :: EventSpec,
	},
}

return table.freeze(Remotes)
