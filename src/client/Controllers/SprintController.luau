--!strict
-- Sprinting, client side (Phase 7F). The client only says whether the player wants to
-- sprint (SetSprint); the server owns stamina and speed (SprintService) and
-- replicates them as player attributes, which this controller displays.
--
-- Controls:
--   keyboard  hold Left Shift (Right Shift keeps Roblox's Shift Lock, if enabled)
--   gamepad   click the left stick (L3) to toggle
--   touch     the SPRINT button toggles
-- A toggle switches itself off after MovementConfig.ToggleIdleOff seconds without
-- movement input, on respawn and when the window loses focus.
--
-- Presentation: a thin stamina bar above the hotbar, shown while stamina is below
-- full and faded out once it is full again, and a small field-of-view increase
-- while sprinting. Reduce Motion turns the FOV change off and makes the bar appear
-- and disappear without fading.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MovementConfig = require(Shared.Movement.MovementConfig)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local ACTION = "CTU_Sprint"
local ATTR_STAMINA = "CTU_Stamina"
local ATTR_SPRINTING = "CTU_Sprinting"
local ATTR_FREE = "CTU_SprintFree"

local SprintController = {}

local NetController: any
local player = Players.LocalPlayer

local holding = false -- keyboard: Left Shift is down
local toggled = false -- touch / gamepad toggle
local sent: boolean? = nil -- last value sent to the server
local idleFor = 0

local bar: Frame
local fill: Frame
local barAlpha = 0 -- 0 hidden .. 1 shown
local fullFor = math.huge
local baseFov: number? = nil

local function wants(): boolean
	return holding or toggled
end

local function send()
	local value = wants()
	if value ~= sent then
		sent = value
		NetController:Fire("SetSprint", value)
	end
	ContextActionService:SetTitle(ACTION, if toggled then "SPRINT ON" else "SPRINT")
end

local function onAction(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if state == Enum.UserInputState.Begin then
			holding = true
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			holding = false
		end
	elseif state == Enum.UserInputState.Begin then
		-- Touch button or gamepad stick click: toggle.
		toggled = not toggled
		idleFor = 0
	end
	send()
	return Enum.ContextActionResult.Sink
end

local function stopAll()
	holding = false
	toggled = false
	send()
end

local function buildBar()
	local screen = Hud.screen()
	bar = Instance.new("Frame")
	bar.Name = "Stamina"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -76)
	bar.Size = UDim2.fromOffset(160, 5)
	bar.BackgroundColor3 = Color3.fromRGB(30, 31, 34)
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.Parent = screen
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = bar
	fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Hud.Colors.Beam
	fill.BackgroundTransparency = 1
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local fillCorner = corner:Clone()
	fillCorner.Parent = fill
end

local function moving(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.MoveDirection.Magnitude >= MovementConfig.MinMoveDirection
end

local function render(dt: number)
	-- Toggle switches off when the player stops moving.
	if toggled then
		if moving() then
			idleFor = 0
		else
			idleFor += dt
			if idleFor >= MovementConfig.ToggleIdleOff then
				toggled = false
				send()
			end
		end
	end

	local fraction = player:GetAttribute(ATTR_STAMINA)
	fraction = if typeof(fraction) == "number" then math.clamp(fraction, 0, 1) else 1
	local sprinting = player:GetAttribute(ATTR_SPRINTING) == true
	local free = player:GetAttribute(ATTR_FREE) == true

	-- Stamina bar: shown below full, fades out once full.
	if fraction < 0.999 then
		fullFor = 0
	else
		fullFor += dt
	end
	local target = if fullFor < MovementConfig.BarFadeSeconds then 1 else 0
	if Theme.Settings.ReduceMotion then
		barAlpha = target
	else
		local rate = dt / math.max(0.05, MovementConfig.BarFadeSeconds * 0.5)
		barAlpha = if target > barAlpha then math.min(1, barAlpha + rate) else math.max(0, barAlpha - rate)
	end
	bar.Visible = barAlpha > 0
	bar.BackgroundTransparency = 1 - 0.55 * barAlpha
	fill.BackgroundTransparency = 1 - 0.9 * barAlpha
	fill.Size = UDim2.fromScale(fraction, 1)
	fill.BackgroundColor3 = if fraction < MovementConfig.RestartFraction and not sprinting
		then Hud.Colors.Hazard
		elseif free then Hud.Colors.Dim
		else Hud.Colors.Beam

	-- Field of view.
	local camera = workspace.CurrentCamera
	if camera then
		if baseFov == nil then
			baseFov = camera.FieldOfView
		end
		local base = baseFov :: number
		local boost = if sprinting and not Theme.Settings.ReduceMotion then MovementConfig.FovBoost else 0
		local goal = base + boost
		local current = camera.FieldOfView
		if math.abs(current - goal) > 0.01 then
			local alpha = if Theme.Settings.ReduceMotion
				then 1
				else 1 - math.exp(-dt / math.max(0.01, MovementConfig.FovResponse))
			camera.FieldOfView = current + (goal - current) * alpha
		end
	end
end

function SprintController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function SprintController:Start()
	buildBar()
	ContextActionService:BindActionAtPriority(
		ACTION,
		onAction,
		true,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonL3
	)
	ContextActionService:SetTitle(ACTION, "SPRINT")
	ContextActionService:SetPosition(ACTION, UDim2.new(1, -250, 1, -90))

	player.CharacterAdded:Connect(stopAll)
	UserInputService.WindowFocusReleased:Connect(stopAll)
	send()
	RunService.RenderStepped:Connect(render)
end

return SprintController
