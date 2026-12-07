--!strict
-- Small prefixed logger so output from every module is easy to find and filter.
-- Usage: local log = Logger.new("NetService"); log:Info("ready")

local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)

local SIDE = if RunService:IsServer() then "Server" else "Client"

local Logger = {}
Logger.__index = Logger

export type Logger = typeof(setmetatable({} :: { _prefix: string }, Logger))

function Logger.new(name: string): Logger
	return setmetatable({ _prefix = string.format("[CTU][%s][%s]", SIDE, name) }, Logger)
end

function Logger.Debug(self: Logger, ...: any)
	if Config.DEBUG then
		print(self._prefix, ...)
	end
end

function Logger.Info(self: Logger, ...: any)
	print(self._prefix, ...)
end

function Logger.Warn(self: Logger, ...: any)
	warn(self._prefix, ...)
end

-- Reports an error without throwing, so one failing module cannot stop the rest.
function Logger.Error(self: Logger, ...: any)
	warn(self._prefix, "ERROR:", ...)
end

return Logger
