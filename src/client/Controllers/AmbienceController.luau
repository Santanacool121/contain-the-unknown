--!strict
-- Cosmetic: slowly pulses every red emergency light (tag EmergencyLight).
-- During a containment breach (Alarm attribute on the facility model) that
-- facility's lights strobe fast and bright instead.
-- Runs on each client only; nothing here affects the server or other players.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)

local PULSE_SPEED = 2.2 -- radians per second
local MIN_LEVEL = 0.35 -- fraction of full brightness at the bottom of a pulse
local ALARM_SPEED = 9
local ALARM_BOOST = 2.4

local AmbienceController = {}

-- light -> its original brightness, and the facility it belongs to (if any)
local lights: { [Light]: number } = {}
local facilities: { [Light]: Instance } = {}

local function facilityOf(instance: Instance): Instance?
	local current = instance.Parent
	while current do
		if current:HasTag(Keys.Tags.Facility) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function track(instance: Instance)
	local light = instance:FindFirstChildWhichIsA("Light")
	if light then
		if lights[light] == nil then
			lights[light] = light.Brightness
			facilities[light] = facilityOf(instance)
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
			facilities[light] = nil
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
		local t = os.clock()
		local level = MIN_LEVEL + (1 - MIN_LEVEL) * (0.5 + 0.5 * math.sin(t * PULSE_SPEED))
		local alarmLevel = ALARM_BOOST * (0.15 + 0.85 * math.max(0, math.sin(t * ALARM_SPEED)))
		for light, base in lights do
			local facility = facilities[light]
			local alarm = facility ~= nil and facility:GetAttribute(Keys.Attributes.Alarm) == true
			light.Brightness = base * (if alarm then alarmLevel else level)
		end
	end)
end

return AmbienceController
