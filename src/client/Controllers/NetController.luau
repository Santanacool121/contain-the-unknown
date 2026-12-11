--!strict
-- Client side of networking: finds the remotes the server created and wraps them.
-- The client never decides game outcomes; it only asks the server and shows results.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)
local Remotes = require(Shared.Net.Remotes)
local EventBuffer = require(Shared.Net.EventBuffer)

local log = Logger.new("NetController")

local WAIT_TIMEOUT = 30

local NetController = {
	Priority = 0, -- before other controllers
}

local folder: Instance? = nil
local buffer = EventBuffer.new(task.spawn :: any)
local connected: { [string]: boolean } = {}

local function specOf(name: string): Remotes.EventSpec
	local spec = Remotes.Events[name]
	if spec == nil then
		error(`Unknown remote "{name}". Add it to Shared/Net/Remotes first.`, 3)
	end
	return spec
end

local function getEvent(name: string): RemoteEvent?
	if folder == nil then
		folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME, WAIT_TIMEOUT)
		if folder == nil then
			log:Error(`Remotes folder did not appear within {WAIT_TIMEOUT} s`)
			return nil
		end
	end
	local event = (folder :: Instance):WaitForChild(name, WAIT_TIMEOUT)
	if event == nil or not event:IsA("RemoteEvent") then
		log:Error(`Remote "{name}" not found`)
		return nil
	end
	return event
end

-- Fire a client-to-server remote. May yield until remotes are available.
function NetController:Fire(name: string, ...: any)
	assert(specOf(name).Direction == "ClientToServer", `Remote "{name}" is not ClientToServer`)
	local event = getEvent(name)
	if event then
		event:FireServer(...)
	end
end

-- Listen to a server-to-client remote. May yield until remotes are available.
-- Messages are held until Open, so every controller that listens during start-up
-- receives them, not only the first one to connect (see Shared/Net/EventBuffer).
function NetController:On(name: string, callback: (...any) -> ())
	assert(specOf(name).Direction == "ServerToClient", `Remote "{name}" is not ServerToClient`)
	buffer:Listen(name, callback)
	if connected[name] then
		return
	end
	connected[name] = true
	local event = getEvent(name)
	if event then
		event.OnClientEvent:Connect(function(...)
			buffer:Receive(name, ...)
		end)
	end
end

-- Called once by the client entry point after every controller has started.
function NetController:Open()
	buffer:Open()
end

return NetController
