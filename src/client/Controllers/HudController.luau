--!strict
-- Heads-up display (Phase 6). Presentation only; everything shown comes from the
-- server (EconomyUpdate, InventoryUpdate, ContainmentDashboard, TutorialUpdate).
--
--   top right   STATUS: Research Credits, income per minute, rank + XP bar, cells,
--               and the menu (TERMINAL / CELLS / CONTROL / SETTINGS)
--   top left    OBJECTIVE: the tutorial step (with SKIP) or, after the tutorial, the
--               next unfinished research contract; below it up to three containment
--               warnings (maintenance needed, critical, breach), most urgent first
--
-- The centre of the screen stays clear. Both clusters scale with the screen and the
-- HudScale setting (Hud.scaled). Labels are only written when their text changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Equipment = require(Shared.Equipment)
local Components = require(script.Parent.Parent.Ui.Components)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local HudController = {}

local NetController: any
local registry: { [string]: any }

local C = Theme.Colors
local S = Theme.Space
local make = Components.make
local setIf = Components.setIf
local number = Theme.number

local NEED_TEXT = { Feeding = "FEEDING", Surveillance = "SURVEILLANCE", Power = "POWER" }

local ui: { [string]: any } = {}
local economy: any = nil
local cells = { Count = 0, Capacity = Equipment.Inventory.Capacity }
local tutorial: any = nil
local dashboard: any = nil

---------------------------------------------------------------------------
-- Status cluster (top right)
---------------------------------------------------------------------------

local function buildStatus(screen: ScreenGui)
	local frame: Frame = make("Frame", {
		Name = "Status",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -S.M, 0, S.M),
		Size = UDim2.fromOffset(268, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = screen,
	})
	Hud.scaled(frame)
	make("UIListLayout", {
		Padding = UDim.new(0, S.S),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Parent = frame,
	})

	local card: Frame = make("Frame", {
		Name = "Card",
		Size = UDim2.new(1, 0, 0, 104),
		BackgroundColor3 = C.Surface,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Parent = frame,
	})
	Components.corner(card)
	Components.stroke(card, C.Edge).Transparency = 0.3
	Components.padding(card, S.S, S.M)
	Components.label(card, {
		Text = "RESEARCH CREDITS",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Size = UDim2.new(1, 0, 0, 14),
	})
	ui.Balance = Components.label(card, {
		Text = "--",
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Large,
		Color = C.Amber,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(0.62, 0, 0, 28),
	})
	ui.Income = Components.label(card, {
		Text = "+0 /MIN",
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Label,
		Color = C.Good,
		AlignX = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.62, 0, 0, 20),
		Size = UDim2.new(0.38, 0, 0, 18),
	})
	ui.Rank = Components.label(card, {
		Text = "",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(0.7, 0, 0, 14),
	})
	ui.XpText = Components.label(card, {
		Text = "",
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		AlignX = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.5, 0, 0, 48),
		Size = UDim2.new(0.5, 0, 0, 14),
	})
	ui.Xp = Components.progressBar(card, UDim2.new(1, 0, 0, 5), UDim2.fromOffset(0, 66))
	ui.Cells = Components.label(card, {
		Text = "",
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Small,
		Position = UDim2.fromOffset(0, 76),
		Size = UDim2.new(1, 0, 0, 14),
	})

	-- Menu: two rows of two touch-sized buttons.
	local menu: Frame = make("Frame", {
		Name = "Menu",
		Size = UDim2.new(1, 0, 0, Theme.TouchTarget * 2 + S.XS),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = frame,
	})
	make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -S.XS / 2, 0, Theme.TouchTarget),
		CellPadding = UDim2.fromOffset(S.XS, S.XS),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = menu,
	})
	local function menuButton(text: string, order: number, onClick: () -> ())
		local b = Components.button(menu, { Text = text, Order = order, Name = text })
		b.Instance.BackgroundTransparency = 0.1
		b.Activated:Connect(onClick)
		return b
	end
	menuButton("TERMINAL [T]", 1, function()
		registry.EconomyController:Toggle()
	end)
	menuButton("CELLS [B]", 2, function()
		registry.InventoryController:Toggle()
	end)
	menuButton("CONTROL [C]", 3, function()
		registry.ContainmentController:Toggle()
	end)
	menuButton("SETTINGS", 4, function()
		registry.ProfileController:ToggleSettings()
	end)
end

local function renderStatus()
	if economy then
		setIf(ui.Balance, "Text", number(economy.Balance))
		setIf(ui.Income, "Text", `+{number(economy.IncomePerMinute)} /MIN`)
		local r = economy.Research
		if r then
			setIf(ui.Rank, "Text", string.upper(r.RankName))
			local nextXp = r.NextXp
			setIf(ui.XpText, "Text", if nextXp then `{number(r.Xp)} / {number(nextXp)} XP` else `{number(r.Xp)} XP`)
			ui.Xp:Set(if nextXp then (r.Xp - r.RankXp) / math.max(1, nextXp - r.RankXp) else 1)
		end
	end
	setIf(
		ui.Cells,
		"Text",
		`CELLS {cells.Count} / {cells.Capacity}{if cells.Count >= cells.Capacity then "  FULL" else ""}`
	)
	setIf(ui.Cells, "TextColor3", if cells.Count >= cells.Capacity then C.Warn else C.Text)
end

---------------------------------------------------------------------------
-- Objective and warnings (top left)
---------------------------------------------------------------------------

local function buildObjective(screen: ScreenGui)
	local frame: Frame = make("Frame", {
		Name = "Objective",
		Position = UDim2.fromOffset(S.M, 60), -- below the Roblox top bar buttons
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = screen,
	})
	Hud.scaled(frame)
	make("UIListLayout", { Padding = UDim.new(0, S.XS), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })

	local card: Frame = make("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.Surface,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Parent = frame,
	})
	Components.corner(card)
	Components.stroke(card, C.Edge).Transparency = 0.3
	make("Frame", {
		Name = "Accent",
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = C.Amber,
		BorderSizePixel = 0,
		Parent = card,
	})
	local inner: Frame = make("Frame", {
		Name = "Inner",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = card,
	})
	Components.padding(inner, S.S, S.M)
	make("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = inner })
	ui.ObjectiveHeader = Components.label(inner, {
		Text = "OBJECTIVE",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		Color = C.Amber,
		Order = 1,
		Size = UDim2.new(1, 0, 0, 14),
	})
	ui.ObjectiveTitle = Components.label(inner, {
		Font = Theme.Fonts.Strong,
		Order = 2,
		Size = UDim2.new(1, 0, 0, 18),
	})
	ui.ObjectiveText = Components.label(inner, {
		Wrap = true,
		AutoY = true,
		TextSize = Theme.TextSize.Label,
		Color = C.Dim,
		Order = 3,
		Size = UDim2.fromScale(1, 0),
	})
	ui.ObjectiveBar = Components.progressBar(inner, UDim2.new(1, 0, 0, 4))
	ui.ObjectiveBar.Instance.LayoutOrder = 4
	local actions = Components.row(inner, 30, S.XS, 5)
	ui.ObjectiveActions = actions
	local skip = Components.button(actions, {
		Text = "SKIP TUTORIAL",
		Variant = "Ghost",
		Size = UDim2.fromOffset(130, 28),
		TextSize = Theme.TextSize.Small,
	})
	skip.Activated:Connect(function()
		Components.confirm(Hud.screen(), {
			Title = "SKIP TUTORIAL?",
			Text = "The guided introduction will not show again. You can restart it from SETTINGS.",
			ConfirmText = "SKIP",
		}, function()
			NetController:Fire("TutorialAction", "Skip")
		end)
	end)
	ui.Card = card

	local warnings: Frame = make("Frame", {
		Name = "Warnings",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = frame,
	})
	make("UIListLayout", { Padding = UDim.new(0, S.XS), SortOrder = Enum.SortOrder.LayoutOrder, Parent = warnings })
	ui.Warnings = {}
	for i = 1, 3 do
		local w: Frame = make("Frame", {
			Name = "Warning" .. i,
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = C.Surface,
			BackgroundTransparency = 0.12,
			BorderSizePixel = 0,
			LayoutOrder = i,
			Visible = false,
			Parent = warnings,
		})
		Components.corner(w)
		local edge = Components.stroke(w, C.Warn)
		local text = Components.label(w, {
			Font = Theme.Fonts.Strong,
			TextSize = Theme.TextSize.Label,
			Position = UDim2.fromOffset(S.M, 0),
			Size = UDim2.new(1, -S.M * 2, 1, 0),
		})
		ui.Warnings[i] = { Frame = w, Edge = edge, Text = text }
	end
end

local function nextContract(): (any, any)
	local research = economy and economy.Research
	if research == nil or typeof(research.Contracts) ~= "table" then
		return nil, nil
	end
	for _, c in research.Contracts do
		if not c.Done then
			for _, def in EconomyConfig.Contracts do
				if def.Id == c.Id then
					return def, c
				end
			end
		end
	end
	return nil, nil
end

local function renderObjective()
	local hints = Theme.Settings.ShowHints
	if tutorial and tutorial.Active then
		setIf(ui.Card, "Visible", true)
		setIf(ui.ObjectiveHeader, "Text", `TUTORIAL  {tutorial.Step} / {tutorial.Count}`)
		setIf(ui.ObjectiveTitle, "Text", tutorial.Title)
		setIf(ui.ObjectiveText, "Text", tutorial.Text)
		setIf(ui.ObjectiveText, "Visible", hints)
		ui.ObjectiveBar:Set((tutorial.Step - 1) / math.max(1, tutorial.Count))
		setIf(ui.ObjectiveBar.Instance, "Visible", true)
		setIf(ui.ObjectiveActions, "Visible", true)
		return
	end
	setIf(ui.ObjectiveActions, "Visible", false)
	local def, progress = nextContract()
	if def == nil then
		setIf(ui.Card, "Visible", economy ~= nil)
		setIf(ui.ObjectiveHeader, "Text", "OBJECTIVE")
		setIf(ui.ObjectiveTitle, "Text", "All contracts complete")
		setIf(ui.ObjectiveText, "Text", "Keep your chambers stable and expand the facility.")
		setIf(ui.ObjectiveText, "Visible", hints)
		setIf(ui.ObjectiveBar.Instance, "Visible", false)
		return
	end
	local target = math.max(1, def.Target)
	local value = math.min(target, tonumber(progress.Progress) or 0)
	setIf(ui.Card, "Visible", true)
	setIf(ui.ObjectiveHeader, "Text", "CONTRACT")
	setIf(ui.ObjectiveTitle, "Text", string.upper(def.Title))
	local shown = if def.Event == "SecureSeconds"
		then `{math.floor(value / 60)}:{string.format("%02d", value % 60)} / {math.floor(target / 60)}:00`
		else `{value} / {target}`
	setIf(ui.ObjectiveText, "Text", `{def.Description}  ({shown})`)
	setIf(ui.ObjectiveText, "Visible", hints)
	ui.ObjectiveBar:Set(value / target)
	setIf(ui.ObjectiveBar.Instance, "Visible", true)
end

local URGENCY = { Breached = 3, Critical = 2, Need = 1 }

local function renderWarnings()
	local list = {}
	local chambers = if dashboard and typeof(dashboard.Chambers) == "table" then dashboard.Chambers else {}
	for _, c in chambers do
		local def = AnomalyDefinitions.get(tostring(c.AnomalyId or ""))
		local name = if def then string.upper(def.DisplayName) else "ANOMALY"
		if c.State == "Breached" then
			table.insert(
				list,
				{ U = URGENCY.Breached, Text = `BREACH  CHAMBER {c.Slot}: {name} LOOSE`, Color = C.Danger }
			)
		elseif c.Status == "Critical" then
			table.insert(list, {
				U = URGENCY.Critical,
				Text = `CRITICAL  CHAMBER {c.Slot}: {c.Stability}%`,
				Color = Theme.Status.Critical,
			})
		elseif c.NeedActive then
			table.insert(list, {
				U = URGENCY.Need,
				Text = `CHAMBER {c.Slot} NEEDS {NEED_TEXT[c.Need] or "MAINTENANCE"}`,
				Color = C.Warn,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.U > b.U
	end)
	for i, w in ui.Warnings do
		local item = list[i]
		setIf(w.Frame, "Visible", item ~= nil)
		if item then
			setIf(w.Text, "Text", item.Text)
			setIf(w.Text, "TextColor3", item.Color)
			setIf(w.Edge, "Color", item.Color)
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function HudController:Init(reg: { [string]: any })
	registry = reg
	NetController = reg.NetController
end

function HudController:Start()
	local screen = Hud.screen()
	buildStatus(screen)
	buildObjective(screen)
	renderStatus()
	renderObjective()
	renderWarnings()

	registry.EconomyController:OnUpdate(function(state: any)
		economy = state
		renderStatus()
		renderObjective()
	end)
	NetController:On("InventoryUpdate", function(data: any)
		if typeof(data) == "table" and typeof(data.Items) == "table" then
			cells.Count = #data.Items
			cells.Capacity = tonumber(data.Capacity) or cells.Capacity
			renderStatus()
		end
	end)
	NetController:On("ContainmentDashboard", function(data: any)
		if typeof(data) == "table" then
			dashboard = data
			renderWarnings()
		end
	end)
	NetController:On("TutorialUpdate", function(data: any)
		if typeof(data) == "table" then
			local first = tutorial == nil
			tutorial = data
			renderObjective()
			if data.Active and not first then
				Hud.toast(`NEXT: {tostring(data.Title)}`, C.Amber, 3)
			elseif data.Done and not first and not data.Active then
				Hud.toast(if data.Skipped then "TUTORIAL SKIPPED" else "TUTORIAL COMPLETE", C.Good, 4)
			end
		end
	end)
	Theme.SettingsChanged:Connect(renderObjective)
	-- Tutorial "shop" step: opening the shop at the terminal.
	registry.EconomyController:OnOpened(function(tab: string)
		if tab == "Shop" and tutorial and tutorial.Active and tutorial.Step == tutorial.Count then
			NetController:Fire("TutorialAction", "OpenedShop")
		end
	end)
end

return HudController
