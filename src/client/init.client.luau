--!strict
-- Client entry point. Loads every module in Controllers and runs Init then Start.
-- Client code handles input, UI and presentation only; the server owns game state.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Loader = require(Shared.Loader)
local Logger = require(Shared.Logger)

local log = Logger.new("Boot")

log:Info(`{Config.GAME_NAME} v{Config.VERSION} client starting`)

local _, ok = Loader.Run(script:WaitForChild("Controllers"), "Controllers")

if ok then
	log:Info("Client ready")
else
	log:Error("Client started with errors; check the output above")
end
