--!strict
-- Economy, research and progression UI (Phase 5). Presentation only: every number
-- comes from the server (EconomyUpdate), and the only request is PurchaseUpgrade(id).
--
--   * HUD (top right): Research Credits, income per minute, rank and XP bar, and the
--     SHOP / RESEARCH buttons.
--   * One panel with tabs: Equipment, Facility (shop), Contracts, Encyclopedia,
--     Research (contained anomalies, income, session earnings).
--   * Local prompts on the player's own equipment-area shop terminal and research
--     terminal open the panel on the matching tab.
--   * Toasts for purchases, refusals, contracts, promotions and discoveries.
-- Layout uses scale + size constraints and scrolling lists so it works on phones.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Keys = require(Shared.Keys)
local Hud = require(script.Parent.Parent.Ui.Hud)

local EconomyController = {}

local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local NetController: any

local C = Hud.Colors
local CARD = rgb(24, 25, 28)
local BUTTON = rgb(40, 42, 46)

-- How each species is kept (mirrors the server's containment requirements; text only).
local CARE = {
	Blob = "Feeding at the feeding hatch. Timid: flees from people, harmless if it escapes.",
	Watcher = "Camera surveillance at the surveillance panel. Freezes while watched; hurts people who look away.",
	Void = "Power stabilisation at the stabilizer terminal. Pulses disrupt equipment and hurt people nearby.",
}

type State = {
	Balance: number,
	Earned: number,
	IncomePerMinute: number,
	Owned: { string },
	Research: any,
}

local state: State = { Balance = 0, Earned = 0, IncomePerMinute = 0, Owned = {}, Research = nil }
local dashboard: any = nil -- latest ContainmentDashboard snapshot (chambers + income)

local panel: Frame
local list: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "Equipment"
local hud: { [string]: any } = {}

local function credits(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

local function owns(id: string): boolean
	return table.find(state.Owned, id) ~= nil
end

local function textButton(parent: Instance, name: string, text: string, size: UDim2, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = position
	b.BackgroundColor3 = BUTTON
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Hud.Font
	b.TextSize = 15
	b.TextColor3 = C.Text
	b.Text = text
	b.Parent = parent
	return b
end

local function wrapLabel(
	parent: Instance,
	name: string,
	text: string,
	size: number,
	y: number,
	height: number
): TextLabel
	local label = Hud.label(parent, name, text, size, UDim2.fromOffset(12, y), UDim2.new(1, -24, 0, height))
	label.TextWrapped = true
	label.TextTruncate = Enum.TextTruncate.None
	label.TextYAlignment = Enum.TextYAlignment.Top
	return label
end

local function card(height: number, order: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Row"
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, -8, 0, height)
	frame.BackgroundColor3 = CARD
	frame.BorderSizePixel = 0
	frame.Parent = list
	return frame
end

local function bar(parent: Instance, y: number, fraction: number, color: Color3)
	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.Position = UDim2.fromOffset(12, y)
	back.Size = UDim2.new(1, -24, 0, 10)
	back.BackgroundColor3 = rgb(40, 40, 42)
	back.BorderSizePixel = 0
	back.Parent = parent
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------

local function renderShop(category: string)
	local order = 0
	for _, upgrade in EconomyConfig.Upgrades do
		if upgrade.Category ~= category then
			continue
		end
		order += 1
		local row = card(84, order)
		local title = Hud.label(row, "Name", upgrade.Name, 16, UDim2.fromOffset(12, 8), UDim2.new(1, -150, 0, 20))
		local price = Hud.label(
			row,
			"Price",
			`{credits(upgrade.Price)} {EconomyConfig.CurrencyShort}`,
			15,
			UDim2.new(1, -140, 0, 8),
			UDim2.fromOffset(128, 20)
		)
		price.TextXAlignment = Enum.TextXAlignment.Right
		local desc = wrapLabel(row, "Description", upgrade.Description, 13, 32, 44)
		desc.Size = UDim2.new(1, -150, 0, 44)
		desc.TextColor3 = C.Dim
		local action = textButton(row, "Buy", "", UDim2.fromOffset(128, 34), UDim2.new(1, -140, 0, 40))
		local locked = upgrade.Requires and not owns(upgrade.Requires)
		if owns(upgrade.Id) then
			action.Text = "INSTALLED"
			action.TextColor3 = C.Good
			action.AutoButtonColor = false
			title.TextColor3 = C.Good
		elseif locked then
			action.Text = "LOCKED"
			action.TextColor3 = C.Dim
			action.AutoButtonColor = false
			desc.Text = upgrade.Description .. " Requires " .. (EconomyConfig.upgrade(upgrade.Requires).Name or "")
		else
			local affordable = state.Balance >= upgrade.Price
			action.Text = if affordable then "BUY" else "NEED " .. credits(upgrade.Price - state.Balance)
			action.TextColor3 = if affordable then C.Hazard else C.Bad
			action.Activated:Connect(function()
				NetController:Fire("PurchaseUpgrade", upgrade.Id)
			end)
		end
	end
	order += 1
	local note = card(30, order)
	note.BackgroundTransparency = 1
	wrapLabel(note, "Note", "Purchases are made inside your own facility. Upgrades last for this session.", 12, 6, 20).TextColor3 =
		C.Dim
end

local function renderContracts()
	local research = state.Research
	local progress = {}
	if research then
		for _, c in research.Contracts do
			progress[c.Id] = c
		end
	end
	for i, contract in EconomyConfig.Contracts do
		local p = progress[contract.Id] or { Progress = 0, Target = contract.Target, Done = false }
		local row = card(80, i)
		local title = Hud.label(
			row,
			"Title",
			string.upper(contract.Title),
			15,
			UDim2.fromOffset(12, 8),
			UDim2.new(1, -150, 0, 20)
		)
		local reward = Hud.label(
			row,
			"Reward",
			`+{credits(contract.Reward)} {EconomyConfig.CurrencyShort}`,
			15,
			UDim2.new(1, -140, 0, 8),
			UDim2.fromOffset(128, 20)
		)
		reward.TextXAlignment = Enum.TextXAlignment.Right
		wrapLabel(row, "Description", contract.Description, 13, 30, 18).TextColor3 = C.Dim
		local target = math.max(1, tonumber(p.Target) or contract.Target)
		local value = math.min(target, tonumber(p.Progress) or 0)
		bar(row, 54, value / target, if p.Done then C.Good else C.Hazard)
		local shown = if contract.Event == "SecureSeconds"
			then `{math.floor(value / 60)}:{string.format("%02d", value % 60)} / {math.floor(target / 60)}:00`
			else `{value} / {target}`
		local status = Hud.label(
			row,
			"Status",
			if p.Done then "COMPLETE" else shown,
			12,
			UDim2.fromOffset(12, 64),
			UDim2.new(1, -24, 0, 14)
		)
		if p.Done then
			title.TextColor3 = C.Good
			status.TextColor3 = C.Good
		end
	end
end

local function renderEncyclopedia()
	local found = {}
	if state.Research then
		for _, id in state.Research.Discovered do
			found[id] = true
		end
	end
	for i, def in AnomalyDefinitions.List do
		if not found[def.Id] then
			local row = card(48, i)
			Hud.label(
				row,
				"Name",
				`{def.Id}  ???  -  UNDISCOVERED`,
				15,
				UDim2.fromOffset(12, 6),
				UDim2.new(1, -24, 0, 20)
			).TextColor3 =
				C.Dim
			Hud.label(
				row,
				"Hint",
				"Scan it in the exclusion zone to unlock this entry.",
				12,
				UDim2.fromOffset(12, 26),
				UDim2.new(1, -24, 0, 16)
			).TextColor3 =
				C.Dim
			continue
		end
		local row = card(150, i)
		local name = Hud.label(
			row,
			"Name",
			`{def.Id}  {string.upper(def.DisplayName)}`,
			16,
			UDim2.fromOffset(12, 6),
			UDim2.new(1, -24, 0, 20)
		)
		name.TextColor3 = AnomalyDefinitions.Rarities[def.Rarity].Color
		Hud.label(
			row,
			"Class",
			`{string.upper(def.Rarity)}  /  DANGER {AnomalyDefinitions.dangerLabel(def.DangerLevel)}  /  {EconomyConfig.Income[def.Key] or 0} CR/MIN`,
			12,
			UDim2.fromOffset(12, 28),
			UDim2.new(1, -24, 0, 16)
		).TextColor3 =
			C.Dim
		wrapLabel(row, "Description", def.Description, 13, 48, 34)
		wrapLabel(row, "Behaviour", "CONTAINMENT: " .. (CARE[def.Key] or def.Containment.Notes), 13, 84, 34).TextColor3 =
			C.Dim
		wrapLabel(row, "Notes", "NOTES: " .. def.Containment.Notes, 12, 120, 26).TextColor3 = C.Dim
	end
end

local function renderResearch()
	local research = state.Research
	local summary = card(112, 1)
	if research then
		Hud.label(
			summary,
			"Rank",
			string.upper(research.RankName),
			17,
			UDim2.fromOffset(12, 8),
			UDim2.new(1, -24, 0, 22)
		).TextColor3 =
			C.Hazard
		local nextXp = research.NextXp
		local fraction = if nextXp then (research.Xp - research.RankXp) / math.max(1, nextXp - research.RankXp) else 1
		bar(summary, 34, fraction, C.Hazard)
		Hud.label(
			summary,
			"Xp",
			if nextXp
				then `{credits(research.Xp)} / {credits(nextXp)} XP`
				else `{credits(research.Xp)} XP  -  HIGHEST RANK`,
			12,
			UDim2.fromOffset(12, 46),
			UDim2.new(1, -24, 0, 16)
		)
	end
	Hud.label(
		summary,
		"Income",
		`RESEARCH INCOME  +{credits(state.IncomePerMinute)} CR/MIN`,
		14,
		UDim2.fromOffset(12, 66),
		UDim2.new(1, -24, 0, 18)
	).TextColor3 =
		C.Good
	Hud.label(
		summary,
		"Earned",
		`EARNED THIS SESSION  {credits(state.Earned)} CR`,
		14,
		UDim2.fromOffset(12, 86),
		UDim2.new(1, -24, 0, 18)
	)

	local chambers = if dashboard and typeof(dashboard.Chambers) == "table" then dashboard.Chambers else {}
	for i, c in chambers do
		local row = card(46, i + 1)
		local def = AnomalyDefinitions.get(tostring(c.AnomalyId or ""))
		local name = if c.State == "Empty" or def == nil
			then "-- EMPTY --"
			else `{def.Id} {string.upper(def.DisplayName)}`
		Hud.label(row, "Chamber", `CHAMBER {c.Slot}  {name}`, 14, UDim2.fromOffset(12, 4), UDim2.new(1, -24, 0, 18))
		local line = if c.State == "Breached"
			then "BREACHED - NO INCOME UNTIL RECAPTURED"
			elseif c.State == "Empty" then "Store an anomaly to start research"
			else `STABILITY {c.Stability}%  -  +{c.Income or 0} CR/MIN`
		local detail = Hud.label(row, "Detail", line, 12, UDim2.fromOffset(12, 24), UDim2.new(1, -24, 0, 16))
		detail.TextColor3 = if c.State == "Breached" then C.Bad elseif c.State == "Empty" then C.Dim else C.Good
	end
	if #chambers == 0 then
		local row = card(30, 2)
		wrapLabel(row, "None", "No chamber data yet. Chambers report from your facility's control systems.", 12, 6, 20).TextColor3 =
			C.Dim
	end
end

local RENDER = {
	Equipment = function()
		renderShop("Equipment")
	end,
	Facility = function()
		renderShop("Facility")
	end,
	Contracts = renderContracts,
	Encyclopedia = renderEncyclopedia,
	Research = renderResearch,
}
local TAB_ORDER = { "Equipment", "Facility", "Contracts", "Encyclopedia", "Research" }
local TAB_TEXT = {
	Equipment = "EQUIPMENT",
	Facility = "FACILITY",
	Contracts = "CONTRACTS",
	Encyclopedia = "ARCHIVE",
	Research = "RESEARCH",
}

local function render()
	if panel == nil or not panel.Visible then
		return
	end
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for name, b in tabButtons do
		b.BackgroundColor3 = if name == currentTab then rgb(70, 60, 24) else BUTTON
	end
	local fn = RENDER[currentTab]
	if fn then
		fn()
	end
end

local function open(tab: string?)
	if tab then
		currentTab = tab
	end
	panel.Visible = true
	render()
end

local function toggle(tab: string)
	if panel.Visible and currentTab == tab then
		panel.Visible = false
	else
		open(tab)
	end
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

local function renderHud()
	hud.Balance.Text = `{credits(state.Balance)} {EconomyConfig.CurrencyShort}`
	hud.Income.Text = `+{credits(state.IncomePerMinute)} CR/MIN`
	local research = state.Research
	if research then
		hud.Rank.Text = string.upper(research.RankName)
		local nextXp = research.NextXp
		local fraction = if nextXp then (research.Xp - research.RankXp) / math.max(1, nextXp - research.RankXp) else 1
		hud.XpFill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
	end
end

local function buildHud()
	local screen = Hud.screen()
	local frame = Hud.panel(screen, "Economy", UDim2.fromOffset(250, 74), UDim2.new(1, -12, 0, 10), Vector2.new(1, 0))
	hud.Balance = Hud.label(frame, "Balance", "-- CR", 20, UDim2.fromOffset(14, 4), UDim2.new(1, -20, 0, 24))
	hud.Balance.TextColor3 = C.Hazard
	hud.Income = Hud.label(frame, "Income", "+0 CR/MIN", 13, UDim2.fromOffset(14, 28), UDim2.new(1, -20, 0, 16))
	hud.Income.TextColor3 = C.Good
	hud.Rank = Hud.label(frame, "Rank", "RESEARCH ASSISTANT", 12, UDim2.fromOffset(14, 46), UDim2.new(1, -20, 0, 14))
	local back = Instance.new("Frame")
	back.Name = "Xp"
	back.Position = UDim2.fromOffset(14, 62)
	back.Size = UDim2.new(1, -24, 0, 5)
	back.BackgroundColor3 = rgb(40, 40, 42)
	back.BorderSizePixel = 0
	back.Parent = frame
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = C.Hazard
	fill.BorderSizePixel = 0
	fill.Parent = back
	hud.XpFill = fill

	local shop = textButton(screen, "ShopButton", "SHOP", UDim2.fromOffset(120, 32), UDim2.new(1, -142, 0, 90))
	shop.AnchorPoint = Vector2.new(0, 0)
	shop.BackgroundColor3 = C.Panel
	shop.BackgroundTransparency = 0.2
	shop.Activated:Connect(function()
		toggle("Equipment")
	end)
	local research =
		textButton(screen, "ResearchButton", "RESEARCH", UDim2.fromOffset(120, 32), UDim2.new(1, -262, 0, 90))
	research.BackgroundColor3 = C.Panel
	research.BackgroundTransparency = 0.2
	research.Activated:Connect(function()
		toggle("Research")
	end)
end

local function buildPanel()
	local screen = Hud.screen()
	panel = Hud.panel(
		screen,
		"ResearchPanel",
		UDim2.fromScale(0.94, 0.8),
		UDim2.fromScale(0.5, 0.52),
		Vector2.new(0.5, 0.5)
	)
	panel.BackgroundColor3 = rgb(12, 13, 15)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	panel.ZIndex = 5 -- full-screen panels draw above the HUD widgets (scanner readout)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(720, 560)
	limit.Parent = panel
	Hud.label(panel, "Title", "FACILITY RESEARCH TERMINAL", 17, UDim2.fromOffset(16, 8), UDim2.new(1, -70, 0, 24))
	local close = textButton(panel, "Close", "X", UDim2.fromOffset(44, 32), UDim2.new(1, -52, 0, 4))
	close.TextSize = 18
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "Tabs"
	tabs.Position = UDim2.fromOffset(12, 40)
	tabs.Size = UDim2.new(1, -24, 0, 40)
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.ScrollBarThickness = 3
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabs.CanvasSize = UDim2.new()
	tabs.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabs
	for i, name in TAB_ORDER do
		local b = textButton(tabs, name, TAB_TEXT[name], UDim2.fromOffset(124, 34), UDim2.new())
		b.LayoutOrder = i
		b.Activated:Connect(function()
			currentTab = name
			render()
		end)
		tabButtons[name] = b
	end

	list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(12, 86)
	list.Size = UDim2.new(1, -20, 1, -96)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
end

---------------------------------------------------------------------------
-- Terminal prompts (local, on the player's own facility only)
---------------------------------------------------------------------------

local function attachTerminalPrompts()
	local id = player:GetAttribute(Keys.Attributes.FacilityId)
	for _, part in CollectionService:GetTagged(Keys.Tags.Terminal) do
		if not part:IsA("BasePart") or part:FindFirstChild("TerminalPrompt") then
			continue
		end
		local facility = part:FindFirstAncestorWhichIsA("Model")
		while facility and not facility:HasTag(Keys.Tags.Facility) do
			facility = facility:FindFirstAncestorWhichIsA("Model")
		end
		if facility == nil or facility:GetAttribute(Keys.Attributes.PlotId) ~= id then
			continue
		end
		local kind = part:GetAttribute(Keys.Attributes.Terminal)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TerminalPrompt"
		prompt.ActionText = if kind == "Shop" then "Equipment shop" else "Research terminal"
		prompt.ObjectText = if kind == "Shop" then "Equipment" else "Research"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = true
		prompt.Parent = part
		prompt.Triggered:Connect(function()
			open(if kind == "Shop" then "Equipment" else "Research")
		end)
	end
end

---------------------------------------------------------------------------
-- Network
---------------------------------------------------------------------------

local function onUpdate(data: any)
	if typeof(data) ~= "table" then
		return
	end
	state.Balance = tonumber(data.Balance) or 0
	state.Earned = tonumber(data.Earned) or 0
	state.IncomePerMinute = tonumber(data.IncomePerMinute) or 0
	state.Owned = if typeof(data.Owned) == "table" then data.Owned else {}
	state.Research = if typeof(data.Research) == "table" then data.Research else nil
	renderHud()
	render()
end

local function onFeedback(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	if kind == "Purchased" then
		Hud.toast(
			`INSTALLED: {string.upper(tostring(data.Name))}  -{credits(tonumber(data.Price) or 0)} CR`,
			C.Good,
			3.5
		)
	elseif kind == "Refused" then
		Hud.toast(string.upper(tostring(data.Text)), C.Bad, 3)
	elseif kind == "ContractComplete" then
		Hud.toast(
			`CONTRACT COMPLETE: {string.upper(tostring(data.Title))}  +{credits(tonumber(data.Reward) or 0)} CR`,
			C.Good,
			4.5
		)
	elseif kind == "RankUp" then
		Hud.toast(`PROMOTED: {string.upper(tostring(data.Name))}`, C.Hazard, 5)
	elseif kind == "Discovered" then
		local def = AnomalyDefinitions.get(tostring(data.AnomalyId))
		if def then
			Hud.toast(
				`ANOMALY DISCOVERED: {def.Id} {string.upper(def.DisplayName)}`,
				AnomalyDefinitions.Rarities[def.Rarity].Color,
				4
			)
		end
	end
end

function EconomyController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function EconomyController:Start()
	buildHud()
	buildPanel()
	renderHud()
	NetController:On("EconomyUpdate", onUpdate)
	NetController:On("EconomyFeedback", onFeedback)
	NetController:On("ContainmentDashboard", function(data: any)
		if typeof(data) == "table" then
			dashboard = data
			if currentTab == "Research" then
				render()
			end
		end
	end)
	task.spawn(function()
		while true do
			attachTerminalPrompts()
			task.wait(2)
		end
	end)
end

return EconomyController
