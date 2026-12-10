--!strict
-- Captured-anomaly cells (Phase 6 restyle). Shows what the server says the player
-- holds (InventoryUpdate); the client never changes it. The inventory is saved with
-- the player's profile.
--
-- A window with the cell list on the left and the selected anomaly on the right:
-- name, rarity, danger, containment need, research value and income, and where to
-- store it. Toggle: the HUD menu or the B key. Rows are reused, never rebuilt.
--
-- Phase 7E: TRANSFER TO ARCHIVE permanently removes the selected specimen (so a full
-- inventory never locks up). A confirmation dialog names the specimen and its
-- rarity and says it cannot be undone; the server re-checks everything.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Equipment = require(Shared.Equipment)
local Components = require(script.Parent.Parent.Ui.Components)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local InventoryController = {}

local NetController: any

local C = Theme.Colors
local S = Theme.Space
local make = Components.make
local setIf = Components.setIf

local NEED = { Blob = "FEEDING", Watcher = "SURVEILLANCE", Void = "POWER" }

local window: Components.Window
local list: ScrollingFrame
local capacity = Equipment.Inventory.Capacity
local items: { { Uid: string, AnomalyId: string } } = {}
local selected = 1

type Row = { Button: TextButton, Index: TextLabel, Name: TextLabel, Sub: TextLabel, Edge: UIStroke }
local rows: { Row } = {}
local detail: { [string]: any } = {}

local function rowAt(i: number): Row
	local row = rows[i]
	if row then
		return row
	end
	local b: TextButton = make("TextButton", {
		Name = "Cell" .. i,
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundColor3 = C.Panel,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Text = "",
		LayoutOrder = i,
		Parent = list,
	})
	Components.corner(b)
	local edge = Components.stroke(b, C.Edge)
	local index = Components.label(b, {
		Text = string.format("%02d", i),
		Font = Theme.Fonts.Mono,
		Color = C.Faint,
		Position = UDim2.fromOffset(S.M, 0),
		Size = UDim2.new(0, 26, 1, 0),
	})
	local name = Components.label(b, {
		Font = Theme.Fonts.Strong,
		Position = UDim2.fromOffset(S.M + 32, 6),
		Size = UDim2.new(1, -S.M * 2 - 32, 0, 18),
	})
	local sub = Components.label(b, {
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Position = UDim2.fromOffset(S.M + 32, 24),
		Size = UDim2.new(1, -S.M * 2 - 32, 0, 16),
	})
	b.Activated:Connect(function()
		selected = i
		InventoryController:Refresh()
	end)
	row = { Button = b, Index = index, Name = name, Sub = sub, Edge = edge }
	rows[i] = row
	return row
end

local function buildWindow()
	window = Components.window(Hud.screen(), "Cells", "CONTAINMENT CELLS", Vector2.new(720, 480))
	list = Components.list(window.Body, UDim2.new(0.5, -S.S / 2, 1, 0))
	local panel: Frame = make("Frame", {
		Name = "Detail",
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Position = UDim2.new(0.5, S.S / 2, 0, 0),
		Size = UDim2.new(0.5, -S.S / 2, 1, 0),
		Parent = window.Body,
	})
	Components.corner(panel)
	local stack = Components.list(panel, UDim2.new(1, -S.M * 2, 1, -S.M * 2), UDim2.fromOffset(S.M, S.M), S.S)
	detail.Name = Components.label(stack, { Font = Theme.Fonts.Strong, TextSize = Theme.TextSize.Title, Order = 1 })
	detail.Chips = Components.row(stack, 24, S.XS, 2)
	detail.Rarity = Components.chip(detail.Chips, "", C.Dim, 1)
	detail.Danger = Components.chip(detail.Chips, "", C.Warn, 2)
	detail.Need = Components.chip(detail.Chips, "", C.Info, 3)
	detail.Text = Components.label(stack, { Wrap = true, AutoY = true, Order = 3, Size = UDim2.fromScale(1, 0) })
	detail.Value = Components.label(stack, {
		Wrap = true,
		AutoY = true,
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Label,
		Color = C.Good,
		Order = 4,
		Size = UDim2.fromScale(1, 0),
	})
	detail.Hint = Components.label(stack, {
		Wrap = true,
		AutoY = true,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Order = 5,
		Size = UDim2.fromScale(1, 0),
	})
	detail.Archive = Components.button(stack, {
		Name = "ArchiveButton",
		Text = "TRANSFER TO ARCHIVE...",
		Variant = "Danger",
		Order = 6,
		Size = UDim2.new(1, 0, 0, Theme.TouchTarget),
		TextSize = Theme.TextSize.Small,
	})
	detail.Archive.Activated:Connect(function()
		local item = items[selected]
		local def = if item then AnomalyDefinitions.get(item.AnomalyId) else nil
		if item == nil or def == nil then
			return
		end
		local uid, anomalyId = item.Uid, item.AnomalyId
		Components.confirm(Hud.screen(), {
			Title = "TRANSFER TO THE ARCHIVE",
			Text = `Transfer {def.Id} {string.upper(def.DisplayName)} ({string.upper(def.Rarity)}) to the archive?\n\n`
				.. "This PERMANENTLY removes this specimen from your cells. It cannot be undone and pays no credits. "
				.. "Your discovery record and archive statistics are kept.",
			ConfirmText = "TRANSFER PERMANENTLY",
			Danger = true,
			Height = 260,
		}, function()
			NetController:Fire("ArchiveSpecimen", uid, anomalyId)
		end)
	end)
	window.OnOpened = function()
		InventoryController:Refresh()
	end
end

function InventoryController:Refresh()
	window.Subtitle.Text = `{#items} / {capacity} CELLS IN USE  -  SAVED TO YOUR PROFILE`
	for i = 1, math.max(capacity, #rows) do
		local row = rowAt(i)
		setIf(row.Button, "Visible", i <= capacity)
		local item = items[i]
		local def = if item then AnomalyDefinitions.get(item.AnomalyId) else nil
		if def then
			setIf(row.Name, "Text", `{def.Id}  {string.upper(def.DisplayName)}`)
			setIf(row.Name, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
			setIf(
				row.Sub,
				"Text",
				`{string.upper(def.Rarity)}  /  DANGER {AnomalyDefinitions.dangerLabel(def.DangerLevel)}`
			)
		else
			setIf(row.Name, "Text", "EMPTY CELL")
			setIf(row.Name, "TextColor3", C.Faint)
			setIf(row.Sub, "Text", "Capture an anomaly with the scanner")
		end
		setIf(row.Edge, "Color", if i == selected then C.Amber else C.Edge)
		setIf(row.Button, "BackgroundColor3", if i == selected then C.Raised else C.Panel)
	end
	local item = items[selected]
	local def = if item then AnomalyDefinitions.get(item.AnomalyId) else nil
	setIf(detail.Chips, "Visible", def ~= nil)
	setIf(detail.Archive.Instance, "Visible", def ~= nil)
	if def == nil then
		setIf(detail.Name, "Text", "NO SPECIMEN")
		setIf(detail.Name, "TextColor3", C.Faint)
		setIf(detail.Text, "Text", "This cell is empty.")
		setIf(detail.Value, "Text", "")
		setIf(detail.Hint, "Text", "Captured anomalies wait here until you store them in a chamber at your facility.")
		return
	end
	setIf(detail.Name, "Text", `{def.Id}  {string.upper(def.DisplayName)}`)
	setIf(detail.Name, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
	setIf(detail.Rarity, "Text", string.upper(def.Rarity))
	setIf(detail.Rarity, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
	setIf(detail.Danger, "Text", "DANGER " .. AnomalyDefinitions.dangerLabel(def.DangerLevel))
	setIf(detail.Danger, "TextColor3", if def.DangerLevel >= 3 then C.Danger else C.Warn)
	setIf(detail.Need, "Text", NEED[def.Key] or "UNKNOWN")
	setIf(detail.Text, "Text", def.Description)
	setIf(
		detail.Value,
		"Text",
		`RESEARCH VALUE {def.ResearchValue}\nINCOME +{EconomyConfig.Income[def.Key] or 0} CR/MIN WHEN CONTAINED`
	)
	setIf(
		detail.Hint,
		"Text",
		"Store it at a chamber's transfer terminal in your facility. "
			.. def.Containment.Notes
			.. "\nA second specimen of a species already in your chambers earns x0.5 income, a third x0.25. "
			.. "Cells full? Transfer a specimen you do not need to the archive (at your facility)."
	)
end

function InventoryController:Toggle()
	window:Toggle()
end

function InventoryController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function InventoryController:Start()
	buildWindow()
	ContextActionService:BindAction("CTU_Inventory", function(_, state)
		if state == Enum.UserInputState.Begin then
			InventoryController:Toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.B)

	NetController:On("CaptureFeedback", function(kind: any, data: any)
		if typeof(data) ~= "table" then
			return
		end
		if kind == "Archived" then
			local def = AnomalyDefinitions.get(tostring(data.AnomalyId))
			Hud.toast(
				`{if def then string.upper(def.DisplayName) else "SPECIMEN"} TRANSFERRED TO THE ARCHIVE`,
				C.Good,
				3
			)
		elseif kind == "ArchiveRefused" then
			Hud.toast(string.upper(tostring(data.Text or "Transfer refused")), C.Warn, 3)
		end
	end)

	NetController:On("InventoryUpdate", function(data: any)
		if typeof(data) ~= "table" or typeof(data.Items) ~= "table" then
			return
		end
		local before = #items
		capacity = if typeof(data.Capacity) == "number" then data.Capacity else capacity
		items = {}
		for _, item in data.Items do
			if typeof(item) == "table" and typeof(item.AnomalyId) == "string" then
				table.insert(items, { Uid = tostring(item.Uid), AnomalyId = item.AnomalyId })
			end
		end
		if #items >= capacity and #items > before then
			Hud.toast("CONTAINMENT CELLS FULL", C.Warn, 3)
		end
		selected = math.clamp(selected, 1, math.max(1, capacity))
		if window:IsOpen() then
			InventoryController:Refresh()
		end
	end)
end

return InventoryController
