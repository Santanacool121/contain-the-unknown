--!strict
-- Facility terminal (Phase 5, rebuilt in Phase 6). Presentation only: every number
-- comes from the server (EconomyUpdate); the only request is PurchaseUpgrade(id),
-- which the server validates (price, ownership, prerequisites, being at home).
--
-- One window with tabs:
--   SHOP       list of upgrades + detail (description, benefits, price, ownership,
--              prerequisites, funds). Expensive purchases (Theme.ConfirmAbove) ask
--              for confirmation first.
--   CONTRACTS  research contracts with progress and rewards
--   ARCHIVE    anomaly archive: list + detail with a 3D preview, rarity, danger,
--              behaviour, containment requirements, research value, income.
--              Undiscovered anomalies are CLASSIFIED entries: no name, picture or
--              data until the player has discovered them.
--   RESEARCH   rank, XP, income and lifetime earnings
--
-- Rows are built once and updated in place (setIf); nothing is rebuilt on updates.
-- Opened from the HUD menu, the T key, or the local prompts on the player's own
-- shop and research terminals. The HUD itself lives in HudController.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Equipment = require(Shared.Equipment)
local ZoneAccess = require(Shared.ZoneAccess)
local Keys = require(Shared.Keys)
local Components = require(script.Parent.Parent.Ui.Components)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local EconomyController = {}

local player = Players.LocalPlayer
local NetController: any

local C = Theme.Colors
local S = Theme.Space
local make = Components.make
local setIf = Components.setIf
local number = Theme.number

-- How each species is kept (mirrors the server's containment requirements; text only).
local CARE = {
	Blob = {
		Need = "FEEDING",
		Device = "Feeding hatch",
		Behaviour = "Timid. Flees from people and is harmless if it escapes.",
	},
	Watcher = {
		Need = "SURVEILLANCE",
		Device = "Surveillance panel",
		Behaviour = "Freezes while watched; hurts people who look away from it.",
	},
	Void = {
		Need = "POWER",
		Device = "Stabilizer terminal",
		Behaviour = "Pulses that disrupt equipment and hurt people nearby.",
	},
	Shade = {
		Need = "LIGHTING",
		Device = "Lighting panel",
		Behaviour = "Shuns light. Creeps close in the dark; a scanner lamp aimed at it drives it back.",
	},
	Shard = {
		Need = "CRYSTAL REMOVAL",
		Device = "Crystal growths",
		Behaviour = "Slow. Grows crystals where it rests and fires splinters that knock out scanners.",
	},
	Mimic = {
		Need = "IDENTITY CHECK",
		Device = "Identity scanner",
		Behaviour = "Poses as research staff. Revealed by holding a scanner on it; then it flees and blinks away.",
	},
	Echo = {
		Need = "SOUND SUPPRESSION",
		Device = "Sound suppressor",
		Behaviour = "Projects false signals and throws its voice. Hold the scanner on a signal: false ones dissolve, the real one is revealed.",
	},
	Colossus = {
		Need = "STRUCTURAL INTEGRITY",
		Device = "Integrity panel, then the cracks",
		Behaviour = "Slow but enormous. Raises its arms before each ground slam: step out of the glowing ring. Needs Reinforced Containment.",
	},
	Eclipse = {
		Need = "ENERGY RECALIBRATION",
		Device = "Energy console",
		Behaviour = "Floats at a distance. Its corona dims before it blacks out the lights and your scanner; it swells before a flare: step out of the ring. Needs Backup Power.",
	},
	Unknown = {
		Need = "REALITY STABILISATION",
		Device = "Integrity panel, energy console, then the tears",
		Behaviour = "Three attacks, each shown on the ground first: a ring under you, bands from its body, or space caving in around it. Needs Reinforced Containment and Backup Power.",
	},
}

-- "Blackwood" -> display name, from the shared zone list.
local function zoneNames(def: any): string
	local names = {}
	for _, id in def.Spawn.Zones do
		local zone = ZoneAccess.get(id)
		table.insert(names, if zone then zone.DisplayName else id)
	end
	return table.concat(names, ", ")
end

local function dateOf(seconds: number?): string
	if seconds == nil or seconds <= 0 then
		return "unknown"
	end
	return os.date("%Y-%m-%d", seconds) :: string
end

type State = {
	Balance: number,
	Earned: number,
	IncomePerMinute: number,
	Owned: { string },
	Research: any,
}

local state: State = { Balance = 0, Earned = 0, IncomePerMinute = 0, Owned = {}, Research = nil }
local window: Components.Window
local tabs: Components.Tabs
local pages: { [string]: Frame } = {}
local updaters: { [string]: () -> () } = {}
local openedListeners: { (string) -> () } = {}

local function owns(id: string): boolean
	return table.find(state.Owned, id) ~= nil
end

local function discovered(id: string): boolean
	local research = state.Research
	return research ~= nil and typeof(research.Discovered) == "table" and table.find(research.Discovered, id) ~= nil
end

-- A two-column page: scrolling list on the left, detail panel on the right.
local function splitPage(parent: Frame): (ScrollingFrame, Frame)
	local list = Components.list(parent, UDim2.new(0.42, -S.S / 2, 1, 0))
	local detail: Frame = make("Frame", {
		Name = "Detail",
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Position = UDim2.new(0.42, S.S / 2, 0, 0),
		Size = UDim2.new(0.58, -S.S / 2, 1, 0),
		Parent = parent,
	})
	Components.corner(detail)
	Components.stroke(detail, C.Edge).Transparency = 0.4
	return list, detail
end

-- A selectable list row with a title, a right-aligned value and a subtitle.
type Row = { Button: TextButton, Title: TextLabel, Value: TextLabel, Sub: TextLabel, Edge: UIStroke }

local function listRow(list: ScrollingFrame, order: number): Row
	local b: TextButton = make("TextButton", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = C.Panel,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Text = "",
		LayoutOrder = order,
		Parent = list,
	})
	Components.corner(b)
	local edge = Components.stroke(b, C.Edge)
	edge.Transparency = 0.5
	local title = Components.label(b, {
		Name = "Title",
		Font = Theme.Fonts.Strong,
		Position = UDim2.fromOffset(S.M, 8),
		Size = UDim2.new(0.65, -S.M, 0, 18),
	})
	local value = Components.label(b, {
		Name = "Value",
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Label,
		AlignX = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.65, 0, 0, 8),
		Size = UDim2.new(0.35, -S.M, 0, 18),
	})
	local sub = Components.label(b, {
		Name = "Sub",
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Position = UDim2.fromOffset(S.M, 28),
		Size = UDim2.new(1, -S.M * 2, 0, 16),
	})
	return { Button = b, Title = title, Value = value, Sub = sub, Edge = edge }
end

local function selectRow(rows: { [string]: Row }, id: string)
	for key, row in rows do
		setIf(row.Button, "BackgroundColor3", if key == id then C.Raised else C.Panel)
		setIf(row.Edge, "Color", if key == id then C.Amber else C.Edge)
		setIf(row.Edge, "Transparency", if key == id then 0 else 0.5)
	end
end

-- Detail panel contents: a vertical stack.
local function detailStack(detail: Frame): ScrollingFrame
	local stack = Components.list(detail, UDim2.new(1, -S.M * 2, 1, -S.M * 2), UDim2.fromOffset(S.M, S.M), S.S)
	return stack
end

local function section(parent: Instance, text: string, order: number): TextLabel
	return Components.label(parent, {
		Text = text,
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		Color = C.Amber,
		Order = order,
		Size = UDim2.new(1, 0, 0, 16),
	})
end

---------------------------------------------------------------------------
-- SHOP
---------------------------------------------------------------------------

local function benefitsOf(upgrade: any): { string }
	local out = {}
	if upgrade.ChannelMultiplier then
		table.insert(out, `Capture time -{math.floor((1 - upgrade.ChannelMultiplier) * 100 + 0.5)}%`)
	end
	if upgrade.Capacity then
		table.insert(out, `Carry {upgrade.Capacity} captured anomalies`)
	end
	if upgrade.DecayMultiplier then
		table.insert(out, `Stability drains {math.floor((1 - upgrade.DecayMultiplier) * 100 + 0.5)}% slower`)
	end
	if upgrade.NeedIntervalMultiplier then
		for key, m in upgrade.NeedIntervalMultiplier do
			table.insert(out, `{key} maintenance needed {math.floor((1 - 1 / m) * 100 + 0.5)}% less often`)
		end
	end
	if upgrade.DisruptionMultiplier then
		table.insert(out, `Equipment disruption {math.floor((1 - upgrade.DisruptionMultiplier) * 100 + 0.5)}% shorter`)
	end
	if upgrade.NeedDecayMultiplier then
		for key, m in upgrade.NeedDecayMultiplier do
			table.insert(out, `{key} need drain {math.floor((1 - m) * 100 + 0.5)}% slower`)
		end
	end
	if upgrade.NeedIntervalAll then
		table.insert(
			out,
			`Every anomaly needs maintenance {math.floor((1 - 1 / upgrade.NeedIntervalAll) * 100 + 0.5)}% less often`
		)
	end
	if upgrade.RangeMultiplier then
		table.insert(
			out,
			`Capture range +{math.floor((upgrade.RangeMultiplier - 1) * 100 + 0.5)}% for {table.concat(
				upgrade.RangeRarities or {},
				" and "
			)} anomalies`
		)
	end
	if upgrade.ResearchBonus then
		table.insert(
			out,
			`Research income +{math.floor(upgrade.ResearchBonus * 100 + 0.5)}% (level {upgrade.Level} of {upgrade.Levels})`
		)
		table.insert(
			out,
			`Total with this level: +{math.floor(upgrade.ResearchBonus * upgrade.Level * 100 + 0.5)}% (at most +{math.floor(
				EconomyConfig.MaxResearchBonus * 100 + 0.5
			)}%)`
		)
	end
	if upgrade.Slot then
		table.insert(out, `Builds containment chamber {upgrade.Slot}`)
	end
	return out
end

-- Phase 7E: a series (Applied Research) is one shop row that shows its next level.
-- rowId is the upgrade id, or the series name for a series.
local function rowIdOf(upgrade: any): string
	return upgrade.Series or upgrade.Id
end

local function rowUpgrade(rowId: string): any
	local single = EconomyConfig.upgrade(rowId)
	if single then
		return single
	end
	local last
	for _, upgrade in EconomyConfig.Upgrades do
		if upgrade.Series == rowId then
			last = upgrade
			if not owns(upgrade.Id) then
				return upgrade
			end
		end
	end
	return last
end

local function buildShop(page: Frame)
	local list, detail = splitPage(page)
	local rows: { [string]: Row } = {}
	local selected = EconomyConfig.Upgrades[1].Id

	local stack = detailStack(detail)
	local name = Components.label(stack, { Font = Theme.Fonts.Strong, TextSize = Theme.TextSize.Title, Order = 1 })
	local chips = Components.row(stack, 24, S.XS, 2)
	local categoryChip = Components.chip(chips, "", C.Dim, 1)
	local ownedChip = Components.chip(chips, "INSTALLED", C.Good, 2)
	local desc = Components.label(stack, { Wrap = true, AutoY = true, Order = 3, Size = UDim2.fromScale(1, 0) })
	section(stack, "BENEFITS", 4)
	local benefits =
		Components.label(stack, { Wrap = true, AutoY = true, Order = 5, Color = C.Text, Size = UDim2.fromScale(1, 0) })
	section(stack, "REQUIREMENTS", 6)
	local requires = Components.label(stack, { Wrap = true, AutoY = true, Order = 7, Size = UDim2.fromScale(1, 0) })
	local priceRow = Components.row(stack, 32, S.S, 8)
	Components.label(priceRow, {
		Text = "PRICE",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Size = UDim2.fromOffset(50, 20),
		Order = 1,
	})
	local price = Components.label(priceRow, {
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Value,
		Color = C.Amber,
		Size = UDim2.new(1, -60, 0, 28),
		Order = 2,
	})
	local funds = Components.label(stack, { TextSize = Theme.TextSize.Small, Order = 9, Color = C.Dim })
	local buy = Components.button(stack, {
		Text = "BUY",
		Variant = "Primary",
		Size = UDim2.new(1, 0, 0, Theme.TouchTarget + 4),
		Order = 10,
	})
	local note = Components.label(stack, {
		Text = "Purchases are made inside your own facility and are saved to your profile.",
		Wrap = true,
		AutoY = true,
		TextSize = Theme.TextSize.Small,
		Color = C.Faint,
		Order = 11,
		Size = UDim2.fromScale(1, 0),
	})
	note.Name = "Note"

	local order = 0
	for _, category in { "Equipment", "Facility", "Research" } do
		order += 1
		local header = section(list, string.upper(category), order)
		header.Size = UDim2.new(1, 0, 0, 22)
		for _, upgrade in EconomyConfig.Upgrades do
			local rowId = rowIdOf(upgrade)
			if upgrade.Category ~= category or rows[rowId] then
				continue
			end
			order += 1
			local row = listRow(list, order)
			row.Title.Text = if upgrade.Series then "Applied Research" else upgrade.Name
			rows[rowId] = row
			row.Button.Activated:Connect(function()
				selected = rowId
				updaters.Shop()
			end)
		end
	end

	local function purchase(upgrade: any)
		NetController:Fire("PurchaseUpgrade", upgrade.Id)
	end
	buy.Activated:Connect(function()
		local upgrade = rowUpgrade(selected)
		if upgrade == nil or owns(upgrade.Id) then
			return
		end
		local locked = upgrade.Requires and not owns(upgrade.Requires)
		if locked then
			Hud.toast("INSTALL " .. string.upper(EconomyConfig.upgrade(upgrade.Requires).Name) .. " FIRST", C.Warn, 3)
			return
		end
		if state.Balance < upgrade.Price then
			Hud.toast(`NOT ENOUGH CREDITS: {number(upgrade.Price - state.Balance)} CR MORE NEEDED`, C.Warn, 3)
			return
		end
		if upgrade.Price >= Theme.ConfirmAbove then
			Components.confirm(Hud.screen(), {
				Title = "CONFIRM PURCHASE",
				Text = `Install {upgrade.Name} for {number(upgrade.Price)} CR?\nBalance after purchase: {number(
					state.Balance - upgrade.Price
				)} CR`,
				ConfirmText = `BUY {number(upgrade.Price)} CR`,
			}, function()
				purchase(upgrade)
			end)
		else
			purchase(upgrade)
		end
	end)

	updaters.Shop = function()
		for rowId, row in rows do
			local upgrade = rowUpgrade(rowId)
			local id = upgrade.Id
			local locked = upgrade.Requires and not owns(upgrade.Requires)
			if upgrade.Series then
				setIf(row.Title, "Text", if owns(id) then "Applied Research (complete)" else upgrade.Name)
			end
			if owns(id) then
				setIf(row.Value, "Text", "INSTALLED")
				setIf(row.Value, "TextColor3", C.Good)
				setIf(row.Sub, "Text", "Active on your profile")
			elseif locked then
				setIf(row.Value, "Text", "LOCKED")
				setIf(row.Value, "TextColor3", C.Faint)
				setIf(row.Sub, "Text", "Requires " .. EconomyConfig.upgrade(upgrade.Requires).Name)
			else
				setIf(row.Value, "Text", `{number(upgrade.Price)} CR`)
				setIf(row.Value, "TextColor3", if state.Balance >= upgrade.Price then C.Amber else C.Dim)
				setIf(row.Sub, "Text", if state.Balance >= upgrade.Price then "Available" else "Insufficient credits")
			end
		end
		selectRow(rows, selected)

		local upgrade = rowUpgrade(selected)
		local isOwned = owns(upgrade.Id)
		local locked = upgrade.Requires ~= nil and not owns(upgrade.Requires)
		setIf(name, "Text", upgrade.Name)
		setIf(categoryChip, "Text", string.upper(upgrade.Category))
		setIf(ownedChip, "Visible", isOwned)
		setIf(desc, "Text", upgrade.Description)
		local lines = {}
		for _, line in benefitsOf(upgrade) do
			table.insert(lines, "•  " .. line)
		end
		setIf(benefits, "Text", table.concat(lines, "\n"))
		if upgrade.Requires then
			local req = EconomyConfig.upgrade(upgrade.Requires)
			setIf(requires, "Text", `{req.Name} {if owns(req.Id) then "(installed)" else "(not installed)"}`)
			setIf(requires, "TextColor3", if owns(req.Id) then C.Good else C.Warn)
		else
			setIf(requires, "Text", "None")
			setIf(requires, "TextColor3", C.Dim)
		end
		setIf(price, "Text", `{number(upgrade.Price)} CR`)
		local short = upgrade.Price - state.Balance
		if isOwned then
			setIf(funds, "Text", "Already installed.")
			setIf(funds, "TextColor3", C.Good)
			buy:SetText("INSTALLED")
			buy:SetEnabled(false)
		elseif locked then
			setIf(funds, "Text", "Install the required upgrade first.")
			setIf(funds, "TextColor3", C.Warn)
			buy:SetText("LOCKED")
			buy:SetEnabled(false)
		elseif short > 0 then
			setIf(funds, "Text", `Balance {number(state.Balance)} CR  -  {number(short)} CR short`)
			setIf(funds, "TextColor3", C.Warn)
			buy:SetText("INSUFFICIENT CREDITS")
			buy:SetEnabled(false)
		else
			setIf(funds, "Text", `Balance {number(state.Balance)} CR  -  after purchase {number(-short)} CR`)
			setIf(funds, "TextColor3", C.Dim)
			buy:SetText(if upgrade.Price >= Theme.ConfirmAbove then "BUY..." else "BUY")
			buy:SetEnabled(true)
		end
	end
end

---------------------------------------------------------------------------
-- CONTRACTS
---------------------------------------------------------------------------

local function buildContracts(page: Frame)
	local list = Components.list(page, UDim2.fromScale(1, 1), nil, S.S)
	type ContractRow = { Title: TextLabel, Reward: TextLabel, Bar: Components.ProgressBar, Status: TextLabel }
	local rows: { [string]: ContractRow } = {}
	for i, contract in EconomyConfig.Contracts do
		local card: Frame = make("Frame", {
			Name = contract.Id,
			Size = UDim2.new(1, 0, 0, 86),
			BackgroundColor3 = C.Panel,
			BorderSizePixel = 0,
			LayoutOrder = i,
			Parent = list,
		})
		Components.corner(card)
		local title = Components.label(card, {
			Text = string.upper(contract.Title),
			Font = Theme.Fonts.Strong,
			Position = UDim2.fromOffset(S.M, 8),
			Size = UDim2.new(1, -170, 0, 18),
		})
		local reward = Components.label(card, {
			Text = `+{number(contract.Reward)} CR  +{contract.Xp} XP`,
			Font = Theme.Fonts.Mono,
			TextSize = Theme.TextSize.Label,
			Color = C.Amber,
			AlignX = Enum.TextXAlignment.Right,
			Position = UDim2.new(1, -160, 0, 8),
			Size = UDim2.fromOffset(148, 18),
		})
		Components.label(card, {
			Text = contract.Description,
			TextSize = Theme.TextSize.Small,
			Color = C.Dim,
			Position = UDim2.fromOffset(S.M, 28),
			Size = UDim2.new(1, -S.M * 2, 0, 16),
		})
		local bar = Components.progressBar(card, UDim2.new(1, -S.M * 2, 0, 8), UDim2.fromOffset(S.M, 52))
		local status = Components.label(card, {
			TextSize = Theme.TextSize.Small,
			Font = Theme.Fonts.Mono,
			Position = UDim2.fromOffset(S.M, 64),
			Size = UDim2.new(1, -S.M * 2, 0, 16),
		})
		rows[contract.Id] = { Title = title, Reward = reward, Bar = bar, Status = status }
	end
	updaters.Contracts = function()
		local progress = {}
		if state.Research and typeof(state.Research.Contracts) == "table" then
			for _, c in state.Research.Contracts do
				progress[c.Id] = c
			end
		end
		for _, contract in EconomyConfig.Contracts do
			local row = rows[contract.Id]
			local p = progress[contract.Id] or { Progress = 0, Done = false }
			local target = math.max(1, contract.Target)
			local value = math.min(target, tonumber(p.Progress) or 0)
			row.Bar:Set(value / target, if p.Done then C.Good else C.Amber)
			local shown = if contract.Event == "SecureSeconds"
				then `{math.floor(value / 60)}:{string.format("%02d", value % 60)} / {math.floor(target / 60)}:00`
				else `{value} / {target}`
			setIf(row.Status, "Text", if p.Done then "COMPLETE - REWARD PAID" else shown)
			setIf(row.Status, "TextColor3", if p.Done then C.Good else C.Dim)
			setIf(row.Title, "TextColor3", if p.Done then C.Good else C.Text)
		end
	end
end

---------------------------------------------------------------------------
-- ARCHIVE
---------------------------------------------------------------------------

local previewModel: Model? = nil

local function showPreview(viewport: ViewportFrame, camera: Camera, anomalyId: string?)
	if previewModel then
		previewModel:Destroy()
		previewModel = nil
	end
	local folder = ReplicatedStorage:FindFirstChild("AnomalyPreviews")
	local source = if anomalyId and folder then folder:FindFirstChild(anomalyId) else nil
	if source == nil or not source:IsA("Model") then
		return
	end
	local model = source:Clone()
	model.Parent = viewport
	previewModel = model
	local cf, size = model:GetBoundingBox()
	local radius = math.max(size.X, size.Y, size.Z)
	camera.FieldOfView = 40
	camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(radius * 0.9, radius * 0.45, -radius * 1.5), cf.Position)
end

local function buildArchive(page: Frame)
	local list, detail = splitPage(page)
	local rows: { [string]: Row } = {}
	local selected = AnomalyDefinitions.List[1].Id

	local viewport: ViewportFrame = make("ViewportFrame", {
		Name = "Preview",
		BackgroundColor3 = C.Surface,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(S.M, S.M),
		Size = UDim2.new(1, -S.M * 2, 0, 150),
		Ambient = Color3.fromRGB(150, 150, 150),
		LightColor = Color3.fromRGB(255, 240, 220),
		LightDirection = Vector3.new(-1, -1, -0.5),
		Parent = detail,
	})
	Components.corner(viewport)
	local camera = make("Camera", { Parent = viewport })
	viewport.CurrentCamera = camera
	local classified = Components.label(viewport, {
		Text = "CLASSIFIED",
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Large,
		Color = C.Classified,
		AlignX = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
	})

	local stack =
		Components.list(detail, UDim2.new(1, -S.M * 2, 1, -150 - S.M * 3), UDim2.fromOffset(S.M, 150 + S.M * 2), S.S)
	local name = Components.label(stack, { Font = Theme.Fonts.Strong, TextSize = Theme.TextSize.Title, Order = 1 })
	local chips = Components.row(stack, 24, S.XS, 2)
	local rarityChip = Components.chip(chips, "", C.Dim, 1)
	local dangerChip = Components.chip(chips, "", C.Dim, 2)
	local needChip = Components.chip(chips, "", C.Info, 3)
	local desc = Components.label(stack, { Wrap = true, AutoY = true, Order = 3, Size = UDim2.fromScale(1, 0) })
	section(stack, "BEHAVIOUR", 4)
	local behaviour = Components.label(stack, { Wrap = true, AutoY = true, Order = 5, Size = UDim2.fromScale(1, 0) })
	section(stack, "CONTAINMENT", 6)
	local care = Components.label(stack, { Wrap = true, AutoY = true, Order = 7, Size = UDim2.fromScale(1, 0) })
	section(stack, "FIELD DATA", 8)
	local field = Components.label(stack, { Wrap = true, AutoY = true, Order = 9, Size = UDim2.fromScale(1, 0) })
	section(stack, "RESEARCH", 10)
	local research = Components.label(stack, { Wrap = true, AutoY = true, Order = 11, Size = UDim2.fromScale(1, 0) })

	for i, def in AnomalyDefinitions.List do
		local row = listRow(list, i)
		rows[def.Id] = row
		row.Button.Activated:Connect(function()
			selected = def.Id
			updaters.Archive()
		end)
	end

	local shownPreview: string? = nil
	updaters.Archive = function()
		for id, row in rows do
			local def = AnomalyDefinitions.get(id)
			if discovered(id) then
				setIf(row.Title, "Text", string.upper(def.DisplayName))
				setIf(row.Title, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
				setIf(row.Value, "Text", id)
				setIf(row.Value, "TextColor3", C.Dim)
				setIf(
					row.Sub,
					"Text",
					`{string.upper(def.Rarity)}  /  DANGER {AnomalyDefinitions.dangerLabel(def.DangerLevel)}`
				)
			else
				setIf(row.Title, "Text", "CLASSIFIED")
				setIf(row.Title, "TextColor3", C.Classified)
				setIf(row.Value, "Text", id)
				setIf(row.Value, "TextColor3", C.Faint)
				setIf(row.Sub, "Text", "Not yet discovered")
			end
		end
		selectRow(rows, selected)

		local def = AnomalyDefinitions.get(selected)
		local known = discovered(selected)
		local want = if known then selected else nil
		if want ~= shownPreview then
			shownPreview = want
			showPreview(viewport, camera, want)
		end
		setIf(classified, "Visible", not known)
		setIf(chips, "Visible", known)
		if not known then
			setIf(name, "Text", `{selected}  CLASSIFIED`)
			setIf(name, "TextColor3", C.Classified)
			setIf(desc, "Text", "No records. Locate and scan this anomaly in the field to open its file.")
			setIf(behaviour, "Text", "[REDACTED]")
			setIf(care, "Text", "[REDACTED]")
			setIf(field, "Text", `Rarity: {string.upper(def.Rarity)}.  Habitat: [REDACTED]`)
			setIf(research, "Text", "[REDACTED]")
			return
		end
		local stats = (state.Research and state.Research.Stats or {})[def.Id] or {}
		local care_ = CARE[def.Key]
		setIf(name, "Text", `{def.Id}  {string.upper(def.DisplayName)}`)
		setIf(name, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
		setIf(rarityChip, "Text", string.upper(def.Rarity))
		setIf(rarityChip, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
		setIf(dangerChip, "Text", "DANGER " .. AnomalyDefinitions.dangerLabel(def.DangerLevel))
		setIf(dangerChip, "TextColor3", if def.DangerLevel >= 3 then C.Danger else C.Warn)
		setIf(needChip, "Text", if care_ then care_.Need else "UNKNOWN")
		setIf(desc, "Text", def.Description)
		setIf(behaviour, "Text", if care_ then care_.Behaviour else def.Containment.Notes)
		local steps = {}
		for i, line in def.Containment.Instructions or {} do
			table.insert(steps, `{i}. {line}`)
		end
		setIf(
			care,
			"Text",
			`{def.Containment.Notes}\n{table.concat(steps, "\n")}`
				.. (if care_ then `\nDevice: {care_.Device}.` else "")
		)
		local tier = def.Capture.ScannerTier or 0
		setIf(
			field,
			"Text",
			`Habitat: {zoneNames(def)}\n`
				.. `Encounters {stats.Encounters or 0}  /  captured {stats.Captures or 0}  /  contained {stats.Contained or 0}\n`
				.. `First sighted: {dateOf(stats.FirstSeen)}\n`
				.. `Capture: {Equipment.ScannerTierNames[tier] or "Scanner"}, difficulty {def.Capture.Difficulty} / 5`
		)
		setIf(
			research,
			"Text",
			`Research value {def.ResearchValue}  -  income {EconomyConfig.Income[def.Key] or 0} CR/min at full stability`
		)
	end
end

---------------------------------------------------------------------------
-- RESEARCH
---------------------------------------------------------------------------

local function buildResearch(page: Frame)
	local stack = Components.list(page, UDim2.fromScale(1, 1), nil, S.S)
	local card: Frame = make("Frame", {
		Name = "Summary",
		Size = UDim2.new(1, 0, 0, 150),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		LayoutOrder = 1,
		Parent = stack,
	})
	Components.corner(card)
	local rank = Components.label(card, {
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Title,
		Color = C.Amber,
		Position = UDim2.fromOffset(S.M, S.M),
		Size = UDim2.new(1, -S.M * 2, 0, 22),
	})
	local bar = Components.progressBar(card, UDim2.new(1, -S.M * 2, 0, 8), UDim2.fromOffset(S.M, 42))
	local xp = Components.label(card, {
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Position = UDim2.fromOffset(S.M, 54),
		Size = UDim2.new(1, -S.M * 2, 0, 16),
	})
	local income = Components.label(card, {
		Font = Theme.Fonts.Mono,
		Color = C.Good,
		Position = UDim2.fromOffset(S.M, 82),
		Size = UDim2.new(1, -S.M * 2, 0, 18),
	})
	local earned = Components.label(card, {
		Font = Theme.Fonts.Mono,
		Position = UDim2.fromOffset(S.M, 104),
		Size = UDim2.new(1, -S.M * 2, 0, 18),
	})
	local archive = Components.label(card, {
		Font = Theme.Fonts.Mono,
		Color = C.Dim,
		Position = UDim2.fromOffset(S.M, 126),
		Size = UDim2.new(1, -S.M * 2, 0, 18),
	})
	section(stack, "EXPLORATION ZONES", 3)
	local zoneRows: { [string]: TextLabel } = {}
	for i, zone in ZoneAccess.Zones do
		zoneRows[zone.Id] = Components.label(stack, {
			Wrap = true,
			AutoY = true,
			Order = 3 + i,
			Size = UDim2.fromScale(1, 0),
		})
	end
	Components.label(stack, {
		Text = "Chamber status, maintenance and emergencies are on the CONTROL dashboard (C).",
		Wrap = true,
		AutoY = true,
		TextSize = Theme.TextSize.Small,
		Color = C.Faint,
		Order = 2,
		Size = UDim2.fromScale(1, 0),
	})
	updaters.Research = function()
		local r = state.Research
		if r then
			setIf(rank, "Text", string.upper(r.RankName))
			local nextXp = r.NextXp
			bar:Set(if nextXp then (r.Xp - r.RankXp) / math.max(1, nextXp - r.RankXp) else 1)
			setIf(
				xp,
				"Text",
				if nextXp
					then `{number(r.Xp)} / {number(nextXp)} XP to next rank`
					else `{number(r.Xp)} XP  -  highest rank`
			)
			setIf(archive, "Text", `ARCHIVE  {#r.Discovered} / {#AnomalyDefinitions.List} anomalies on file`)
			for _, z in r.Zones or {} do
				local zone = ZoneAccess.get(z.Id)
				local label = zoneRows[z.Id]
				if zone == nil or label == nil then
					continue
				end
				local needs = ZoneAccess.describe(z.Missing or {})
				local status = if z.Allowed
					then "OPEN"
					elseif not z.Built and #needs == 0 then "CLEARED - NOT YET SURVEYED"
					elseif not z.Built then "LOCKED - NOT YET SURVEYED"
					else "LOCKED"
				local text = `{string.upper(zone.DisplayName)}  [{status}]\n{zone.Description}`
				if #needs > 0 then
					text ..= `\nRequires: {table.concat(needs, "; ")}`
				end
				setIf(label, "Text", text)
				setIf(label, "TextColor3", if z.Allowed then C.Good elseif #needs == 0 then C.Amber else C.Dim)
			end
		end
		setIf(income, "Text", `RESEARCH INCOME  +{number(state.IncomePerMinute)} CR/MIN`)
		setIf(earned, "Text", `LIFETIME EARNINGS  {number(state.Earned)} CR`)
	end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local TAB_ORDER = { "Shop", "Contracts", "Archive", "Research" }
local TAB_TEXT = { Shop = "SHOP", Contracts = "CONTRACTS", Archive = "ARCHIVE", Research = "RESEARCH" }
local LEGACY_TAB = { Equipment = "Shop", Facility = "Shop", Encyclopedia = "Archive" }

local function refresh()
	if window == nil or not window:IsOpen() then
		return
	end
	local fn = updaters[tabs.Selected]
	if fn then
		fn()
	end
	window.Subtitle.Text = `BALANCE {number(state.Balance)} CR   /   +{number(state.IncomePerMinute)} CR/MIN`
end

local function buildWindow()
	window = Components.window(Hud.screen(), "Terminal", "FACILITY TERMINAL", Vector2.new(860, 580))
	local body = window.Body
	local content: Frame = make("Frame", {
		Name = "Pages",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, Theme.TouchTarget + S.S * 2),
		Size = UDim2.new(1, 0, 1, -(Theme.TouchTarget + S.S * 2)),
		Parent = body,
	})
	local builders = { Shop = buildShop, Contracts = buildContracts, Archive = buildArchive, Research = buildResearch }
	for _, name in TAB_ORDER do
		local page: Frame = make("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = false,
			Parent = content,
		})
		pages[name] = page
		builders[name](page)
	end
	tabs = Components.tabs(body, TAB_ORDER, TAB_TEXT, function(name: string)
		for n, page in pages do
			page.Visible = n == name
		end
		refresh()
		for _, listener in openedListeners do
			task.spawn(listener, name)
		end
	end)
	tabs:Select("Shop")
	window.OnOpened = function()
		refresh()
		for _, listener in openedListeners do
			task.spawn(listener, tabs.Selected)
		end
	end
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
			EconomyController:Open(if kind == "Shop" then "Shop" else "Research")
		end)
	end
end

---------------------------------------------------------------------------
-- Network
---------------------------------------------------------------------------

local updateListeners: { (State) -> () } = {}

local function onUpdate(data: any)
	if typeof(data) ~= "table" then
		return
	end
	state.Balance = tonumber(data.Balance) or 0
	state.Earned = tonumber(data.Earned) or 0
	state.IncomePerMinute = tonumber(data.IncomePerMinute) or 0
	state.Owned = if typeof(data.Owned) == "table" then data.Owned else {}
	state.Research = if typeof(data.Research) == "table" then data.Research else nil
	refresh()
	for _, listener in updateListeners do
		task.spawn(listener, state)
	end
end

local function onFeedback(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	if kind == "Purchased" then
		Hud.toast(
			`INSTALLED: {string.upper(tostring(data.Name))}  -{number(tonumber(data.Price) or 0)} CR`,
			C.Good,
			3.5
		)
	elseif kind == "Refused" then
		Hud.toast(string.upper(tostring(data.Text)), C.Warn, 3)
	elseif kind == "ContractComplete" then
		Hud.toast(
			`CONTRACT COMPLETE: {string.upper(tostring(data.Title))}  +{number(tonumber(data.Reward) or 0)} CR`,
			C.Good,
			4.5
		)
	elseif kind == "RankUp" then
		Hud.toast(`PROMOTED: {string.upper(tostring(data.Name))}`, C.Amber, 5)
	elseif kind == "Discovered" then
		local def = AnomalyDefinitions.get(tostring(data.AnomalyId))
		if def then
			Hud.toast(
				`NEW ARCHIVE ENTRY: {def.Id} {string.upper(def.DisplayName)}`,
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
	buildWindow()
	NetController:On("EconomyUpdate", onUpdate)
	NetController:On("EconomyFeedback", onFeedback)
	ContextActionService:BindAction("CTU_Terminal", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			EconomyController:Toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.T)
	task.spawn(function()
		while true do
			attachTerminalPrompts()
			task.wait(2)
		end
	end)
end

---------------------------------------------------------------------------
-- API (HudController, TutorialController)
---------------------------------------------------------------------------

function EconomyController:Open(tab: string?)
	if tab then
		tabs:Select(LEGACY_TAB[tab] or tab)
	end
	window:Open()
end

function EconomyController:Toggle(tab: string?)
	if window:IsOpen() and (tab == nil or tabs.Selected == tab) then
		window:Close()
	else
		self:Open(tab)
	end
end

function EconomyController:GetState(): State
	return state
end

-- Called with the new state after every EconomyUpdate.
function EconomyController:OnUpdate(listener: (State) -> ())
	table.insert(updateListeners, listener)
end

-- Called with the tab name whenever the terminal is opened or the tab changes.
function EconomyController:OnOpened(listener: (string) -> ())
	table.insert(openedListeners, listener)
end

return EconomyController
