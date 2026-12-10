--!strict
-- Phase 7D: client side of world events. Shows the server's WorldEvent messages:
--   State     the event card (right side): name, countdown, objectives, your score
--   Clear     hides the card
--   Announce  a coloured notice (warnings, start, end)
--   Result    what you earned, or why you earned nothing
-- During a Critical Power Failure the screen dims a little (instant with Reduce
-- Motion). The server decides everything; this only displays.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local C = Theme.Colors

local EventController = {}

local NetController: any
local card: Frame? = nil
local title: TextLabel? = nil
local timer: TextLabel? = nil
local body: TextLabel? = nil
local state: { [string]: any }? = nil

local function colorOf(name: any): Color3
	local value = if typeof(name) == "string" then (C :: any)[name] else nil
	return if typeof(value) == "Color3" then value else C.Amber
end

local function build()
	if card then
		return
	end
	local screen = Hud.screen()
	-- Stacked under the HUD's status column (top right) so it never covers it; on its
	-- own below the Roblox buttons if that column is missing.
	local column = screen:FindFirstChild("Status") or screen:WaitForChild("Status", 5)
	local frame: Frame
	if column then
		frame = Hud.panel(column, "WorldEvent", UDim2.fromScale(1, 0), UDim2.new())
		frame.LayoutOrder = 50
	else
		frame = Hud.panel(screen, "WorldEvent", UDim2.fromOffset(268, 0), UDim2.new(1, -12, 0, 60), Vector2.new(1, 0))
		Hud.scaled(frame)
	end
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Visible = false
	-- The text lives in its own container: a list layout directly on the panel would
	-- also stack the panel's full-height Stripe and push the text out of view.
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = content
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = content

	local t = Hud.label(content, "Title", "", 15, UDim2.new(), UDim2.new(1, 0, 0, 18))
	t.Font = Theme.Fonts.Strong
	t.LayoutOrder = 1
	local clock = Hud.label(content, "Timer", "", 13, UDim2.new(), UDim2.new(1, 0, 0, 16))
	clock.Font = Theme.Fonts.Mono
	clock.TextColor3 = C.Dim
	clock.LayoutOrder = 2
	local text = Hud.label(content, "Body", "", 13, UDim2.new(), UDim2.fromScale(1, 0))
	text.AutomaticSize = Enum.AutomaticSize.Y
	text.TextWrapped = true
	text.TextTruncate = Enum.TextTruncate.None
	text.LayoutOrder = 3

	card, title, timer, body = frame, t, clock, text
end

local function clockText(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function render()
	build()
	local frame, t, clock, text = card :: Frame, title :: TextLabel, timer :: TextLabel, body :: TextLabel
	local s = state
	if s == nil then
		frame.Visible = false
		return
	end
	frame.Visible = true
	local color = colorOf(s.Color)
	t.Text = string.upper(tostring(s.Name or "World event"))
	t.TextColor3 = color
	local stripe = frame:FindFirstChild("Stripe")
	if stripe and stripe:IsA("Frame") then
		stripe.BackgroundColor3 = color
	end
	local now = workspace:GetServerTimeNow()
	if s.Phase == "Warning" then
		clock.Text = "STARTS IN " .. clockText((tonumber(s.StartsAt) or now) - now)
	else
		clock.Text = clockText((tonumber(s.EndsAt) or now) - now) .. " REMAINING"
	end
	local lines = {}
	if s.ZoneName then
		table.insert(lines, `Location: {s.ZoneName}`)
	end
	if typeof(s.Objectives) == "table" then
		for _, o in s.Objectives do
			if typeof(o) == "table" then
				local mark = if (tonumber(o.Progress) or 0) >= (tonumber(o.Target) or 1) then "[x]" else "[ ]"
				table.insert(lines, `{mark} {o.Label}  {o.Progress}/{o.Target}`)
			end
		end
	end
	if s.Phase == "Active" then
		local score, min = tonumber(s.Score) or 0, tonumber(s.MinScore) or 1
		table.insert(
			lines,
			if score >= min
				then `Your contribution: {score} (reward earned)`
				else `Your contribution: {score} (need {min} for a reward)`
		)
	else
		table.insert(lines, tostring(s.Description or ""))
	end
	text.Text = table.concat(lines, "\n")
end

-- Power failure dimming (presentation only).
local dimmer: ColorCorrectionEffect? = nil
local function setDim(on: boolean)
	if dimmer == nil then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "CTU_EventDim"
		cc.Parent = Lighting
		dimmer = cc
	end
	local cc = dimmer :: ColorCorrectionEffect
	local goal = if on then { Brightness = -0.12, Saturation = -0.35 } else { Brightness = 0, Saturation = 0 }
	if Theme.Settings.ReduceMotion then
		cc.Brightness, cc.Saturation = goal.Brightness, goal.Saturation
	else
		TweenService:Create(cc, TweenInfo.new(1.2), goal):Play()
	end
end

local function onWorldEvent(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	if kind == "State" then
		state = data
		render()
	elseif kind == "Clear" then
		state = nil
		render()
	elseif kind == "Announce" then
		Hud.toast(tostring(data.Text or ""), colorOf(data.Color), 7)
	elseif kind == "Result" then
		local credits, xp = tonumber(data.Credits) or 0, tonumber(data.Xp) or 0
		local name = tostring(data.Name or "Event")
		if credits > 0 or xp > 0 then
			Hud.toast(`{name}: +{credits} CR, +{xp} XP (contribution {data.Score})`, C.Good, 7)
		elseif data.Outcome == "Failed" then
			Hud.toast(`{name} failed: no reward this time.`, C.Dim, 6)
		else
			Hud.toast(`{name}: contribute at least {data.MinScore or 1} to earn a reward.`, C.Dim, 6)
		end
	end
end

function EventController:Init(registry: { [string]: any })
	NetController = registry.NetController
	assert(NetController, "EventController needs NetController")
end

function EventController:Start()
	NetController:On("WorldEvent", onWorldEvent)
	local function onActive()
		setDim(ReplicatedStorage:GetAttribute(Keys.Attributes.WorldEvent) == "PowerFailure")
	end
	ReplicatedStorage:GetAttributeChangedSignal(Keys.Attributes.WorldEvent):Connect(onActive)
	onActive()
	-- The countdown ticks locally between server updates.
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulated += dt
		if accumulated >= 0.5 and state ~= nil then
			accumulated = 0
			render()
		end
	end)
end

return EventController
