--!strict
-- Containment, client side. Presentation and input only; the server decides everything.
--
--   * Hides chamber prompts on facilities the player does not own (the server
--     refuses them anyway).
--   * Anomaly chooser: after the owner uses a transfer terminal, pick which captured
--     anomaly to store (ContainmentChoose -> ContainmentStore).
--   * Alerts as toasts; a persistent banner while one of the player's anomalies
--     is loose (emergency recapture objective).
--   * Control room dashboard: Chamber A/B cards from ContainmentDashboard. Opened
--     with the CONTROL button, the C key, or the prompt at the player's own control
--     room console. Works on touch screens (buttons, scale-based layout).
--   * Lights flicker in chambers with a power fault.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Keys = require(Shared.Keys)
local Hud = require(script.Parent.Parent.Ui.Hud)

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
		prompt.MaxActivationDistance = if owner == player.UserId then range else 0
	end
	refresh()
	facility:GetAttributeChangedSignal(Keys.Attributes.OwnerUserId):Connect(refresh)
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
	elseif kind == "Hurt" then
		Hud.toast(`ANOMALY ATTACK: -{tostring(data.Amount)} HEALTH`, Hud.Colors.Bad, 1.5)
	end
end

---------------------------------------------------------------------------
-- Dashboard
---------------------------------------------------------------------------

local dashboard: Frame
local cardRow: ScrollingFrame
local totalLabel: TextLabel
local cards: { [string]: { [string]: any } } = {}
local latest: any = nil

local function cardLabel(parent: Instance, name: string, y: number, size: number): TextLabel
	local label = Hud.label(parent, name, "", size, UDim2.fromOffset(12, y), UDim2.new(1, -20, 0, size + 4))
	return label
end

local function buildCard(parent: Instance, slot: string, order: number)
	local card = Instance.new("Frame")
	card.Name = "Chamber" .. slot
	card.LayoutOrder = order
	card.BackgroundColor3 = rgb(24, 25, 28)
	card.BorderSizePixel = 0
	card.Parent = parent
	local c: { [string]: any } = { Frame = card }
	c.Title = cardLabel(card, "Title", 8, 16)
	c.Title.Text = "CHAMBER " .. slot
	c.Title.TextColor3 = Hud.Colors.Dim
	c.Name = cardLabel(card, "Anomaly", 30, 17)
	c.Class = cardLabel(card, "Class", 52, 13)
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(12, 76)
	bar.Size = UDim2.new(1, -24, 0, 16)
	bar.BackgroundColor3 = rgb(40, 40, 42)
	bar.BorderSizePixel = 0
	bar.Parent = card
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = bar
	c.Fill = fill
	c.Stability = cardLabel(card, "Stability", 96, 14)
	c.Income = cardLabel(card, "Income", 96, 14)
	c.Income.TextXAlignment = Enum.TextXAlignment.Right
	c.Income.TextColor3 = Hud.Colors.Good
	c.Maintenance = cardLabel(card, "Maintenance", 118, 13)
	c.Security = cardLabel(card, "Security", 136, 13)
	c.Power = cardLabel(card, "Power", 154, 13)
	c.Alert = cardLabel(card, "Alert", 178, 14)
	for _, key in { "Maintenance", "Security", "Power", "Alert" } do
		local label: TextLabel = c[key]
		label.TextWrapped = true
	end
	cards[slot] = c
end

local function renderDashboard()
	if dashboard == nil or not dashboard.Visible then
		return
	end
	local bySlot = {}
	if latest and typeof(latest.Chambers) == "table" then
		for i, chamber in latest.Chambers do
			local slot = tostring(chamber.Slot)
			bySlot[slot] = chamber
			if cards[slot] == nil then
				buildCard(cardRow, slot, i) -- expansion chamber bought (C / D)
			end
		end
	end
	for slot, c in cards do
		if bySlot[slot] == nil and slot ~= "A" and slot ~= "B" then
			c.Frame:Destroy() -- facility changed
			cards[slot] = nil
		end
	end
	totalLabel.Text = `RESEARCH INCOME  +{tonumber(latest and latest.IncomePerMinute) or 0} CR/MIN`
	for slot, c in cards do
		local data = bySlot[slot] or { State = "Empty", Status = "Empty", Stability = 0 }
		local def = AnomalyDefinitions.get(tostring(data.AnomalyId or ""))
		local status = tostring(data.Status)
		local color = STATUS_COLORS[status] or STATUS_COLORS.Empty
		if data.State == "Empty" or def == nil then
			c.Name.Text = "-- EMPTY --"
			c.Name.TextColor3 = Hud.Colors.Dim
			c.Class.Text = "Store a captured anomaly at the chamber terminal"
			c.Fill.Size = UDim2.fromScale(0, 1)
			c.Stability.Text = "STABILITY  --"
			c.Income.Text = ""
			c.Maintenance.Text = ""
			c.Security.Text = ""
			c.Power.Text = ""
			c.Alert.Text = ""
			continue
		end
		c.Name.Text = `{def.Id} {string.upper(def.DisplayName)}`
		c.Name.TextColor3 = AnomalyDefinitions.Rarities[def.Rarity].Color
		c.Class.Text = `{string.upper(def.Rarity)}  /  DANGER {AnomalyDefinitions.dangerLabel(def.DangerLevel)}`
		local stability = math.clamp(tonumber(data.Stability) or 0, 0, 100)
		c.Fill.Size = UDim2.fromScale(stability / 100, 1)
		c.Fill.BackgroundColor3 = color
		c.Stability.Text = `STABILITY  {stability}%  {string.upper(status)}`
		c.Stability.TextColor3 = color
		c.Income.Text = if data.State == "Contained" then `+{tonumber(data.Income) or 0} CR/MIN` else "NO INCOME"
		c.Income.TextColor3 = if data.State == "Contained" then Hud.Colors.Good else STATUS_COLORS.Breach
		local need = NEED_TEXT[data.Need] or "NONE"
		c.Maintenance.Text = `MAINTENANCE: {need}{if data.NeedActive then "  - OVERDUE" else "  - OK"}`
		c.Maintenance.TextColor3 = if data.NeedActive then STATUS_COLORS.Warning else Hud.Colors.Text
		c.Security.Text = `SECURITY: {string.upper(tostring(data.Security))}`
		c.Security.TextColor3 = if data.Security ~= "Nominal" then STATUS_COLORS.Warning else Hud.Colors.Text
		c.Power.Text = `POWER: {string.upper(tostring(data.Power))}`
		c.Power.TextColor3 = if data.Power ~= "Online" then STATUS_COLORS.Warning else Hud.Colors.Text
		if data.State == "Breached" then
			c.Alert.Text = "!! BREACH - ANOMALY LOOSE IN FACILITY. RECAPTURE IT !!"
			c.Alert.TextColor3 = STATUS_COLORS.Breach
		elseif status == "Critical" then
			c.Alert.Text = "CRITICAL - MAINTAIN NOW OR IT WILL BREACH"
			c.Alert.TextColor3 = STATUS_COLORS.Critical
		elseif data.NeedActive then
			c.Alert.Text = "Maintenance needed at the chamber"
			c.Alert.TextColor3 = STATUS_COLORS.Warning
		else
			c.Alert.Text = ""
		end
	end
end

local function toggleDashboard(open: boolean?)
	dashboard.Visible = if open == nil then not dashboard.Visible else open
	renderDashboard()
end

local function buildDashboard()
	local screen = Hud.screen()
	dashboard =
		Hud.panel(screen, "Dashboard", UDim2.fromScale(0.94, 0.8), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	dashboard.BackgroundColor3 = rgb(12, 13, 15)
	dashboard.BackgroundTransparency = 0.05
	dashboard.Visible = false
	dashboard.ZIndex = 5 -- above the HUD widgets, like the research panel
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(680, 500)
	limit.Parent = dashboard
	Hud.label(dashboard, "Title", "CONTAINMENT CONTROL", 18, UDim2.fromOffset(16, 10), UDim2.new(0.5, -20, 0, 24))
	totalLabel = Hud.label(
		dashboard,
		"Income",
		"RESEARCH INCOME  +0 CR/MIN",
		14,
		UDim2.new(0.5, 0, 0, 13),
		UDim2.new(0.5, -64, 0, 20)
	)
	totalLabel.TextXAlignment = Enum.TextXAlignment.Right
	totalLabel.TextColor3 = Hud.Colors.Good
	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -8, 0, 6)
	close.Size = UDim2.fromOffset(44, 32)
	close.BackgroundColor3 = rgb(40, 40, 44)
	close.BorderSizePixel = 0
	close.Font = Hud.Font
	close.TextSize = 18
	close.TextColor3 = Hud.Colors.Text
	close.Text = "X"
	close.Parent = dashboard
	close.Activated:Connect(function()
		toggleDashboard(false)
	end)
	-- Chamber cards in a scrolling two-column grid (A, B, and bought C, D).
	local row = Instance.new("ScrollingFrame")
	row.Name = "Cards"
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(12, 44)
	row.Size = UDim2.new(1, -20, 1, -54)
	row.ScrollBarThickness = 6
	row.AutomaticCanvasSize = Enum.AutomaticSize.Y
	row.CanvasSize = UDim2.new()
	row.Parent = dashboard
	cardRow = row
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.5, -10, 0, 212)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	buildCard(row, "A", 1)
	buildCard(row, "B", 2)

	local open = Instance.new("TextButton")
	open.Name = "ControlButton"
	open.AnchorPoint = Vector2.new(1, 1)
	open.Position = UDim2.new(1, -176, 1, -16)
	open.Size = UDim2.fromOffset(130, 34)
	open.BackgroundColor3 = Hud.Colors.Panel
	open.BackgroundTransparency = 0.2
	open.BorderSizePixel = 0
	open.Font = Hud.Font
	open.TextSize = 16
	open.TextColor3 = Hud.Colors.Text
	open.Text = "CONTROL"
	open.Parent = screen
	open.Activated:Connect(function()
		toggleDashboard()
	end)
	return open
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

local function flickerStep()
	local active: { [Light]: boolean } = {}
	for _, room in CollectionService:GetTagged(Keys.Tags.ContainmentChamber) do
		local power = room:GetAttribute(Keys.Attributes.PowerStatus)
		if power ~= nil and power ~= "Online" then
			for _, d in room:GetDescendants() do
				if d:IsA("SurfaceLight") then
					if flickering[d] == nil then
						flickering[d] = d.Brightness
					end
					active[d] = true
					d.Brightness = flickering[d] * (if math.random() < 0.3 then 0.05 else 0.6 + math.random() * 0.4)
				end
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

return ContainmentController
