--!strict
-- Prototype captured-anomaly inventory panel. Shows what the server says the
-- player holds (InventoryUpdate); the client never changes it.
-- Toggle: the CELLS button (mouse/touch) or the B key.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Equipment = require(Shared.Equipment)
local Hud = require(script.Parent.Parent.Ui.Hud)

local InventoryController = {}

local NetController: any
local button: TextButton
local panel: Frame
local list: Frame
local capacity = Equipment.Inventory.Capacity
local items: { { Uid: string, AnomalyId: string } } = {}

local function refresh()
	button.Text = string.format("CELLS %d/%d", #items, capacity)
	button.TextColor3 = if #items >= capacity then Hud.Colors.Bad else Hud.Colors.Text
	for _, child in list:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	for i = 1, capacity do
		local item = items[i]
		local def = if item then AnomalyDefinitions.get(item.AnomalyId) else nil
		local row = Hud.label(list, "Cell" .. i, "", 14, UDim2.new(), UDim2.new(1, 0, 0, 22))
		row.LayoutOrder = i
		if def then
			row.Text = string.format(
				"%02d  %s %s  [%s / %s]",
				i,
				def.Id,
				string.upper(def.DisplayName),
				string.upper(def.Rarity),
				AnomalyDefinitions.dangerLabel(def.DangerLevel)
			)
			row.TextColor3 = AnomalyDefinitions.Rarities[def.Rarity].Color
		else
			row.Text = string.format("%02d  -- EMPTY --", i)
			row.TextColor3 = Hud.Colors.Dim
		end
	end
end

local function toggle()
	panel.Visible = not panel.Visible
end

local function buildUi()
	local screen = Hud.screen()
	button = Instance.new("TextButton")
	button.Name = "CellsButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -16, 1, -16)
	button.Size = UDim2.fromOffset(150, 34)
	button.BackgroundColor3 = Hud.Colors.Panel
	button.BackgroundTransparency = 0.2
	button.BorderSizePixel = 0
	button.Font = Hud.Font
	button.TextSize = 16
	button.TextColor3 = Hud.Colors.Text
	button.AutoButtonColor = true
	button.Parent = screen
	button.Activated:Connect(toggle)

	panel = Hud.panel(
		screen,
		"Inventory",
		UDim2.fromOffset(420, 64 + capacity * 24),
		UDim2.new(1, -16, 1, -58),
		Vector2.new(1, 1)
	)
	panel.Visible = false
	Hud.label(panel, "Title", "CAPTURED ANOMALIES (NOT SAVED)", 14, UDim2.fromOffset(14, 8), UDim2.new(1, -24, 0, 18)).TextColor3 =
		Hud.Colors.Dim
	list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(14, 34)
	list.Size = UDim2.new(1, -24, 1, -40)
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list
end

function InventoryController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function InventoryController:Start()
	buildUi()
	refresh()
	ContextActionService:BindAction("CTU_Inventory", function(_, state)
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.B)

	NetController:On("InventoryUpdate", function(data: any)
		if typeof(data) ~= "table" or typeof(data.Items) ~= "table" then
			return
		end
		capacity = if typeof(data.Capacity) == "number" then data.Capacity else capacity
		items = {}
		for _, item in data.Items do
			if typeof(item) == "table" and typeof(item.AnomalyId) == "string" then
				table.insert(items, { Uid = tostring(item.Uid), AnomalyId = item.AnomalyId })
			end
		end
		if #items >= capacity then
			Hud.toast("CONTAINMENT CELLS FULL", Hud.Colors.Bad, 3)
		end
		refresh()
	end)
end

return InventoryController
