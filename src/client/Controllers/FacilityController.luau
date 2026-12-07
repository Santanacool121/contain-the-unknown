--!strict
-- Shows which facility the server assigned to this player (small HUD tag).
-- Display only: the client never decides ownership.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)

local log = Logger.new("Facility")

local FacilityController = {}

local label: TextLabel

local function createHud(): TextLabel
	local gui = Instance.new("ScreenGui")
	gui.Name = "FacilityHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false

	local frame = Instance.new("Frame")
	frame.Name = "Tag"
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 16, 1, -16)
	frame.Size = UDim2.fromOffset(260, 34)
	frame.BackgroundColor3 = Color3.fromRGB(16, 17, 19)
	frame.BackgroundTransparency = 0.25
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.Size = UDim2.new(0, 4, 1, 0)
	stripe.BackgroundColor3 = Color3.fromRGB(212, 168, 26)
	stripe.BorderSizePixel = 0
	stripe.Parent = frame

	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(14, 0)
	text.Size = UDim2.new(1, -20, 1, 0)
	text.Font = Enum.Font.RobotoMono
	text.TextSize = 16
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextColor3 = Color3.fromRGB(225, 205, 140)
	text.Text = "AWAITING ASSIGNMENT"
	text.Parent = frame

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return text
end

local function refresh()
	local id = Players.LocalPlayer:GetAttribute(Keys.Attributes.FacilityId)
	if typeof(id) ~= "number" then
		label.Text = "AWAITING ASSIGNMENT"
	elseif id == 0 then
		label.Text = "NO FACILITY AVAILABLE"
		log:Info("Server has no free facility")
	else
		label.Text = string.format("FACILITY %02d // ASSIGNED", id)
		log:Info(`Assigned facility {id}`)
	end
end

-- Studio check for the spawn fix: report where the character first appeared, and
-- warn if a player with a facility appeared at the HQ spawn (z > 0 is the HQ end).
local function reportSpawn(character: Model)
	if not Config.DEBUG then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local p = root.Position
	local id = Players.LocalPlayer:GetAttribute(Keys.Attributes.FacilityId)
	if typeof(id) == "number" and id > 0 and p.Z > -5 then
		log:Warn(string.format("Character appeared near HQ (%.0f, %.0f) instead of facility %d", p.X, p.Z, id))
	else
		log:Info(string.format("Character appeared at (%.0f, %.0f), facility %s", p.X, p.Z, tostring(id)))
	end
end

function FacilityController:Start()
	label = createHud()
	Players.LocalPlayer.CharacterAdded:Connect(reportSpawn)
	if Players.LocalPlayer.Character then
		task.spawn(reportSpawn, Players.LocalPlayer.Character)
	end
	Players.LocalPlayer:GetAttributeChangedSignal(Keys.Attributes.FacilityId):Connect(refresh)
	refresh()
end

return FacilityController
