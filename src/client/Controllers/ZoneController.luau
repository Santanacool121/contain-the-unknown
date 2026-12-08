--!strict
-- Client side of zone travel (Phase 7B). Shows the server's ZoneFeedback:
--   Denied   a red notice listing what the player still needs for the zone
--   Travel   a short fade to black while the lift moves, then the zone name
--   Removed  a notice that the player was returned to the hub
-- The server decides who may travel; this controller only displays.

local TweenService = game:GetService("TweenService")

local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local ZoneController = {}

local NetController: any
local fade: Frame? = nil

local function fadeFrame(): Frame
	if fade then
		return fade
	end
	local frame = Instance.new("Frame")
	frame.Name = "ZoneFade"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = 60
	frame.Parent = Hud.screen()
	fade = frame
	return frame
end

local function playFade()
	local frame = fadeFrame()
	if Theme.Settings.ReduceMotion then
		frame.BackgroundTransparency = 0
		task.delay(0.8, function()
			frame.BackgroundTransparency = 1
		end)
		return
	end
	TweenService:Create(frame, TweenInfo.new(0.35), { BackgroundTransparency = 0 }):Play()
	task.delay(0.8, function()
		TweenService:Create(frame, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	end)
end

local function onFeedback(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	local name = tostring(data.DisplayName or data.Zone or "zone")
	local lines = if typeof(data.Lines) == "table" then data.Lines else {}
	if kind == "Denied" then
		local text = `ACCESS DENIED - {string.upper(name)}`
		if #lines > 0 then
			text ..= "\nStill needed:\n- " .. table.concat(lines, "\n- ")
		end
		Hud.toast(text, Theme.Colors.Danger, 7)
	elseif kind == "Travel" then
		playFade()
		if data.Zone == "Hub" then
			-- Zones announce themselves on entry (AnomalyEffectsController); the hub does not.
			task.delay(0.9, function()
				Hud.toast("ARRIVING: SURFACE - CONTAINMENT HUB", Theme.Colors.Amber, 4)
			end)
		end
	elseif kind == "Removed" then
		local text = `ACCESS REVOKED - returned from {name}`
		if #lines > 0 then
			text ..= "\nStill needed:\n- " .. table.concat(lines, "\n- ")
		end
		Hud.toast(text, Theme.Colors.Danger, 7)
	end
end

function ZoneController:Init(registry: { [string]: any })
	NetController = registry.NetController
	assert(NetController, "ZoneController needs NetController")
end

function ZoneController:Start()
	NetController:On("ZoneFeedback", onFeedback)
end

return ZoneController
