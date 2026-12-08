--!strict
-- Shared HUD pieces, styled from Ui/Theme (Phase 6 restyle): one ScreenGui, small
-- panels with an accent edge, labels and the notification stack.
--
-- Responsive scaling: every HUD cluster gets a UIScale from Hud.scaled(), computed
-- from the viewport (so phones and small windows shrink the HUD and large screens
-- do not stretch it) times the player's HudScale setting. Full windows use scale
-- sizes with size limits instead.
--
-- Layout (keeps the centre of the screen clear):
--   top left      objective / warnings          top centre   notifications, breach banner
--   top right     credits, income, rank, menu   bottom left  facility label
--   bottom centre scanner readout               bottom right CELLS / CONTROL buttons

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)

local T = Theme.Colors

local Hud = {
	-- Kept for the older controllers; values now come from the theme.
	Colors = {
		Panel = T.Surface,
		Text = T.Text,
		Dim = T.Dim,
		Hazard = T.Amber,
		Good = T.Good,
		Bad = T.Danger,
		Disrupt = Color3.fromRGB(190, 130, 255),
		Beam = Color3.fromRGB(120, 220, 255),
	},
	Font = Theme.Fonts.Mono,
}

local gui: ScreenGui? = nil
local toastList: Frame? = nil
local scales: { UIScale } = {}

-- Base scale for the current viewport: 1 at 1280x720 and above, down to 0.7.
local function viewportScale(): number
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return 1
	end
	local size = camera.ViewportSize
	return math.clamp(math.min(size.X / 1280, size.Y / 720), 0.7, 1)
end

local function refreshScales()
	local s = viewportScale() * Theme.Settings.HudScale
	for i = #scales, 1, -1 do
		local scale = scales[i]
		if scale.Parent == nil then
			table.remove(scales, i)
		elseif scale.Scale ~= s then
			scale.Scale = s
		end
	end
end

-- Adds a responsive UIScale to a HUD cluster.
function Hud.scaled(frame: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Scale = viewportScale() * Theme.Settings.HudScale
	scale.Parent = frame
	table.insert(scales, scale)
	return scale
end

-- Current HUD scale (viewport x setting), e.g. to size things in code.
function Hud.scale(): number
	return viewportScale() * Theme.Settings.HudScale
end

function Hud.screen(): ScreenGui
	if gui then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "CTUHud"
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.IgnoreGuiInset = false

	local list = Instance.new("Frame")
	list.Name = "Toasts"
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0, 52)
	list.Size = UDim2.fromOffset(460, 220)
	list.BackgroundTransparency = 1
	list.ZIndex = 10 -- notifications stay readable over open windows
	list.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list
	Hud.scaled(list)

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
	toastList = list

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScales)
	end
	Theme.SettingsChanged:Connect(refreshScales)
	return screen
end

-- Dark panel with an accent edge on the left.
function Hud.panel(parent: Instance, name: string, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor or Vector2.zero
	frame.BackgroundColor3 = T.Surface
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Radius
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = T.Edge
	stroke.Transparency = 0.3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.Size = UDim2.new(0, 3, 1, 0)
	stripe.BackgroundColor3 = T.Amber
	stripe.BorderSizePixel = 0
	stripe.Parent = frame
	return frame
end

function Hud.label(
	parent: Instance,
	name: string,
	text: string,
	size: number,
	position: UDim2,
	extent: UDim2
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = extent
	label.Font = Hud.Font
	label.TextSize = size
	label.TextColor3 = T.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = text
	label.Parent = parent
	return label
end

local order = 0

-- Notification at the top of the screen that fades after `duration` seconds.
-- At most four are shown; the oldest goes first.
function Hud.toast(text: string, color: Color3?, duration: number?)
	Hud.screen()
	local list = toastList :: Frame
	order += 1
	local frame = Hud.panel(list, "Toast", UDim2.fromOffset(440, 0), UDim2.new())
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.LayoutOrder = order
	local stripe = frame:FindFirstChild("Stripe") :: Frame
	stripe.BackgroundColor3 = color or T.Amber
	local label = Hud.label(frame, "Text", text, 14, UDim2.fromOffset(14, 0), UDim2.new(1, -24, 0, 0))
	label.Font = Theme.Fonts.Strong
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextTruncate = Enum.TextTruncate.None
	label.TextColor3 = color or T.Text
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = frame

	local toasts = {}
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	table.sort(toasts, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	for i = 1, #toasts - 4 do
		toasts[i]:Destroy()
	end

	task.delay(duration or 2.5, function()
		if frame.Parent == nil then
			return
		end
		if Theme.Settings.ReduceMotion then
			frame:Destroy()
			return
		end
		local info = TweenInfo.new(0.35)
		TweenService:Create(frame, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stripe, info, { BackgroundTransparency = 1 }):Play()
		task.wait(0.4)
		frame:Destroy()
	end)
end

return Hud
