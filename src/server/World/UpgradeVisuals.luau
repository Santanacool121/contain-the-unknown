--!strict
-- Visible changes for facility upgrades (Phase 5). Parts only, anchored, no
-- collisions that could trap players. Everything is tagged UpgradeVisual and lives
-- inside the facility model, so a facility rebuild (owner left) removes it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)

local ChamberLayout = require(script.Parent.ChamberLayout)
local Parts = require(script.Parent.Components.Parts)
local Room = require(script.Parent.Components.Room)
local Theme = require(script.Parent.Theme)

local S = Theme.Styles
local FLOOR = Room.FLOOR_TOP

local UpgradeVisuals = {}

local function holder(parent: Instance, name: string): Model?
	if parent:FindFirstChild(name) then
		return nil -- already applied
	end
	local model = Instance.new("Model")
	model.Name = name
	model:AddTag(Keys.Tags.UpgradeVisual)
	model.Parent = parent
	return model
end

local function block(parent: Instance, name: string, cf: CFrame, size: Vector3, style: Theme.Style, collide: boolean?)
	return Parts.block({ Name = name, Size = size, CFrame = cf, Style = style, Parent = parent, CanCollide = collide })
end

-- Room centre at wall base, from the cell core (which sits on the floor at the cell centre).
local function roomFrame(room: Model): CFrame?
	local core = room:FindFirstChild(ChamberLayout.CoreName, true)
	if core == nil or not core:IsA("Attachment") then
		return nil
	end
	-- Core = room centre * (0, FLOOR, Cell.Center), keeping the room's rotation.
	return core.WorldCFrame * CFrame.new(0, -FLOOR, -ChamberLayout.Cell.Center)
end

-- Reinforced Containment: steel posts at the cell corners and a hazard-striped header.
function UpgradeVisuals.reinforceChamber(room: Model)
	local cf = roomFrame(room)
	local model = holder(room, "Reinforcement")
	if cf == nil or model == nil then
		return
	end
	local cell = ChamberLayout.Cell
	local h = cell.Height
	for _, x in { -cell.HalfWidth - 0.45, cell.HalfWidth + 0.45 } do
		block(
			model,
			"Brace",
			cf * CFrame.new(x, FLOOR + h / 2, cell.Front),
			Vector3.new(0.7, h + 0.2, 0.9),
			S.MetalDark
		)
		block(
			model,
			"BraceBolt",
			cf * CFrame.new(x, FLOOR + 1.2, cell.Front - 0.5),
			Vector3.new(0.8, 0.8, 0.2),
			S.HazardYellow,
			false
		)
		block(
			model,
			"BraceBolt",
			cf * CFrame.new(x, FLOOR + h - 1.2, cell.Front - 0.5),
			Vector3.new(0.8, 0.8, 0.2),
			S.HazardYellow,
			false
		)
	end
	block(
		model,
		"BraceHeader",
		cf * CFrame.new(0, FLOOR + h + 0.15, cell.Front - 0.2),
		Vector3.new(cell.HalfWidth * 2 + 1.8, 0.7, 0.6),
		S.HazardYellow,
		false
	)
end

-- Automatic Feeder: a hopper and feed pipe above the feeding hatch.
function UpgradeVisuals.feeder(room: Model)
	local hatch = room:FindFirstChild("FeedingHatch")
	local model = holder(room, "AutoFeeder")
	if hatch == nil or not hatch:IsA("BasePart") or model == nil then
		return
	end
	local top = hatch.CFrame * CFrame.new(0, hatch.Size.Y / 2, 0)
	block(model, "FeedPipe", top * CFrame.new(0, 1.2, -0.2), Vector3.new(0.6, 2.4, 0.6), S.MetalDark, false)
	block(model, "Hopper", top * CFrame.new(0, 3.2, -0.2), Vector3.new(2, 1.8, 1.4), S.MetalPanel, false)
	block(model, "HopperLamp", top * CFrame.new(0, 3.2, 0.52), Vector3.new(0.6, 0.4, 0.1), S.Screen, false)
end

-- Backup Power: a generator with a status light in the equipment area.
function UpgradeVisuals.backupPower(facility: Model)
	local rooms = facility:FindFirstChild("Rooms")
	local area = rooms and rooms:FindFirstChild("EquipmentArea")
	local floor = area and area:FindFirstChild("Floor", true)
	local model = if area then holder(area, "BackupGenerator") else nil
	if area == nil or model == nil or floor == nil or not floor:IsA("BasePart") then
		return
	end
	local shop = area:FindFirstChild("ShopTerminal")
	local anchor = if shop and shop:IsA("BasePart") then shop.CFrame else floor.CFrame
	-- Beside the shop terminal, against the back wall.
	local base = anchor * CFrame.new(-6, -(if shop and shop:IsA("BasePart") then shop.Size.Y / 2 else 0), 0)
	block(model, "Generator", base * CFrame.new(0, 1.6, 0), Vector3.new(4.5, 3.2, 2.2), S.MetalDark)
	block(model, "GeneratorGrille", base * CFrame.new(0, 1.8, -1.12), Vector3.new(3.6, 1.8, 0.05), S.MetalPanel, false)
	block(model, "GeneratorLight", base * CFrame.new(1.7, 3.0, -1.12), Vector3.new(0.5, 0.5, 0.06), S.Screen, false)
	block(model, "PowerConduit", base * CFrame.new(0, 5.5, 0.7), Vector3.new(0.5, 4.6, 0.5), S.HazardYellow, false)
end

return UpgradeVisuals
