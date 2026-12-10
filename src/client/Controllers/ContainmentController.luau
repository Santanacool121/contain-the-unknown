--!strict
-- Containment, client side. Presentation and input only; the server decides everything.
--
--   * Hides chamber prompts on facilities the player does not own (the server
--     refuses them anyway).
--   * Anomaly chooser: after the owner uses a transfer terminal, pick which captured
--     anomaly to store (ContainmentChoose -> ContainmentStore).
--   * Alerts as toasts; a persistent banner while one of the player's anomalies
--     is loose (emergency recapture objective).
--   * Control room dashboard: chamber cards from ContainmentDashboard, updated in
--     place. Opened from the HUD menu, the C key, or the prompt at the player's own
--     control room console. Works on touch screens (buttons, scale-based layout).
--   * Lights flicker in chambers with a power fault.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Keys = require(Shared.Keys)
local Components = require(script.Parent.Parent.Ui.Components)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local ContainmentController = {}

local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local NetController: any

local STATUS_COLORS = {
	Secure = rgb(110, 220, 120),
	Stable = rgb(110, 190, 230),
	Warning = rgb(230, 180, 50),
	Critical = rgb(240, 110, 50),
	Breach = rgb(235, 60, 50),
	Empty = rgb(110, 110, 100),
}
local NEED_TEXT = {
	Feeding = "FEEDING",
	Surveillance = "CAMERA SURVEILLANCE",
	Power = "POWER STABILISATION",
	Lighting = "LIGHTING REPAIR",
	Crystals = "CRYSTAL REMOVAL",
	Verification = "IDENTITY VERIFICATION",
	Acoustics = "SUPPRESSOR RECALIBRATION",
	Integrity = "STRUCTURAL INTEGRITY CHECK",
	Energy = "ENERGY RECALIBRATION",
	Reality = "REALITY STABILISATION (3 STAGES)",
}

local function defName(anomalyId: any): string
	local def = if typeof(anomalyId) == "string" then AnomalyDefinitions.get(anomalyId) else nil
	return if def then string.upper(def.DisplayName) else "ANOMALY"
end

---------------------------------------------------------------------------
-- Prompts on other players' facilities are hidden locally
---------------------------------------------------------------------------

local function facilityOf(instance: Instance): Instance?
	local current = instance.Parent
	while current do
		if current:HasTag(Keys.Tags.Facility) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function trackPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	local facility = facilityOf(prompt)
	if facility == nil then
		return
	end
	local range = prompt.MaxActivationDistance
	local function refresh()
		local owner = facility:GetAttribute(Keys.Attributes.OwnerUserId)
		-- Phase 7D: during a Containment Crisis maintenance prompts (never the transfer
		-- terminal) work for everyone; the server checks the same rule.
		local assist = ReplicatedStorage:GetAttribute(Keys.Attributes.CrisisAssist) == true
			and prompt:GetAttribute(Keys.Attributes.ChamberDevice) ~= "TransferTerminal"
		prompt.MaxActivationDistance = if owner == player.UserId or assist then range else 0
	end
	refresh()
	facility:GetAttributeChangedSignal(Keys.Attributes.OwnerUserId):Connect(refresh)
	local crisis = ReplicatedStorage:GetAttributeChangedSignal(Keys.Attributes.CrisisAssist):Connect(refresh)
	prompt.Destroying:Connect(function()
		crisis:Disconnect()
	end)
end

---------------------------------------------------------------------------
-- Anomaly chooser
---------------------------------------------------------------------------

local chooser: Frame? = nil

local function closeChooser()
	if chooser then
		chooser:Destroy()
		chooser = nil
	end
end

local function button(parent: Instance, name: string, text: string, color: Color3?): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.new(1, 0, 0, 40)
	b.BackgroundColor3 = rgb(32, 34, 38)
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Hud.Font
	b.TextSize = 16
	b.TextColor3 = color or Hud.Colors.Text
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.Text = "  " .. text
	b.TextTruncate = Enum.TextTruncate.AtEnd
	b.Parent = parent
	return b
end

local function openChooser(data: any)
	closeChooser()
	if typeof(data) ~= "table" or typeof(data.Items) ~= "table" then
		return
	end
	if #data.Items == 0 then
		Hud.toast("NO CAPTURED ANOMALIES TO TRANSFER", Hud.Colors.Bad, 3)
		return
	end
	local screen = Hud.screen()
	local rows = #data.Items + 1
	local panel = Hud.panel(
		screen,
		"ChamberChooser",
		UDim2.new(0.9, 0, 0, 56 + rows * 44),
		UDim2.fromScale(0.5, 0.5),
		Vector2.new(0.5, 0.5)
	)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, math.huge)
	limit.Parent = panel
	Hud.label(
		panel,
		"Title",
		`TRANSFER TO CHAMBER {tostring(data.Slot)}`,
		16,
		UDim2.fromOffset(14, 10),
		UDim2.new(1, -24, 0, 22)
	)
	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(14, 42)
	list.Size = UDim2.new(1, -28, 1, -50)
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i, item in data.Items do
		local def = AnomalyDefinitions.get(tostring(item.AnomalyId))
		if def == nil then
			continue
		end
		local b = button(
			list,
			"Item" .. i,
			string.format(
				"%s %s  [%s / %s]",
				def.Id,
				string.upper(def.DisplayName),
				string.upper(def.Rarity),
				AnomalyDefinitions.dangerLabel(def.DangerLevel)
			),
			AnomalyDefinitions.Rarities[def.Rarity].Color
		)
		b.LayoutOrder = i
		b.Activated:Connect(function()
			closeChooser()
			NetController:Fire("ContainmentStore", data.FacilityId, data.Slot, tostring(item.Uid))
		end)
	end
	local cancel = button(list, "Cancel", "CANCEL", Hud.Colors.Dim)
	cancel.LayoutOrder = 999
	cancel.Activated:Connect(closeChooser)
	chooser = panel
end

---------------------------------------------------------------------------
-- Breach objective banner
---------------------------------------------------------------------------

local banner: Frame? = nil
local loose: { [string]: string } = {} -- uid -> banner line

local function refreshBanner()
	local lines = {}
	for _, line in loose do
		table.insert(lines, line)
	end
	table.sort(lines)
	if #lines == 0 then
		if banner then
			banner:Destroy()
			banner = nil
		end
		return
	end
	if banner == nil then
		local panel = Hud.panel(
			Hud.screen(),
			"BreachObjective",
			UDim2.fromScale(0.9, 0),
			UDim2.new(0.5, 0, 0, 12),
			Vector2.new(0.5, 0)
		)
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(560, math.huge)
		limit.Parent = panel
		local stripe = panel:FindFirstChild("Stripe") :: Frame
		stripe.BackgroundColor3 = Hud.Colors.Bad
		local label = Hud.label(panel, "Text", "", 15, UDim2.fromOffset(14, 6), UDim2.new(1, -24, 1, -12))
		label.TextColor3 = Hud.Colors.Bad
		label.TextWrapped = true
		label.TextTruncate = Enum.TextTruncate.None
		label.TextYAlignment = Enum.TextYAlignment.Top
		banner = panel
	end
	local panel = banner :: Frame
	panel.Size = UDim2.new(0.9, 0, 0, 14 + #lines * 38)
	local text = panel:FindFirstChild("Text") :: TextLabel
	text.Text = table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------

local function onAlert(kind: string, data: any)
	if typeof(data) ~= "table" then
		return
	end
	local slot = tostring(data.Slot or "?")
	if kind == "Stored" then
		Hud.toast(`CHAMBER {slot}: {defName(data.AnomalyId)} CONTAINED`, Hud.Colors.Good, 3)
	elseif kind == "Retrieved" then
		Hud.toast(`{defName(data.AnomalyId)} MOVED TO YOUR CELLS`, Hud.Colors.Good, 3)
	elseif kind == "Maintained" then
		Hud.toast(`CHAMBER {slot} STABILISED ({tostring(data.Stability)}%)`, Hud.Colors.Good, 3)
	elseif kind == "GrowthRemoved" then
		local verb = if data.Repaired then "REPAIRED" elseif data.Sealed then "SEALED" else "REMOVED"
		Hud.toast(`CHAMBER {slot}: {verb} ({tostring(data.Remaining)} LEFT)`, Hud.Colors.Hazard, 2.5)
	elseif kind == "IntegrityChecked" then
		Hud.toast(
			`CHAMBER {slot}: {tostring(data.Cracks)} CRACKS MARKED - REPAIR EACH ONE (HOLD E)`,
			Hud.Colors.Hazard,
			4
		)
	elseif kind == "StepDone" then
		-- Phase 7C multi-stage maintenance (the Unknown).
		local text = if data.Marks
			then `CHAMBER {slot}: STAGE {tostring(data.Step)} DONE - SEAL {tostring(data.Marks)} REALITY TEARS (HOLD E)`
			else `CHAMBER {slot}: STAGE {tostring(data.Step)} OF {tostring((data.Steps or 0) + 1)} DONE - NEXT: ENERGY CONSOLE`
		Hud.toast(text, Hud.Colors.Hazard, 4)
	elseif kind == "Refused" then
		Hud.toast(string.upper(tostring(data.Text or "Not possible")), Hud.Colors.Bad, 2.5)
	elseif kind == "Need" then
		Hud.toast(
			`CHAMBER {slot}: {defName(data.AnomalyId)} NEEDS {NEED_TEXT[data.Need] or "MAINTENANCE"}`,
			STATUS_COLORS.Warning,
			6
		)
	elseif kind == "Status" then
		local color = STATUS_COLORS[data.Status] or Hud.Colors.Hazard
		Hud.toast(
			`CHAMBER {slot} {string.upper(tostring(data.Status))}: {defName(data.AnomalyId)}`,
			color,
			if data.Status == "Critical" then 8 else 5
		)
	elseif kind == "Breach" then
		local name = defName(data.AnomalyId)
		if data.Own then
			loose[tostring(data.Uid)] =
				`CONTAINMENT BREACH - {name} ESCAPED CHAMBER {slot}. RECAPTURE IT WITH YOUR SCANNER.`
			refreshBanner()
			Hud.toast("!! CONTAINMENT BREACH !!", Hud.Colors.Bad, 6)
		else
			Hud.toast(
				string.format(
					"BREACH AT FACILITY %02d: %s ESCAPED - HELP RECAPTURE",
					tonumber(data.FacilityId) or 0,
					name
				),
				Hud.Colors.Bad,
				7
			)
		end
	elseif kind == "BreachEnded" then
		if loose[tostring(data.Uid)] then
			loose[tostring(data.Uid)] = nil
			refreshBanner()
		end
		Hud.toast(`RECAPTURED: {defName(data.AnomalyId)} RETURNED TO CHAMBER {slot}`, Hud.Colors.Good, 5)
	elseif kind == "Recovered" then
		Hud.toast(string.upper(tostring(data.Text or "Breach recovered while you were away")), Hud.Colors.Hazard, 7)
	elseif kind == "Hurt" then
		Hud.toast(`ANOMALY ATTACK: -{tostring(data.Amount)} HEALTH`, Hud.Colors.Bad, 1.5)
	end
end

---------------------------------------------------------------------------
-- Dashboard (Phase 6: terminal window, updated in place, emergencies header,
-- LOCATE DEVICE highlights the device a chamber needs)
---------------------------------------------------------------------------

local toggleDashboard: (open: boolean?) -> ()

local window: Components.Window
local emergency: TextLabel
local totalLabel: TextLabel
local cardGrid: ScrollingFrame
local cards: { [string]: { [string]: any } } = {}
local latest: any = nil

local DEVICE = {
	Feeding = "FeedingHatch",
	Surveillance = "SurveillancePanel",
	Power = "StabilizerTerminal",
	Lighting = "LightingPanel",
	Crystals = "CrystalGrowth", -- the growths themselves (models in the room)
	Verification = "IdentityScanner",
	Acoustics = "SoundSuppressor",
	Integrity = "IntegrityPanel", -- the check marks the cracks to repair
	Energy = "EnergyConsole",
	Reality = "IntegrityPanel", -- stage 1 of 3
}

-- Highlights the device that a chamber needs (local only, for a few seconds).
local function locate(slot: string, need: string)
	local id = player:GetAttribute(Keys.Attributes.FacilityId)
	local deviceName = DEVICE[need]
	if deviceName == nil then
		return
	end
	for _, room in CollectionService:GetTagged(Keys.Tags.ContainmentChamber) do
		if room:GetAttribute(Keys.Attributes.ChamberSlot) ~= slot then
			continue
		end
		local facility = facilityOf(room)
		if facility == nil or facility:GetAttribute(Keys.Attributes.PlotId) ~= id then
			continue
		end
		local device = room:FindFirstChild(deviceName)
		if device and (device:IsA("BasePart") or device:IsA("Model")) then
			local old = device:FindFirstChild("LocateHighlight")
			if old then
				old:Destroy()
			end
			local highlight = Instance.new("Highlight")
			highlight.Name = "LocateHighlight"
			highlight.FillColor = Theme.Colors.Amber
			highlight.OutlineColor = Theme.Colors.Amber
			highlight.FillTransparency = 0.6
			highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			highlight.Parent = device
			task.delay(10, function()
				highlight:Destroy()
			end)
			Hud.toast(`CHAMBER {slot}: {NEED_TEXT[need] or "DEVICE"} MARKED`, Theme.Colors.Amber, 3)
			toggleDashboard(false)
			return
		end
	end
	Hud.toast("GO TO YOUR FACILITY TO LOCATE THE DEVICE", Theme.Colors.Warn, 3)
end

local function buildCard(slot: string, order: number)
	local C = Theme.Colors
	local S = Theme.Space
	local card: Frame = Components.make("Frame", {
		Name = "Chamber" .. slot,
		LayoutOrder = order,
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Parent = cardGrid,
	})
	Components.corner(card)
	local edge = Components.stroke(card, C.Edge)
	Components.padding(card, S.S, S.M)
	local c: { [string]: any } = { Frame = card, Edge = edge, Slot = slot }
	local function line(name: string, y: number, size: number, font: Enum.Font?): TextLabel
		return Components.label(card, {
			Name = name,
			TextSize = size,
			Font = font,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, size + 4),
		})
	end
	c.Title = line("Title", 0, Theme.TextSize.Small, Theme.Fonts.Strong)
	c.Title.Text = "CHAMBER " .. slot
	c.Title.TextColor3 = C.Dim
	c.Name = line("Anomaly", 18, Theme.TextSize.Body + 2, Theme.Fonts.Strong)
	c.Class = line("Class", 40, Theme.TextSize.Small)
	c.Class.TextColor3 = C.Dim
	c.Duplicate = line("Duplicate", 40, Theme.TextSize.Small, Theme.Fonts.Strong)
	c.Duplicate.TextXAlignment = Enum.TextXAlignment.Right
	c.Duplicate.TextColor3 = C.Warn
	c.Bar = Components.progressBar(card, UDim2.new(1, 0, 0, 10), UDim2.fromOffset(0, 62))
	c.Stability = line("Stability", 76, Theme.TextSize.Label, Theme.Fonts.Mono)
	c.Income = line("Income", 76, Theme.TextSize.Label, Theme.Fonts.Mono)
	c.Income.TextXAlignment = Enum.TextXAlignment.Right
	c.Maintenance = line("Maintenance", 98, Theme.TextSize.Small, Theme.Fonts.Mono)
	c.Systems = line("Systems", 116, Theme.TextSize.Small, Theme.Fonts.Mono)
	c.Alert = line("Alert", 136, Theme.TextSize.Small, Theme.Fonts.Strong)
	c.Alert.TextWrapped = true
	c.Alert.Size = UDim2.new(1, 0, 0, 30)
	c.Locate = Components.button(card, {
		Text = "LOCATE DEVICE",
		Variant = "Primary",
		Size = UDim2.new(1, 0, 0, 32),
		Position = UDim2.new(0, 0, 1, -32),
		TextSize = Theme.TextSize.Small,
	})
	c.Locate.Activated:Connect(function()
		if c.Need then
			locate(slot, c.Need)
		end
	end)
	cards[slot] = c
end

local function renderDashboard()
	if window == nil or not window:IsOpen() then
		return
	end
	local C = Theme.Colors
	local setIf = Components.setIf
	local bySlot = {}
	if latest and typeof(latest.Chambers) == "table" then
		for i, chamber in latest.Chambers do
			local slot = tostring(chamber.Slot)
			bySlot[slot] = chamber
			if cards[slot] == nil then
				buildCard(slot, i) -- expansion chamber (C / D)
			end
		end
	end
	for slot, c in cards do
		if bySlot[slot] == nil and slot ~= "A" and slot ~= "B" then -- expansion chambers C-F
			c.Frame:Destroy() -- facility changed
			cards[slot] = nil
		end
	end
	local bonus = math.floor((tonumber(latest and latest.ResearchBonus) or 0) * 100 + 0.5)
	setIf(
		totalLabel,
		"Text",
		`RESEARCH INCOME  +{tonumber(latest and latest.IncomePerMinute) or 0} CR/MIN{if bonus > 0
			then `  (+{bonus}% RESEARCH)`
			else ""}`
	)

	local breaches, critical, needs = 0, 0, 0
	for slot, c in cards do
		local data = bySlot[slot] or { State = "Empty", Status = "Empty", Stability = 0 }
		local def = AnomalyDefinitions.get(tostring(data.AnomalyId or ""))
		local status = tostring(data.Status)
		local color = Theme.Status[status] or Theme.Status.Empty
		c.Need = nil
		if data.State == "Empty" or def == nil then
			setIf(c.Duplicate, "Text", "")
			setIf(c.Name, "Text", "EMPTY")
			setIf(c.Name, "TextColor3", C.Faint)
			setIf(c.Class, "Text", "Store a captured anomaly at the transfer terminal")
			c.Bar:Set(0)
			setIf(c.Stability, "Text", "STABILITY --")
			setIf(c.Stability, "TextColor3", C.Faint)
			setIf(c.Income, "Text", "")
			setIf(c.Maintenance, "Text", "")
			setIf(c.Systems, "Text", "")
			setIf(c.Alert, "Text", "")
			setIf(c.Edge, "Color", C.Edge)
			setIf(c.Locate.Instance, "Visible", false)
			continue
		end
		setIf(c.Name, "Text", `{def.Id} {string.upper(def.DisplayName)}`)
		setIf(c.Name, "TextColor3", AnomalyDefinitions.Rarities[def.Rarity].Color)
		setIf(
			c.Class,
			"Text",
			`{string.upper(def.Rarity)}  /  DANGER {AnomalyDefinitions.dangerLabel(def.DangerLevel)}`
		)
		-- Phase 7E: duplicate research. The second specimen of a species earns x0.5,
		-- the third x0.25; shown on the card so the lower income is never a surprise.
		local duplicate = tonumber(data.Duplicate) or 1
		if duplicate < 0.999 and data.State == "Contained" then
			setIf(c.Duplicate, "Text", string.format("DUPLICATE  x%.2f INCOME", duplicate))
		else
			setIf(c.Duplicate, "Text", "")
		end
		local stability = math.clamp(tonumber(data.Stability) or 0, 0, 100)
		c.Bar:Set(stability / 100, color)
		setIf(c.Stability, "Text", `{stability}%  {string.upper(status)}`)
		setIf(c.Stability, "TextColor3", color)
		local contained = data.State == "Contained"
		setIf(c.Income, "Text", if contained then `+{tonumber(data.Income) or 0} CR/MIN` else "NO INCOME")
		setIf(c.Income, "TextColor3", if contained then C.Good else C.Danger)
		local need = NEED_TEXT[data.Need] or "NONE"
		setIf(c.Maintenance, "Text", `MAINTENANCE  {need}{if data.NeedActive then "  REQUIRED" else "  OK"}`)
		setIf(c.Maintenance, "TextColor3", if data.NeedActive then C.Warn else C.Dim)
		local security = string.upper(tostring(data.Security))
		local power = string.upper(tostring(data.Power))
		setIf(c.Systems, "Text", `SURVEILLANCE {security}   POWER {power}`)
		setIf(c.Systems, "TextColor3", if data.Security ~= "Nominal" or data.Power ~= "Online" then C.Warn else C.Dim)
		local showLocate = false
		if data.State == "Breached" then
			breaches += 1
			setIf(c.Alert, "Text", "BREACH - ANOMALY LOOSE. RECAPTURE IT WITH YOUR SCANNER.")
			setIf(c.Alert, "TextColor3", C.Danger)
			setIf(c.Edge, "Color", C.Danger)
		elseif status == "Critical" then
			critical += 1
			setIf(c.Alert, "Text", "CRITICAL - MAINTAIN NOW OR IT WILL BREACH")
			setIf(c.Alert, "TextColor3", Theme.Status.Critical)
			setIf(c.Edge, "Color", Theme.Status.Critical)
			showLocate = data.NeedActive == true
		elseif data.NeedActive then
			needs += 1
			setIf(c.Alert, "Text", `Use the {string.lower(need)} device at chamber {slot}`)
			setIf(c.Alert, "TextColor3", C.Warn)
			setIf(c.Edge, "Color", C.Warn)
			showLocate = true
		else
			setIf(c.Alert, "Text", "")
			setIf(c.Edge, "Color", C.Edge)
		end
		if data.NeedActive then
			c.Need = data.Need
		end
		setIf(c.Locate.Instance, "Visible", showLocate)
	end
	if breaches > 0 then
		setIf(emergency, "Text", `ACTIVE EMERGENCY: {breaches} BREACH{if breaches > 1 then "ES" else ""} IN PROGRESS`)
		setIf(emergency, "TextColor3", C.Danger)
	elseif critical > 0 then
		setIf(emergency, "Text", `WARNING: {critical} CHAMBER{if critical > 1 then "S" else ""} CRITICAL`)
		setIf(emergency, "TextColor3", Theme.Status.Critical)
	elseif needs > 0 then
		setIf(emergency, "Text", `{needs} CHAMBER{if needs > 1 then "S" else ""} NEED MAINTENANCE`)
		setIf(emergency, "TextColor3", C.Warn)
	else
		setIf(emergency, "Text", "ALL SYSTEMS NOMINAL")
		setIf(emergency, "TextColor3", C.Good)
	end
end

toggleDashboard = function(open: boolean?)
	local shouldOpen = if open == nil then not window:IsOpen() else open
	if shouldOpen then
		window:Open()
	else
		window:Close()
	end
	renderDashboard()
end

local function buildDashboard()
	local C = Theme.Colors
	local S = Theme.Space
	window = Components.window(Hud.screen(), "Dashboard", "CONTAINMENT CONTROL", Vector2.new(760, 560))
	local body = window.Body
	local strip: Frame = Components.make("Frame", {
		Name = "Emergency",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Parent = body,
	})
	Components.corner(strip)
	emergency = Components.label(strip, {
		Font = Theme.Fonts.Strong,
		Position = UDim2.fromOffset(S.M, 0),
		Size = UDim2.fromScale(0.55, 1),
	})
	totalLabel = Components.label(strip, {
		Font = Theme.Fonts.Mono,
		TextSize = Theme.TextSize.Label,
		Color = C.Good,
		AlignX = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(0.55, 0),
		Size = UDim2.new(0.45, -S.M, 1, 0),
	})
	cardGrid = Components.make("ScrollingFrame", {
		Name = "Cards",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 34 + S.S),
		Size = UDim2.new(1, 0, 1, -34 - S.S),
		ScrollBarThickness = 4,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = body,
	})
	Components.make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -S.S / 2 - 3, 0, 214),
		CellPadding = UDim2.fromOffset(S.S, S.S),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = cardGrid,
	})
	buildCard("A", 1)
	buildCard("B", 2)
	window.OnOpened = function()
		renderDashboard()
	end
end

-- Local-only prompt on the player's own control room console.
local function attachConsolePrompt()
	local id = player:GetAttribute(Keys.Attributes.FacilityId)
	if typeof(id) ~= "number" or id == 0 then
		return
	end
	for _, facility in CollectionService:GetTagged(Keys.Tags.Facility) do
		if facility:GetAttribute(Keys.Attributes.PlotId) ~= id then
			continue
		end
		local rooms = facility:FindFirstChild("Rooms")
		local control = rooms and rooms:FindFirstChild("ControlRoom")
		local desk = control and control:FindFirstChild("ConsoleDesk")
		if desk and desk:FindFirstChild("DashboardPrompt") == nil then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "DashboardPrompt"
			prompt.ActionText = "Open dashboard"
			prompt.ObjectText = "Containment control"
			prompt.KeyboardKeyCode = Enum.KeyCode.F
			prompt.MaxActivationDistance = 9
			-- Line of sight: the console sits behind chamber B's front wall, and without it
			-- this prompt (same F key) hid the chamber's maintenance prompts.
			prompt.RequiresLineOfSight = true
			prompt.Parent = desk
			prompt.Triggered:Connect(function()
				toggleDashboard(true)
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Power fault flicker (chambers near the player only; streamed-out rooms are skipped)
---------------------------------------------------------------------------

local flickering: { [Light]: number } = {}
local roomLights: { [Instance]: { Light } } = {} -- cached per room (no GetDescendants per step)

local function lightsOf(room: Instance): { Light }
	local cached = roomLights[room]
	if cached then
		return cached
	end
	local lights = {}
	for _, d in room:GetDescendants() do
		if d:IsA("SurfaceLight") then
			table.insert(lights, d)
		end
	end
	roomLights[room] = lights
	room.AncestryChanged:Connect(function()
		if room.Parent == nil then
			roomLights[room] = nil
		end
	end)
	return lights
end

local function flickerStep()
	local active: { [Light]: boolean } = {}
	for _, room in CollectionService:GetTagged(Keys.Tags.ContainmentChamber) do
		local power = room:GetAttribute(Keys.Attributes.PowerStatus)
		if power ~= nil and power ~= "Online" then
			for _, d in lightsOf(room) do
				if d.Parent == nil then
					continue
				end
				if flickering[d] == nil then
					flickering[d] = d.Brightness
				end
				active[d] = true
				d.Brightness = flickering[d] * (if math.random() < 0.3 then 0.05 else 0.6 + math.random() * 0.4)
			end
		end
	end
	for light, base in flickering do
		if not active[light] then
			light.Brightness = base
			flickering[light] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function ContainmentController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function ContainmentController:Start()
	for _, prompt in CollectionService:GetTagged(Keys.Tags.ChamberPrompt) do
		trackPrompt(prompt)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.ChamberPrompt):Connect(trackPrompt)

	buildDashboard()
	ContextActionService:BindAction("CTU_Dashboard", function(_, state)
		if state == Enum.UserInputState.Begin then
			toggleDashboard()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.C)

	NetController:On("ContainmentChoose", openChooser)
	NetController:On("ContainmentAlert", onAlert)
	NetController:On("ContainmentDashboard", function(data: any)
		if typeof(data) == "table" then
			latest = data
			renderDashboard()
		end
	end)

	task.spawn(function()
		while true do
			attachConsolePrompt()
			task.wait(2)
		end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= 0.12 then
			elapsed = 0
			flickerStep()
		end
	end)
end

function ContainmentController:Toggle()
	toggleDashboard()
end

return ContainmentController
