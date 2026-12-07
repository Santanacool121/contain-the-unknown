--!strict
-- Client half of the start-up handshake: tells the server this client is ready
-- and waits for SessionWelcome. Exposes the welcome info to other controllers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Logger = require(Shared.Logger)

local log = Logger.new("Session")

local SessionController = {}

local NetController: any
local welcomed = false

function SessionController:Init(registry: { [string]: any })
	NetController = registry.NetController
	assert(NetController, "SessionController needs NetController")
end

function SessionController:Start()
	NetController:On("SessionWelcome", function(info: any)
		if welcomed then
			return
		end
		welcomed = true
		local serverVersion = if typeof(info) == "table" then info.Version else nil
		log:Info(`Connected to server v{serverVersion}`)
		if serverVersion ~= Config.VERSION then
			log:Warn(`Version mismatch: client v{Config.VERSION}, server v{serverVersion}`)
		end
	end)

	NetController:Fire("ClientReady")
end

function SessionController:IsWelcomed(): boolean
	return welcomed
end

return SessionController
