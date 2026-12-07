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
	},
}

return table.freeze(Remotes)
