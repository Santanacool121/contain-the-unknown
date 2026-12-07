--!strict
-- Shared HUD pieces in the industrial style: dark panels, amber monospace text,
-- yellow hazard stripe. Provides one ScreenGui and a toast message stack used by
-- the scanner, inventory and zone messages.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local rgb = Color3.fromRGB

local Hud = {
	Colors = {
		Panel = rgb(16, 17, 19),
		Text = rgb(225, 205, 140),
		Dim = rgb(150, 140, 110),
		Hazard = rgb(212, 168, 26),
		Good = rgb(120, 230, 130),
		Bad = rgb(235, 80, 64),
		Disrupt = rgb(190, 130, 255),
		Beam = rgb(120, 220, 255),
	},
	Font = Enum.Font.RobotoMono,
}

local gui: ScreenGui? = nil
local toastList: Frame? = nil

function Hud.screen(): ScreenGui
	if gui then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "CTUHud"
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local list = Instance.new("Frame")
	list.Name = "Toasts"
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0, 56)
	list.Size = UDim2.fromOffset(460, 200)
	list.BackgroundTransparency = 1
	list.ZIndex = 10 -- toasts stay readable over open panels
	list.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = list

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
	toastList = list
	return screen
end

-- Dark panel with a hazard stripe on the left edge.
function Hud.panel(parent: Instance, name: string, size: UDim2, position: UDim2, anchor: Vector2?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.AnchorPoint = anchor or Vector2.zero
	frame.BackgroundColor3 = Hud.Colors.Panel
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.Size = UDim2.new(0, 4, 1, 0)
	stripe.BackgroundColor3 = Hud.Colors.Hazard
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
	label.TextColor3 = Hud.Colors.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = text
	label.Parent = parent
	return label
end

local order = 0

-- Short message at the top of the screen that fades after `duration` seconds.
function Hud.toast(text: string, color: Color3?, duration: number?)
	Hud.screen()
	local list = toastList :: Frame
	order += 1
	local frame = Hud.panel(list, "Toast", UDim2.fromOffset(440, 34), UDim2.new())
	frame.LayoutOrder = order
	local stripe = frame:FindFirstChild("Stripe") :: Frame
	stripe.BackgroundColor3 = color or Hud.Colors.Hazard
	local label = Hud.label(frame, "Text", text, 16, UDim2.fromOffset(14, 0), UDim2.new(1, -20, 1, 0))
	label.TextColor3 = color or Hud.Colors.Text

	-- Keep at most 4 messages.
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
		local info = TweenInfo.new(0.4)
		TweenService:Create(frame, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stripe, info, { BackgroundTransparency = 1 }):Play()
		task.wait(0.45)
		frame:Destroy()
	end)
end

return Hud
