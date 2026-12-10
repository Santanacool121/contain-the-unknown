--!strict
-- Builds the Containment Scanner tool: a handheld industrial scanner (procedural,
-- no Toolbox assets). The server creates one per player and keeps a reference to it;
-- "has a scanner" means that exact tool is equipped (parented to the character).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Equipment = require(Shared.Equipment)
local Keys = require(Shared.Keys)

local rgb = Color3.fromRGB

local ScannerTool = {}

local function piece(
	tool: Tool,
	handle: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = handle.CFrame * offset
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
	part.Parent = tool
	return part
end

function ScannerTool.build(): Tool
	local tool = Instance.new("Tool")
	tool.Name = Equipment.Scanner.ToolName
	tool.ToolTip = Equipment.Scanner.DisplayName
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	-- Held like a flashlight: the emitter points forward from the hand.
	tool.Grip = CFrame.new(0, -0.1, 0.55)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.5, 0.55, 1.8)
	handle.Color = rgb(40, 41, 44)
	handle.Material = Enum.Material.Metal
	handle.CanCollide = false
	handle.CanTouch = false
	handle.CanQuery = false
	handle.Parent = tool

	piece(
		tool,
		handle,
		"Screen",
		Vector3.new(0.38, 0.05, 0.7),
		CFrame.new(0, 0.29, 0.2),
		rgb(60, 200, 180),
		Enum.Material.Neon
	)
	piece(
		tool,
		handle,
		"Stripe",
		Vector3.new(0.52, 0.1, 0.12),
		CFrame.new(0, 0.05, -0.55),
		rgb(212, 168, 26),
		Enum.Material.SmoothPlastic
	)
	local emitter = piece(
		tool,
		handle,
		"Emitter",
		Vector3.new(0.34, 0.34, 0.3),
		CFrame.new(0, 0.05, -1.0),
		rgb(150, 230, 255),
		Enum.Material.Neon
	)
	local origin = Instance.new("Attachment")
	origin.Name = "BeamOrigin"
	origin.Position = Vector3.new(0, 0, -0.15)
	origin.Parent = emitter

	-- Lamp: lights the way and drives back a Shade (server checks the aim, not this light).
	local lamp = Instance.new("SpotLight")
	lamp.Name = "Lamp"
	lamp.Face = Enum.NormalId.Front
	lamp.Range = Equipment.Scanner.LampRange
	lamp.Angle = Equipment.Scanner.LampAngle
	lamp.Brightness = Equipment.Scanner.LampBrightness
	lamp.Color = rgb(225, 240, 255)
	lamp.Shadows = false
	lamp.Parent = emitter

	tool:AddTag(Keys.Tags.ContainmentScanner)
	return tool
end

-- Visible scanner upgrade (Phase 5): stripe colour and tooltip by tier.
local TIERS = {
	Improved = { Stripe = rgb(80, 200, 255), Tip = "Improved Scanner" },
	Advanced = { Stripe = rgb(190, 100, 255), Tip = "Advanced Scanner" },
	Quantum = { Stripe = rgb(255, 215, 90), Tip = "Quantum Scanner" },
}

function ScannerTool.applyTier(tool: Tool, tier: string?)
	local spec = if tier then TIERS[tier] else nil
	local stripe = tool:FindFirstChild("Stripe")
	if stripe and stripe:IsA("BasePart") then
		stripe.Color = if spec then spec.Stripe else rgb(212, 168, 26)
		stripe.Material = if spec then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
	tool.ToolTip = if spec then spec.Tip else Equipment.Scanner.DisplayName
	tool:SetAttribute("ScannerTier", tier or "Standard")
end

return ScannerTool
