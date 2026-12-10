--!strict
-- Containment Scanner, client side: HUD, targeting, input and capture feedback.
-- The client only asks; the server decides whether a capture starts, continues
-- and succeeds (CaptureService). Feedback arrives through CaptureFeedback.
--
-- Controls (scanner equipped):
--   keyboard  hold E
--   mouse     hold left button (tool activation)
--   touch     hold the CAPTURE button, or press and hold on the screen
--   gamepad   hold R2 (tool activation)
-- The target is the anomaly nearest the centre of the screen (within TargetAngle),
-- otherwise the nearest one in scan range.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Equipment = require(Shared.Equipment)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local Hud = require(script.Parent.Parent.Ui.Hud)

local log = Logger.new("Scanner")

local SCAN_INTERVAL = 0.2
local OBSERVE_INTERVAL = 0.25
local OBSERVE_NEAR = 95 -- report the camera direction while a Watcher is this close
local ACTION = "CTU_Capture"

local REASONS: { [string]: string } = {
	Released = "CAPTURE CANCELLED",
	OutOfRange = "TARGET OUT OF RANGE",
	NoLineOfSight = "LINE OF SIGHT LOST",
	NotObserving = "KEEP YOUR EYES ON IT",
	Disrupted = "EQUIPMENT DISRUPTED",
	Cooldown = "SCANNER RECHARGING",
	NoScanner = "EQUIP THE CONTAINMENT SCANNER",
	AlreadyCapturing = "CAPTURE ALREADY RUNNING",
	Busy = "TARGET ALREADY BEING CAPTURED",
	Unavailable = "TARGET LOST",
	InventoryFull = "CONTAINMENT CELLS FULL",
	Dead = "OPERATOR DOWN",
	NoPlayer = "CAPTURE FAILED",
	Unidentified = "TARGET NOT IDENTIFIED: KEEP SCANNING IT",
	FalseSignal = "FALSE SIGNAL: THERE IS NOTHING THERE TO CAPTURE",
	ScannerTooWeak = "NEEDS A BETTER SCANNER",
}

local ScannerController = {}

local NetController: any
local player = Players.LocalPlayer

type Entry = { Model: Model, Root: BasePart, Def: AnomalyDefinitions.Definition, Uid: string, Distance: number }

local equippedTool: Tool? = nil
local analysing: { Uid: string, Since: number }? = nil
local target: Entry? = nil
local nearby: { Entry } = {}
local discovered: { [string]: boolean } = {} -- species the server says this player has discovered
local reported: { [string]: number } = {} -- anomaly uid -> when it was last reported
local capture: { Uid: string, Started: number, Duration: number }? = nil
local pending = false -- CaptureStart sent, no answer yet
local disruptedUntil = 0
local cooldownUntil = 0
local highlight: Highlight

-- UI
local panel: Frame
local statusLabel: TextLabel
local targetLabel: TextLabel
local detailLabel: TextLabel
local nearbyLabel: TextLabel
local hintLabel: TextLabel
local barFill: Frame
local staticOverlay: Frame

local function buildUi()
	local screen = Hud.screen()
	panel = Hud.panel(screen, "Scanner", UDim2.fromOffset(360, 132), UDim2.new(0.5, 0, 1, -84), Vector2.new(0.5, 1))
	panel.Visible = false
	Hud.label(panel, "Title", "CONTAINMENT SCANNER", 13, UDim2.fromOffset(14, 6), UDim2.new(0.6, 0, 0, 16)).TextColor3 =
		Hud.Colors.Dim
	statusLabel = Hud.label(panel, "Status", "READY", 13, UDim2.new(0.6, 0, 0, 6), UDim2.new(0.4, -10, 0, 16))
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	targetLabel = Hud.label(panel, "Target", "NO SIGNAL", 18, UDim2.fromOffset(14, 24), UDim2.new(1, -24, 0, 22))
	detailLabel = Hud.label(panel, "Detail", "", 13, UDim2.fromOffset(14, 46), UDim2.new(1, -24, 0, 16))

	local bar = Instance.new("Frame")
	bar.Name = "Progress"
	bar.Position = UDim2.fromOffset(14, 68)
	bar.Size = UDim2.new(1, -28, 0, 8)
	bar.BackgroundColor3 = Color3.fromRGB(40, 40, 42)
	bar.BorderSizePixel = 0
	bar.Parent = panel
	barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Hud.Colors.Beam
	barFill.BorderSizePixel = 0
	barFill.Parent = bar

	nearbyLabel = Hud.label(panel, "Nearby", "", 12, UDim2.fromOffset(14, 82), UDim2.new(1, -24, 0, 28))
	nearbyLabel.TextYAlignment = Enum.TextYAlignment.Top
	nearbyLabel.TextWrapped = true
	nearbyLabel.TextColor3 = Hud.Colors.Dim
	hintLabel = Hud.label(panel, "Hint", "", 12, UDim2.new(0, 14, 1, -18), UDim2.new(1, -24, 0, 14))
	hintLabel.TextColor3 = Hud.Colors.Hazard

	staticOverlay = Instance.new("Frame")
	staticOverlay.Name = "Static"
	staticOverlay.Size = UDim2.fromScale(1, 1)
	staticOverlay.BackgroundColor3 = Hud.Colors.Disrupt
	staticOverlay.BackgroundTransparency = 0.75
	staticOverlay.BorderSizePixel = 0
	staticOverlay.Visible = false
	staticOverlay.ZIndex = 5
	staticOverlay.Parent = panel

	highlight = Instance.new("Highlight")
	highlight.Name = "ScannerTarget"
	highlight.FillTransparency = 1
	highlight.OutlineColor = Hud.Colors.Hazard
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = screen
end

local function label(def: AnomalyDefinitions.Definition): string
	return `{def.Id} {string.upper(def.DisplayName)}`
end

local function characterRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- All anomalies in scan range, nearest first.
local function scan(): { Entry }
	local list: { Entry } = {}
	local root = characterRoot()
	if root == nil then
		return list
	end
	for _, instance in CollectionService:GetTagged(Keys.Tags.Anomaly) do
		if not instance:IsA("Model") or instance:GetAttribute(Keys.Attributes.AnomalyState) == "Captured" then
			continue
		end
		local anomalyRoot = instance.PrimaryPart
		local id = instance:GetAttribute(Keys.Attributes.AnomalyId)
		local uid = instance:GetAttribute(Keys.Attributes.AnomalyUid)
		local def = if typeof(id) == "string" then AnomalyDefinitions.get(id) else nil
		if anomalyRoot and def and typeof(uid) == "string" then
			local distance = (anomalyRoot.Position - root.Position).Magnitude
			if distance <= Equipment.Scanner.ScanRange then
				table.insert(list, { Model = instance, Root = anomalyRoot, Def = def, Uid = uid, Distance = distance })
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Distance < b.Distance
	end)
	return list
end

local function pickTarget(list: { Entry }): Entry?
	local camera = workspace.CurrentCamera
	if camera == nil or #list == 0 then
		return nil
	end
	-- Keep the current capture target while capturing.
	if capture then
		for _, e in list do
			if e.Uid == capture.Uid then
				return e
			end
		end
	end
	local best: Entry? = nil
	local bestAngle = math.rad(Equipment.Scanner.TargetAngle)
	local look = camera.CFrame.LookVector
	for _, e in list do
		local dir = e.Root.Position - camera.CFrame.Position
		if dir.Magnitude > 0 then
			local angle = math.acos(math.clamp(dir.Unit:Dot(look), -1, 1))
			if angle < bestAngle then
				best, bestAngle = e, angle
			end
		end
	end
	return best or list[1]
end

local function refreshUi(now: number)
	if not panel.Visible then
		return
	end
	local disrupted = now < disruptedUntil
	staticOverlay.Visible = disrupted
	if disrupted then
		statusLabel.Text = "DISRUPTED"
		statusLabel.TextColor3 = Hud.Colors.Disrupt
	elseif capture then
		statusLabel.Text = "CAPTURING"
		statusLabel.TextColor3 = Hud.Colors.Beam
	elseif now < cooldownUntil then
		statusLabel.Text = "RECHARGING"
		statusLabel.TextColor3 = Hud.Colors.Dim
	else
		statusLabel.Text = "READY"
		statusLabel.TextColor3 = Hud.Colors.Good
	end

	local t = target
	local disguised = t ~= nil and t.Model:GetAttribute(Keys.Attributes.Disguised) == true
	if t and disguised then
		-- A disguised Mimic reads as a person with odd readings, never by name; an
		-- unverified Echo signal could be the Echo or one of its false copies.
		if analysing == nil or analysing.Uid ~= t.Uid then
			analysing = { Uid = t.Uid, Since = now }
		end
		local seconds = now - analysing.Since
		local revealTime = t.Def.Tuning.RevealTime or 2.5
		local concealedLabel = t.Def.Capture.ConcealedLabel
		targetLabel.Text = if concealedLabel then concealedLabel else "UNIDENTIFIED // STAFF SIGNAL"
		targetLabel.TextColor3 = Hud.Colors.Hazard
		detailLabel.Text = if seconds < 1
			then (if concealedLabel
				then "REAL OR FALSE? HOLD THE SCANNER ON IT"
				else "IRREGULAR READINGS. HOLD THE SCANNER ON THEM")
			else string.format("ANALYSING... %d%%", math.min(99, math.floor(seconds / revealTime * 100)))
		detailLabel.TextColor3 = Hud.Colors.Text
	elseif t then
		analysing = nil
		local rarity = AnomalyDefinitions.Rarities[t.Def.Rarity]
		targetLabel.Text = label(t.Def)
		targetLabel.TextColor3 = rarity.Color
		local inRange = t.Distance <= t.Def.Capture.MaxRange
		detailLabel.Text = string.format(
			"%s  //  DANGER %s  //  %dm %s",
			string.upper(t.Def.Rarity),
			AnomalyDefinitions.dangerLabel(t.Def.DangerLevel),
			math.floor(t.Distance),
			if inRange then "IN RANGE" else "MOVE CLOSER"
		)
		detailLabel.TextColor3 = if inRange then Hud.Colors.Text else Hud.Colors.Dim
		local needs = t.Def.Capture.ScannerTier or 0
		local mine = Equipment.ScannerTiers[equippedTool and equippedTool:GetAttribute("ScannerTier") or "Standard"]
			or 0
		if needs > mine then
			detailLabel.Text = string.format(
				"%s  //  NEEDS %s",
				string.upper(t.Def.Rarity),
				string.upper(Equipment.ScannerTierNames[needs] or "UPGRADE")
			)
			detailLabel.TextColor3 = Hud.Colors.Bad
		end
	else
		analysing = nil
		targetLabel.Text = "NO SIGNAL"
		targetLabel.TextColor3 = Hud.Colors.Dim
		detailLabel.Text = string.format("SCAN RANGE %dm", Equipment.Scanner.ScanRange)
		detailLabel.TextColor3 = Hud.Colors.Dim
	end

	local others = {}
	for i, e in nearby do
		if i > 3 then
			break
		end
		local name = if e.Model:GetAttribute(Keys.Attributes.Disguised) then "????" else e.Def.Id
		table.insert(others, string.format("%s %dm", name, math.floor(e.Distance)))
	end
	nearbyLabel.Text = if #others > 0 then "SIGNALS: " .. table.concat(others, "   ") else ""

	if capture then
		local progress = math.clamp((now - capture.Started) / capture.Duration, 0, 1)
		barFill.Size = UDim2.fromScale(progress, 1)
	else
		barFill.Size = UDim2.fromScale(0, 1)
	end

	hintLabel.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then "HOLD CAPTURE TO CHANNEL"
		else "HOLD [E] OR CLICK TO CAPTURE"

	highlight.Adornee = if t then t.Model else nil
	highlight.Enabled = t ~= nil
	highlight.OutlineColor = if capture then Hud.Colors.Beam else Hud.Colors.Hazard
end

local function beginCapture()
	if equippedTool == nil or capture or pending then
		return
	end
	local now = os.clock()
	if now < disruptedUntil then
		Hud.toast(REASONS.Disrupted, Hud.Colors.Disrupt)
		return
	end
	local t = target
	if t == nil then
		Hud.toast("NO ANOMALY IN SCAN RANGE", Hud.Colors.Dim, 1.5)
		return
	end
	pending = true
	NetController:Fire("CaptureStart", t.Uid)
end

local function endCapture()
	if capture or pending then
		NetController:Fire("CaptureStop")
	end
end

local function onAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		beginCapture()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		endCapture()
	end
	return Enum.ContextActionResult.Sink
end

local function onEquipped(tool: Tool)
	equippedTool = tool
	panel.Visible = true
	ContextActionService:BindAction(ACTION, onAction, true, Enum.KeyCode.E)
	ContextActionService:SetTitle(ACTION, "CAPTURE")
	ContextActionService:SetPosition(ACTION, UDim2.new(1, -150, 1, -160))
end

local function onUnequipped()
	endCapture()
	equippedTool = nil
	panel.Visible = false
	highlight.Enabled = false
	ContextActionService:UnbindAction(ACTION)
end

local watched: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or tool.Name ~= Equipment.Scanner.ToolName or watched[tool] then
		return
	end
	watched[tool] = true
	tool.Equipped:Connect(function()
		onEquipped(tool)
	end)
	tool.Unequipped:Connect(onUnequipped)
	tool.Activated:Connect(beginCapture)
	tool.Deactivated:Connect(endCapture)
	tool.AncestryChanged:Connect(function()
		if tool.Parent == nil and equippedTool == tool then
			onUnequipped()
		end
	end)
end

local function onFeedback(kind: string, data: { [string]: any })
	if typeof(data) ~= "table" then
		return
	end
	local now = os.clock()
	local def = if typeof(data.AnomalyId) == "string" then AnomalyDefinitions.get(data.AnomalyId) else nil
	if kind == "Started" then
		pending = false
		-- A recapture may resume shared progress made by other players.
		local progress = tonumber(data.Progress) or 0
		capture = { Uid = data.Uid, Started = now - progress, Duration = tonumber(data.Duration) or 1 }
		local verb = if data.Recapture then "RECAPTURE STARTED: " else "CAPTURE STARTED: "
		Hud.toast(verb .. (if def then label(def) else "ANOMALY"), Hud.Colors.Beam, 1.5)
	elseif kind == "Interrupted" then
		pending = false
		capture = nil
		local reason = REASONS[data.Reason] or "CAPTURE INTERRUPTED"
		cooldownUntil = now
			+ (
				if data.Reason == "Released"
					then Equipment.Scanner.CooldownAfterRelease
					else Equipment.Scanner.CooldownAfterInterrupt
			)
		Hud.toast("INTERRUPTED: " .. reason, if data.Reason == "Disrupted" then Hud.Colors.Disrupt else Hud.Colors.Bad)
	elseif kind == "Success" then
		pending = false
		capture = nil
		cooldownUntil = now + Equipment.Scanner.CooldownAfterCapture
		local verb = if data.Recapture then "RECAPTURE SUCCESSFUL: " else "CAPTURE SUCCESSFUL: "
		Hud.toast(verb .. (if def then label(def) else "ANOMALY"), Hud.Colors.Good, 3.5)
		log:Info("Captured " .. tostring(data.AnomalyId))
	elseif kind == "Rejected" then
		pending = false
		local reason = REASONS[data.Reason] or "CAPTURE REFUSED"
		Hud.toast(reason, if data.Reason == "Disrupted" then Hud.Colors.Disrupt else Hud.Colors.Bad, 2)
	elseif kind == "Disrupted" then
		disruptedUntil = now + (tonumber(data.Duration) or 2)
		Hud.toast(REASONS.Disrupted, Hud.Colors.Disrupt, 2.5)
	end
end

local function scanStep()
	nearby = scan()
	target = pickTarget(nearby)
	-- Discoveries are recorded by the server (range + line of sight checked there);
	-- it confirms with EconomyFeedback "Discovered" and the research state.
	local now = os.clock()
	for _, e in nearby do
		-- Each individual is reported (archive encounter statistics); new species
		-- are retried every few seconds until the server confirms the discovery.
		if not e.Model:GetAttribute(Keys.Attributes.Disguised) then
			local last = reported[e.Uid]
			if last == nil or (not discovered[e.Def.Id] and now - last > 3) then
				reported[e.Uid] = now
				NetController:Fire("ScanDiscover", e.Uid)
			end
		end
	end
end

-- The server needs the camera direction to know which anomalies the player is
-- looking at (the Watcher freezes when watched). Sent only while one is near.
local function reportObservation()
	local root = characterRoot()
	local camera = workspace.CurrentCamera
	if root == nil or camera == nil then
		return
	end
	for _, instance in CollectionService:GetTagged(Keys.Tags.Anomaly) do
		local def = AnomalyDefinitions.get(instance:GetAttribute(Keys.Attributes.AnomalyId) or "")
		local anomalyRoot = if instance:IsA("Model") then instance.PrimaryPart else nil
		if
			def
			and anomalyRoot
			and (def.Tuning.ObserveRange or def.Capture.RequiresObservation)
			and (anomalyRoot.Position - root.Position).Magnitude <= OBSERVE_NEAR
		then
			NetController:Fire("ObserveReport", camera.CFrame.LookVector.Unit)
			return
		end
	end
end

function ScannerController:Init(registry: { [string]: any })
	NetController = registry.NetController
end

function ScannerController:Start()
	buildUi()
	NetController:On("CaptureFeedback", onFeedback)
	NetController:On("EconomyUpdate", function(state: any)
		local research = if typeof(state) == "table" then state.Research else nil
		if typeof(research) == "table" and typeof(research.Discovered) == "table" then
			for _, id in research.Discovered do
				discovered[tostring(id)] = true
			end
		end
	end)

	local function watchContainer(container: Instance)
		for _, child in container:GetChildren() do
			watchTool(child)
		end
		container.ChildAdded:Connect(watchTool)
	end
	player.CharacterAdded:Connect(function(character)
		watchContainer(character)
		local backpack = player:WaitForChild("Backpack")
		watchContainer(backpack)
	end)
	if player.Character then
		watchContainer(player.Character)
	end
	local backpack = player:FindFirstChild("Backpack")
	if backpack then
		watchContainer(backpack)
	end

	task.spawn(function()
		while true do
			if equippedTool then
				scanStep()
			end
			task.wait(SCAN_INTERVAL)
		end
	end)
	task.spawn(function()
		while true do
			reportObservation()
			task.wait(OBSERVE_INTERVAL)
		end
	end)
	RunService.RenderStepped:Connect(function()
		refreshUi(os.clock())
	end)
end

return ScannerController
