--!strict
-- Server entry point. Loads every module in Services and runs Init then Start.
-- Gameplay code lives in services, not here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Loader = require(Shared.Loader)
local Logger = require(Shared.Logger)

local log = Logger.new("Boot")

log:Info(`{Config.GAME_NAME} v{Config.VERSION} starting`)

local _, ok = Loader.Run(script:WaitForChild("Services"), "Services")

-- Clients can wait for this before relying on the server.
ReplicatedStorage:SetAttribute("ServerReady", true)

if ok then
	log:Info("Server ready")
else
	log:Error("Server started with errors; check the output above")
end
