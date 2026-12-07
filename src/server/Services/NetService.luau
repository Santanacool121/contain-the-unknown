--!strict
-- Creates every remote listed in Shared/Net/Remotes and is the only way server
-- code should listen to clients. Each client call goes through, in order:
--   1. rate limit (per player, per remote)
--   2. argument validation (the validator passed to Connect)
--   3. the handler, run protected so one bad call cannot break the remote
-- Calls that fail 1 or 2 are dropped and logged (logging is itself throttled).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)
local Remotes = require(Shared.Net.Remotes)
local Validate = require(Shared.Net.Validate)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)

type ArgsValidator = Validate.ArgsValidator
type Handler = (player: Player, ...any) -> ()

local log = Logger.new("NetService")

-- Limit how often rejections are written to the log, so spam cannot flood it.
local rejectLogLimiter = RateLimiter.new(5, 10)

local NetService = {
	Priority = 0, -- before every other service, so remotes exist when they register
}

local folder: Folder
local events: { [string]: RemoteEvent } = {}
local limiters: { [string]: RateLimiter.RateLimiter } = {}
local connected: { [string]: boolean } = {}

local function logRejection(player: Player, name: string, reason: string)
	if rejectLogLimiter:Allow(player, "reject") then
		log:Warn(`Rejected {name} from {player.Name} ({player.UserId}): {reason}`)
	end
end

local function getEvent(name: string): RemoteEvent
	local event = events[name]
	if event == nil then
		error(`Unknown remote "{name}". Add it to Shared/Net/Remotes first.`, 3)
	end
	return event
end

function NetService:Init()
	local existing = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	folder = Instance.new("Folder")
	folder.Name = Remotes.FOLDER_NAME

	for name, spec in Remotes.Events do
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		events[name] = event

		if spec.Direction == "ClientToServer" then
			local limit = spec.RateLimit
			if limit then
				limiters[name] = RateLimiter.new(limit.Max, limit.Window)
			end
		else
			-- Clients can fire any RemoteEvent. Server-to-client remotes have no
			-- valid client use, so drop such calls (and log, throttled).
			event.OnServerEvent:Connect(function(player: Player)
				logRejection(player, name, "client fired a server-to-client remote")
			end)
		end
	end

	-- Parent last so clients see the complete set at once.
	folder.Parent = ReplicatedStorage
end

function NetService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		for _, limiter in limiters do
			limiter:Clear(player)
		end
		rejectLogLimiter:Clear(player)
	end)

	-- Warn about client-to-server remotes nobody handles; their calls would queue up.
	task.defer(function()
		for name, spec in Remotes.Events do
			if spec.Direction == "ClientToServer" and not connected[name] then
				log:Warn(`ClientToServer remote "{name}" has no handler`)
			end
		end
	end)
end

-- Handle a client-to-server remote. `validator` checks the arguments (see
-- Shared/Net/Validate); the handler only runs when it returns true.
-- Each remote has exactly one handler.
function NetService:Connect(name: string, validator: ArgsValidator, handler: Handler)
	local event = getEvent(name)
	local spec = Remotes.Events[name]
	assert(spec.Direction == "ClientToServer", `Remote "{name}" is not ClientToServer`)
	assert(not connected[name], `Remote "{name}" already has a handler`)
	assert(typeof(validator) == "function", "NetService:Connect needs a validator")
	connected[name] = true

	local limiter = limiters[name]

	event.OnServerEvent:Connect(function(player: Player, ...: any)
		if limiter and not limiter:Allow(player, name) then
			logRejection(player, name, "rate limit")
			return
		end

		local validOk, valid, reason = pcall(validator, ...)
		if not validOk then
			logRejection(player, name, `validator error: {valid}`)
			return
		end
		if not valid then
			logRejection(player, name, reason or "invalid arguments")
			return
		end

		local success, err = xpcall(handler, debug.traceback, player, ...)
		if not success then
			log:Error(`Handler for {name} failed (player {player.UserId}): {err}`)
		end
	end)
end

function NetService:FireClient(name: string, player: Player, ...: any)
	getEvent(name):FireClient(player, ...)
end

function NetService:FireAllClients(name: string, ...: any)
	getEvent(name):FireAllClients(...)
end

return NetService
