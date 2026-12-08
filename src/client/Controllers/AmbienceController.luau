--!strict
-- Cosmetic: slowly pulses every red emergency light (tag EmergencyLight).
-- During a containment breach (Alarm attribute on the facility model) that
-- facility's lights strobe fast and bright instead.
-- Runs on each client only; nothing here affects the server or other players.
--
-- Breach alarm (Phase 7B): a chamber with the Alarm attribute plays the siren beep
-- pattern (Shared.Anomalies.AnomalyAudio.Alarm) when the camera is within range,
-- and while the local player's own facility is alarming a red frame flashes round
-- the screen with a BREACH label. The visual alarm never depends on audio loading
-- (with Reduce Motion it stays lit instead of flashing).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyAudio = require(Shared.Anomalies.AnomalyAudio)
local Keys = require(Shared.Keys)
local Players = game:GetService("Players")
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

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

-- Siren: one Sound per alarming chamber, re-triggered for each beep.
local ALARM = AnomalyAudio.Alarm
local sirens: { [Instance]: { Sound: Sound, Started: number, Step: number } } = {}
local alarmFrame: Frame? = nil
local audioFailed = false

local function chamberAnchor(room: Instance): BasePart?
	if room:IsA("Model") and room.PrimaryPart then
		return room.PrimaryPart
	end
	return room:FindFirstChildWhichIsA("BasePart", true)
end

local function stepSirens(now: number)
	local camera = workspace.CurrentCamera
	local origin = if camera then camera.CFrame.Position else Vector3.zero
	for _, room in CollectionService:GetTagged(Keys.Tags.ContainmentChamber) do
		local anchor = chamberAnchor(room)
		local on = room:GetAttribute(Keys.Attributes.Alarm) == true
			and anchor ~= nil
			and (anchor.Position - origin).Magnitude <= ALARM.MaxDistance
		local siren = sirens[room]
		if on and siren == nil and anchor then
			local sound = Instance.new("Sound")
			sound.Name = "BreachSiren"
			sound.SoundId = ALARM.Id
			sound.Volume = ALARM.Volume
			sound.RollOffMode = Enum.RollOffMode.InverseTapered
			sound.RollOffMaxDistance = ALARM.MaxDistance
			sound.Parent = anchor
			siren = { Sound = sound, Started = now, Step = 0 }
			sirens[room] = siren
		elseif not on and siren then
			siren.Sound:Destroy()
			sirens[room] = nil
			siren = nil
		end
		if siren then
			local into = (now - siren.Started) % ALARM.Period
			local step = math.floor(into / ALARM.Interval) + 1
			if step ~= siren.Step then
				siren.Step = step
				local pitch = ALARM.Beeps[step]
				if pitch then
					siren.Sound.PlaybackSpeed = pitch
					siren.Sound.TimePosition = 0
					siren.Sound:Play()
				end
			end
		end
	end
	for room, siren in sirens do
		if room.Parent == nil then
			siren.Sound:Destroy()
			sirens[room] = nil
		end
	end
end

local function ownFacilityAlarming(): boolean
	local userId = Players.LocalPlayer.UserId
	for _, facility in CollectionService:GetTagged(Keys.Tags.Facility) do
		if
			facility:GetAttribute(Keys.Attributes.OwnerUserId) == userId
			and facility:GetAttribute(Keys.Attributes.Alarm) == true
		then
			return true
		end
	end
	return false
end

local function ensureAlarmFrame(): Frame
	if alarmFrame then
		return alarmFrame
	end
	local frame = Instance.new("Frame")
	frame.Name = "BreachAlarm"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.ZIndex = 50
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 14
	stroke.Color = Hud.Colors.Bad
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 70)
	label.Size = UDim2.fromOffset(360, 30)
	label.BackgroundColor3 = Color3.fromRGB(60, 6, 6)
	label.BackgroundTransparency = 0.15
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "CONTAINMENT BREACH - ALARM"
	label.ZIndex = 51
	label.Parent = frame
	frame.Parent = Hud.screen()
	alarmFrame = frame
	return frame
end

local function stepScreenAlarm(now: number)
	local on = ownFacilityAlarming()
	if not on and alarmFrame == nil then
		return
	end
	local frame = ensureAlarmFrame()
	frame.Visible = on
	if on then
		local stroke = frame:FindFirstChildWhichIsA("UIStroke") :: UIStroke
		local flash = if Theme.Settings.ReduceMotion then 0.25 else 0.15 + 0.7 * (0.5 + 0.5 * math.sin(now * 8))
		stroke.Transparency = flash
		local label = frame:FindFirstChild("Label") :: TextLabel
		label.Text = if audioFailed
			then "CONTAINMENT BREACH - ALARM (AUDIO UNAVAILABLE)"
			else "CONTAINMENT BREACH - ALARM"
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
		stepSirens(t)
		stepScreenAlarm(t)
	end)

	-- Check once that the siren sound loads; the screen alarm says so if it does not.
	task.spawn(function()
		local ContentProvider = game:GetService("ContentProvider")
		local probe = Instance.new("Sound")
		probe.SoundId = ALARM.Id
		local ok = pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, status)
				if status ~= Enum.AssetFetchStatus.Success then
					audioFailed = true
				end
			end)
		end)
		if not ok then
			audioFailed = true
		end
		if audioFailed then
			warn("[CTU] Breach siren sound failed to load; the screen alarm still works")
		end
		probe:Destroy()
	end)
end

return AmbienceController
