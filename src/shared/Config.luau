--!strict
-- Game-wide constants shared by server and client.
-- Nothing secret belongs here: every client can read ReplicatedStorage.

local RunService = game:GetService("RunService")

local Config = {
	GAME_NAME = "Contain the Unknown",
	VERSION = "0.1.0",

	-- Target server size for the first milestones. The real limit is set in
	-- Roblox's experience settings (Places > Server Fill); this value is for
	-- code that needs to know the design target.
	MAX_PLAYERS = 8,

	-- Verbose logging in Studio only.
	DEBUG = RunService:IsStudio(),
}

return table.freeze(Config)
