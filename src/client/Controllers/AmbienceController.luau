--!strict
-- Cosmetic: slowly pulses every red emergency light (tag EmergencyLight).
-- Runs on each client only; nothing here affects the server or other players.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)

local PULSE_SPEED = 2.2 -- radians per second
local MIN_LEVEL = 0.35 -- fraction of full brightness at the bottom of a pulse

local AmbienceController = {}

-- light -> its original brightness
local lights: { [Light]: number } = {}

local function track(instance: Instance)
	local light = instance:FindFirstChildWhichIsA("Light")
	if light then
		if lights[light] == nil then
			lights[light] = light.Brightness
		end
	else
		-- With streaming, the part can arrive before its light.
		local connection: RBXScriptConnection
		connection = instance.ChildAdded:Connect(function(child: Instance)
			if child:IsA("Light") then
				connection:Disconnect()
				track(instance)
			end
		end)
	end
end

local function untrack(instance: Instance)
	for light in lights do
		if light.Parent == instance or light.Parent == nil then
			lights[light] = nil
		end
	end
end

function AmbienceController:Start()
	local tag = Keys.Tags.EmergencyLight
	for _, instance in CollectionService:GetTagged(tag) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(track)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(untrack)

	RunService.Heartbeat:Connect(function()
		local level = MIN_LEVEL + (1 - MIN_LEVEL) * (0.5 + 0.5 * math.sin(os.clock() * PULSE_SPEED))
		for light, base in lights do
			light.Brightness = base * level
		end
	end)
end

return AmbienceController
