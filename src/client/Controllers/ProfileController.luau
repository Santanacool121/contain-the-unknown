--!strict
-- Saved-profile state on the client (Phase 6).
--
--   * Loading overlay: shown while the server loads the player's profile. If loading
--     fails it explains why and offers RETRY (ProfileRetry; the server tries again
--     safely, never replacing saved data) or LEAVE (disconnects). Nothing in the
--     game is saved or opened for the player until the profile has loaded.
--   * Settings window: Reduce motion, Show hints, HUD scale and Restart tutorial.
--     Each change is sent as UpdateSetting(key, value); the server validates it, saves
--     it with the profile and echoes the clean settings back (ProfileStatus).

local Players = game:GetService("Players")

local Components = require(script.Parent.Parent.Ui.Components)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local ProfileController = {}

local player = Players.LocalPlayer
local NetController: any

local C = Theme.Colors
local S = Theme.Space
local make = Components.make
local setIf = Components.setIf

local overlay: Frame
local overlayTitle: TextLabel
local overlayText: TextLabel
local retry: Components.Button
local leave: Components.Button
local settingsWindow: Components.Window
local settingsUi: { [string]: any } = {}
local status = "Loading"

---------------------------------------------------------------------------
-- Overlay
---------------------------------------------------------------------------

local function buildOverlay(screen: ScreenGui)
	overlay = make("Frame", {
		Name = "ProfileOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Backdrop,
		BackgroundTransparency = 0.25,
		ZIndex = 30,
		Active = true, -- swallow clicks behind it
		Parent = screen,
	})
	local box: Frame = make("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.9, 0, 0, 200),
		BackgroundColor3 = C.Surface,
		BorderSizePixel = 0,
		ZIndex = 31,
		Parent = overlay,
	})
	make("UISizeConstraint", { MaxSize = Vector2.new(460, 220), Parent = box })
	Components.corner(box)
	Components.stroke(box, C.Edge)
	Components.padding(box, S.L)
	overlayTitle = Components.label(box, {
		Text = "FACILITY RECORDS",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Title,
		Color = C.Amber,
		Size = UDim2.new(1, 0, 0, 24),
	})
	overlayText = Components.label(box, {
		Text = "Loading your facility records...",
		Wrap = true,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 1, -34 - Theme.TouchTarget - S.M),
	})
	leave = Components.button(box, {
		Text = "LEAVE GAME",
		Variant = "Ghost",
		Size = UDim2.new(0.5, -S.S / 2, 0, Theme.TouchTarget),
		Position = UDim2.new(0, 0, 1, -Theme.TouchTarget),
	})
	retry = Components.button(box, {
		Text = "RETRY",
		Variant = "Primary",
		Size = UDim2.new(0.5, -S.S / 2, 0, Theme.TouchTarget),
		Position = UDim2.new(0.5, S.S / 2, 1, -Theme.TouchTarget),
	})
	for _, d in box:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = 32
		end
	end
	retry.Activated:Connect(function()
		if status == "Failed" then
			NetController:Fire("ProfileRetry")
			overlayText.Text = "Retrying..."
			retry:SetEnabled(false)
		end
	end)
	leave.Activated:Connect(function()
		player:Kick("You left the game. Your saved progress was not changed.")
	end)
end

local function showStatus(newStatus: string, message: string)
	status = newStatus
	if newStatus == "Loaded" then
		overlay.Visible = false
		return
	end
	overlay.Visible = true
	local failed = newStatus == "Failed"
	overlayTitle.Text = if failed then "RECORDS UNAVAILABLE" else "FACILITY RECORDS"
	overlayTitle.TextColor3 = if failed then C.Danger else C.Amber
	overlayText.Text = if message ~= "" then message else "Loading your facility records..."
	retry.Instance.Visible = failed
	leave.Instance.Visible = failed
	retry:SetEnabled(failed)
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local function settingRow(parent: Instance, order: number, title: string, help: string): Frame
	local row: Frame = make("Frame", {
		Name = title,
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = parent,
	})
	Components.corner(row)
	Components.label(row, {
		Text = title,
		Font = Theme.Fonts.Strong,
		Position = UDim2.fromOffset(S.M, 8),
		Size = UDim2.new(1, -170, 0, 18),
	})
	Components.label(row, {
		Text = help,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Position = UDim2.fromOffset(S.M, 30),
		Size = UDim2.new(1, -170, 0, 16),
	})
	return row
end

local function toggleButton(row: Frame, key: string)
	local b = Components.button(row, {
		Text = "",
		Size = UDim2.fromOffset(140, Theme.TouchTarget - 4),
		Position = UDim2.new(1, -S.M, 0.5, 0),
		Anchor = Vector2.new(1, 0.5),
	})
	b.Activated:Connect(function()
		NetController:Fire("UpdateSetting", key, not (Theme.Settings :: any)[key])
	end)
	settingsUi[key] = b
end

local function renderSettings()
	for _, key in { "ReduceMotion", "ShowHints" } do
		local b = settingsUi[key]
		local on = (Theme.Settings :: any)[key] == true
		b:SetText(if on then "ON" else "OFF")
		b:SetVariant(if on then "Primary" else "Secondary")
	end
	setIf(settingsUi.ScaleText, "Text", `{math.floor(Theme.Settings.HudScale * 100 + 0.5)}%`)
end

local function buildSettings(screen: ScreenGui)
	settingsWindow = Components.window(screen, "Settings", "SETTINGS", Vector2.new(520, 420))
	settingsWindow.Subtitle.Text = "Saved with your profile"
	local list = Components.list(settingsWindow.Body, UDim2.fromScale(1, 1), nil, S.S)
	toggleButton(settingRow(list, 1, "REDUCE MOTION", "Turn off sliding and fading effects"), "ReduceMotion")
	toggleButton(settingRow(list, 2, "SHOW HINTS", "Objective and tutorial instructions"), "ShowHints")

	local scaleRow = settingRow(list, 3, "HUD SCALE", "Size of the on-screen display")
	local minus = Components.button(scaleRow, {
		Text = "-",
		Size = UDim2.fromOffset(40, Theme.TouchTarget - 4),
		Position = UDim2.new(1, -112, 0.5, 0),
		Anchor = Vector2.new(1, 0.5),
		TextSize = Theme.TextSize.Title,
	})
	settingsUi.ScaleText = Components.label(scaleRow, {
		Font = Theme.Fonts.Mono,
		AlignX = Enum.TextXAlignment.Center,
		Position = UDim2.new(1, -110, 0.5, -10),
		Size = UDim2.fromOffset(56, 20),
	})
	local plus = Components.button(scaleRow, {
		Text = "+",
		Size = UDim2.fromOffset(40, Theme.TouchTarget - 4),
		Position = UDim2.new(1, -S.M, 0.5, 0),
		Anchor = Vector2.new(1, 0.5),
		TextSize = Theme.TextSize.Title,
	})
	minus.Activated:Connect(function()
		NetController:Fire("UpdateSetting", "HudScale", math.max(0.8, Theme.Settings.HudScale - 0.05))
	end)
	plus.Activated:Connect(function()
		NetController:Fire("UpdateSetting", "HudScale", math.min(1.3, Theme.Settings.HudScale + 0.05))
	end)

	local tutorialRow = settingRow(list, 4, "TUTORIAL", "Play the guided introduction again")
	local restart = Components.button(tutorialRow, {
		Text = "RESTART",
		Size = UDim2.fromOffset(140, Theme.TouchTarget - 4),
		Position = UDim2.new(1, -S.M, 0.5, 0),
		Anchor = Vector2.new(1, 0.5),
	})
	restart.Activated:Connect(function()
		NetController:Fire("TutorialAction", "Restart")
		settingsWindow:Close()
	end)

	Components.label(list, {
		Text = "Keys: T terminal, B cells, C control dashboard. Progress saves automatically.",
		Wrap = true,
		AutoY = true,
		TextSize = Theme.TextSize.Small,
		Color = C.Faint,
		Order = 5,
		Size = UDim2.fromScale(1, 0),
	})
	renderSettings()
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function ProfileController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function ProfileController:Start()
	local screen = Hud.screen()
	buildOverlay(screen)
	buildSettings(screen)
	Theme.SettingsChanged:Connect(renderSettings)
	NetController:On("ProfileStatus", function(newStatus: any, data: any)
		if typeof(newStatus) ~= "string" then
			return
		end
		local message = if typeof(data) == "table" and typeof(data.Message) == "string" then data.Message else ""
		if typeof(data) == "table" and typeof(data.Settings) == "table" then
			Theme.applySettings(data.Settings)
		end
		showStatus(newStatus, message)
	end)
	-- The server may have finished loading before this controller connected.
	local current = player:GetAttribute("ProfileStatus")
	if current == "Loaded" then
		showStatus("Loaded", "")
	end
	player:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
		local value = player:GetAttribute("ProfileStatus")
		if value == "Loaded" and status ~= "Loaded" then
			showStatus("Loaded", "")
		end
	end)
end

function ProfileController:ToggleSettings()
	settingsWindow:Toggle()
end

return ProfileController
