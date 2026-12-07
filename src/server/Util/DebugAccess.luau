--!strict
-- The single gate for every testing aid (debug hooks, test commands). Testing aids
-- exist only in Roblox Studio with Config.DEBUG on; a published server never creates
-- them. They live in ServerStorage (never replicated) and have no remote, so clients
-- cannot reach them even in Studio.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local DebugAccess = {}

-- Pure rule (unit-tested): testing aids need both Studio and the debug flag.
function DebugAccess.allowed(isStudio: boolean, debugFlag: boolean): boolean
	return isStudio == true and debugFlag == true
end

-- True only in a Studio session with Config.DEBUG on.
function DebugAccess.enabled(): boolean
	return DebugAccess.allowed(RunService:IsStudio(), Config.DEBUG)
end

return DebugAccess
