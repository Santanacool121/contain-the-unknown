--!strict
-- Tracks who is in the server and completes the start-up handshake:
-- when a client reports ClientReady, the server replies with SessionWelcome.
-- This is the place future per-player state (data loading, facility ownership)
-- will hang off once those systems are designed.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local log = Logger.new("PlayerSession")

export type Session = {
	JoinedAt: number,
	ClientReady: boolean,
}

local PlayerSessionService = {}

local sessions: { [Player]: Session } = {}
local NetService: any

local function onPlayerAdded(player: Player)
	if sessions[player] then
		return
	end
	sessions[player] = { JoinedAt = os.clock(), ClientReady = false }
	log:Info(`{player.Name} joined ({#Players:GetPlayers()}/{Config.MAX_PLAYERS})`)
end

local function onPlayerRemoving(player: Player)
	sessions[player] = nil
	log:Info(`{player.Name} left`)
end

local function onClientReady(player: Player)
	if sessions[player] == nil and player.Parent == Players then
		onPlayerAdded(player) -- ClientReady arrived before PlayerAdded was handled
	end
	local session = sessions[player]
	if session == nil or session.ClientReady then
		return -- player already gone, or a repeat call: ignore
	end
	session.ClientReady = true
	log:Info(string.format("%s client ready after %.2f s", player.Name, os.clock() - session.JoinedAt))
	NetService:FireClient("SessionWelcome", player, { Version = Config.VERSION })
end

function PlayerSessionService:Init(registry: { [string]: any })
	NetService = registry.NetService
	assert(NetService, "PlayerSessionService needs NetService")
	NetService:Connect("ClientReady", Validate.NoArgs, onClientReady)
end

function PlayerSessionService:Start()
	-- Phase 7F: the server size comes from the experience settings (Max Players);
	-- say so loudly on a live server if it does not match the design value.
	if not RunService:IsStudio() and Players.MaxPlayers ~= Config.MAX_PLAYERS then
		log:Warn(
			`Server size is {Players.MaxPlayers}, designed for {Config.MAX_PLAYERS}: set Max Players to {Config.MAX_PLAYERS} in Game Settings`
		)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Players who joined before this service started (common in Studio).
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

-- Read-only view for other services. Returns nil for unknown players.
function PlayerSessionService:GetSession(player: Player): Session?
	local session = sessions[player]
	return if session then table.freeze(table.clone(session)) else nil
end

return PlayerSessionService
