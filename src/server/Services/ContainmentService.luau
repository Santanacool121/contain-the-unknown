--!strict
-- Server-authoritative containment chambers (two per facility, "A" and "B").
--
--   * All rules live in the pure Containment/ContainmentManager; this service gives
--     it live world data (owners, distances, who is home) and turns its results into
--     models, prompts, attributes and messages.
--   * Devices are ProximityPrompts on the chamber fixtures (World/ChamberLayout):
--       TransferTerminal    store a captured anomaly (the client picks which) or retrieve it
--       FeedingHatch        Blob maintenance
--       SurveillancePanel   Watcher maintenance (camera fault)
--       StabilizerTerminal  Void maintenance (power fluctuation)
--       LightingPanel       Shade maintenance (cell lighting failure; lights flicker)
--       IdentityScanner     Mimic maintenance (the contained Mimic takes a human shape)
--       SoundSuppressor     Echo maintenance (it calls through the glass while overdue)
--       CrystalGrowth       Shard maintenance: growths appear on the floor and each one
--                           is removed with its own prompt; the need is met when the
--                           last one is gone (CrystalGrowths). Removal pays nothing.
--       IntegrityPanel      Colossus integrity check (a console in front of the cell):
--                           marks the cracks, which appear on the floor as
--       StructuralCrack     repairs with their own prompts, tracked like crystal
--                           growths; the last repair meets the need. A Colossus can
--                           only be stored with Reinforced Containment.
--       EnergyConsole       (Phase 7C) Eclipse maintenance (energy recalibration),
--                           and stage 2 of the Unknown's. The Unknown's need runs in
--                           order: IntegrityPanel -> EnergyConsole -> every
--       RealityTear         sealed (ContainmentManager.Step enforces the order).
--                           Both need Backup Power to be stored; the Unknown also
--                           needs Reinforced Containment.
--     Prompts exist for everyone (clients hide other owners' prompts), but every
--     action is re-checked here: owner, distance, inventory, chamber state.
--   * The contained anomaly is shown as an anchored copy of its model inside the
--     glass cell, untagged, so scanners never list it and it cannot be captured.
--   * Chamber state is replicated as attributes on the chamber room model once a
--     second (only when changed); the control room dashboard reads them.
--   * Breaches are reported to BreachService (OnBreach), which owns the escape.
--   * Saved (Phase 6): the leave snapshot is taken before the chambers are emptied
--     (DataService:Capture), and RestoreChambers puts a returning owner's anomalies
--     back into whichever facility they are given (OfflineRules).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local DebugAccess = require(script.Parent.Parent.Util.DebugAccess)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local Server = script.Parent.Parent
local AnomalyModels = require(Server.Anomalies.AnomalyModels)
local ChamberLayout = require(Server.World.ChamberLayout)
local ContainmentConfig = require(Server.Containment.ContainmentConfig)
local ContainmentManager = require(Server.Containment.ContainmentManager)
local FacilityLayout = require(Server.World.FacilityLayout)
local Rng = require(Server.Util.Rng)
local Theme = require(Server.World.Theme)
local FacilityBuilder = require(Server.World.FacilityBuilder)
local UpgradeVisuals = require(Server.World.UpgradeVisuals)
local Income = require(Server.Economy.Income)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Uid = require(Server.Util.Uid)
local ProfileSections = require(Server.Data.ProfileSections)
local CrystalGrowths = require(Server.Containment.CrystalGrowths)

type Chamber = ContainmentManager.Chamber

local log = Logger.new("ContainmentService")
local A = Keys.Attributes

local ContainmentService = {
	Priority = 60, -- after FacilityService and CaptureService
}

-- A and B are built with every facility; C and D are bought (Phase 5 upgrades) and
-- built in the rear expansion bay.
local SLOTS = { "A", "B", "C", "D", "E", "F" }
local BASE_SLOTS = { "A", "B" }
local NEED_STATUS = {
	Feeding = { Security = "Nominal", Power = "Online" },
	Surveillance = { Security = "Camera fault", Power = "Online" },
	Power = { Security = "Nominal", Power = "Fluctuating" },
	Lighting = { Security = "Nominal", Power = "Lighting failure" },
	Crystals = { Security = "Crystal growth", Power = "Online" },
	Verification = { Security = "Identity unverified", Power = "Online" },
	Acoustics = { Security = "Sound leak", Power = "Suppression drift" },
	Integrity = { Security = "Structural stress", Power = "Online" },
}

export type Rig = {
	FacilityId: number,
	Slot: string,
	Room: Model,
	Facility: Model,
	Core: Attachment,
	CellFront: BasePart?,
	Camera: BasePart?,
	SignLabel: TextLabel?,
	Devices: { [string]: BasePart },
	Lights: { [string]: BasePart },
	Prompts: { [string]: ProximityPrompt },
	Contained: Model?,
	Manifestations: { BasePart },
	NextManifestAt: number,
	DisruptedUntil: number,
	Growths: { [string]: Model }, -- Shard crystal growth id -> model in the room
	GrowthSite: Vector3?, -- where the last growth was removed (range check for the need)
	GrowthNeedSince: number?, -- the need the current growths belong to
	ShowingDisguise: boolean, -- contained Mimic currently shown in its human shape
	NextEchoCall: number?, -- contained Echo: when it next calls through the glass
}

local FacilityService: any
local CaptureService: any
local AnomalyService: any
local NetService: any
local DataService: any
local manager: ContainmentManager.Manager
local rigs: { [string]: Rig } = {}
local rng = Rng.new()
local growths = CrystalGrowths.new()
local breachListeners: { (Chamber, Rig) -> () } = {}
local lastDashboard: { [number]: string } = {} -- facility id -> last snapshot sent (with owner)
local clearedListeners: { (number, { Chamber }) -> () } = {}
local storedListeners: { (Player, Chamber) -> () } = {}
local maintainedListeners: { (Player, Chamber) -> () } = {}

-- Facility upgrades currently applied (owner's purchases); cleared on release.
type FacilityUpgrades = {
	DisruptionMultiplier: number,
	Reinforced: boolean,
	Feeder: boolean,
	ResearchBonus: number?,
}
local facilityUpgrades: { [number]: FacilityUpgrades } = {}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function alert(player: Player?, kind: string, data: { [string]: any })
	if player and player.Parent == Players then
		NetService:FireClient("ContainmentAlert", player, kind, data)
	end
end

local function nameOf(anomalyId: string?): string
	local def = if anomalyId then AnomalyDefinitions.get(anomalyId) else nil
	return if def then def.DisplayName else "Anomaly"
end

local function setIfChanged(instance: Instance, name: string, value: any)
	if instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

-- True while facility `id`'s owner stands on their plot (plus HomeMargin).
local function isHome(id: number): boolean
	local owner = FacilityService:GetOwner(id)
	local plotCF = FacilityService:GetPlotCFrame(id)
	local root = owner and rootOf(owner)
	if root == nil or plotCF == nil then
		return false
	end
	local p = plotCF:PointToObjectSpace(root.Position)
	local half = FacilityLayout.PlotSize.X / 2 + ContainmentConfig.HomeMargin
	return math.abs(p.X) <= half and math.abs(p.Z) <= half
end

-- Phase 7D: set by EventService during a Containment Crisis (nil otherwise).
local assistRule: ((player: Player, facilityId: number) -> boolean)? = nil

local function canAssist(key: any, facilityId: number): boolean
	local rule = assistRule
	return rule ~= nil and typeof(key) == "Instance" and key:IsA("Player") and rule(key, facilityId)
end

local world: ContainmentManager.World = {
	canAssist = canAssist,
	isOwner = function(key: any, facilityId: number)
		return typeof(key) == "Instance" and FacilityService:GetOwner(facilityId) == key
	end,
	distanceTo = function(key: any, facilityId: number, slot: string, device: string)
		local rig = rigs[ContainmentManager.keyOf(facilityId, slot)]
		local part = rig and rig.Devices[device]
		local root = if typeof(key) == "Instance" and key:IsA("Player") then rootOf(key) else nil
		if root == nil then
			return nil
		end
		if ChamberLayout.isMark(device) and rig and rig.GrowthSite then
			return (root.Position - rig.GrowthSite).Magnitude
		end
		if part == nil then
			return nil
		end
		return (root.Position - part.Position).Magnitude
	end,
	isHome = isHome,
	canBreach = function()
		return AnomalyService:GetEscapedCount() < ContainmentConfig.Breach.MaxEscaped
	end,
	keyOf = function(anomalyId: string)
		local def = AnomalyDefinitions.get(anomalyId)
		return if def then def.Key else nil
	end,
	random = function(min: number, max: number)
		return rng:range(min, max)
	end,
}

---------------------------------------------------------------------------
-- Chamber visuals
---------------------------------------------------------------------------

local function clearManifestations(rig: Rig)
	for _, part in rig.Manifestations do
		part:Destroy()
	end
	table.clear(rig.Manifestations)
end

local function removeContained(rig: Rig)
	if rig.Contained then
		rig.Contained:Destroy()
		rig.Contained = nil
	end
end

-- Anchored, untagged copy of the anomaly's model standing in the cell.
local function showContained(rig: Rig, chamber: Chamber)
	removeContained(rig)
	local def = if chamber.AnomalyId then AnomalyDefinitions.get(chamber.AnomalyId) else nil
	if def == nil or chamber.Uid == nil then
		return
	end
	local cf = rig.Core.WorldCFrame * CFrame.new(0, def.Model.HoverHeight, 0) * CFrame.Angles(0, math.pi, 0)
	local model = AnomalyModels.build(def, cf, chamber.Uid)
	model.Name = "ContainedAnomaly"
	model:RemoveTag(Keys.Tags.Anomaly)
	model:SetAttribute(A.AnomalyState, "Contained")
	for _, d in model:GetDescendants() do
		if d:IsA("AlignPosition") or d:IsA("AlignOrientation") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			-- Only the root is anchored: the other parts hang on welds and Motor6Ds
			-- so the client can animate them (AnomalyAnimationController).
			d.Anchored = d == model.PrimaryPart
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	-- A Mimic is shown in its true form; updateNeedEffects puts the disguise on.
	AnomalyModels.setDisguised(model, false)
	rig.ShowingDisguise = false
	model.Parent = rig.Room
	rig.Contained = model
end

local function setCellOpen(rig: Rig, open: boolean)
	local front = rig.CellFront
	if front then
		front.Transparency = if open then 1 else Theme.Styles.ContainmentGlass.Transparency or 0.6
		front.CanCollide = not open
		front.CanQuery = not open
	end
	local debris = rig.Room:FindFirstChild("BreachDebris")
	if not open and debris then
		debris:Destroy()
	end
end

local function spawnManifestation(rig: Rig)
	local cell = ChamberLayout.Cell
	local x = rng:range(-10, 10)
	local z = if rng:chance(0.5) then rng:range(-14, cell.Front - 2) else rng:range(cell.Front + 1, cell.Center + 8)
	if math.abs(x) < cell.HalfWidth + 1 and z > cell.Front then
		x = (cell.HalfWidth + 2) * (if x < 0 then -1 else 1)
	end
	local size = rng:range(1, 1.8)
	local part = Instance.new("Part")
	part.Name = "Manifestation"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size * 0.6, size)
	part.CFrame = rig.Core.WorldCFrame * CFrame.new(x, size * 0.3, z - cell.Center)
	part.Color = Theme.Styles.Residue.Color
	part.Material = Enum.Material.Neon
	part.Transparency = 0.35
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = rig.Room
	table.insert(rig.Manifestations, part)
end

local function updateSign(rig: Rig, chamber: Chamber)
	local label = rig.SignLabel
	if label == nil then
		return
	end
	local title = `CONTAINMENT {rig.Slot}`
	local text = if chamber.State == "Empty"
		then `{title}\nSTATUS: EMPTY`
		elseif chamber.State == "Breached" then `{title}\n!! BREACH !!`
		else `{title}\n{string.upper(nameOf(chamber.AnomalyId))}: {string.upper(chamber.Status)}`
	if label.Text ~= text then
		label.Text = text
	end
end

local function updatePrompts(rig: Rig, chamber: Chamber, now: number)
	local req = manager:RequirementOf(chamber)
	local disrupted = now < rig.DisruptedUntil
	for device, prompt in rig.Prompts do
		local enabled, action, object = false, "", ""
		if device == "TransferTerminal" then
			if chamber.State == "Empty" then
				enabled, action, object = true, "Transfer anomaly", `Chamber {rig.Slot}: empty`
			elseif chamber.State == "Contained" then
				enabled, action = true, "Retrieve anomaly"
				object = `{nameOf(chamber.AnomalyId)} ({chamber.Status})`
			end
		elseif chamber.State == "Contained" and req and req.Device == device then
			enabled, action = true, req.Label
			object = if chamber.NeedActive then "MAINTENANCE NEEDED" else "Nominal"
			prompt.HoldDuration = req.HoldDuration
		elseif chamber.State == "Contained" and req then
			-- Steps before the final device (Colossus check; the Unknown's check and
			-- recalibration): only the next step in order is offered, while needed.
			local steps = ContainmentManager.stepsOf(req)
			local done = manager:StepsDone(chamber)
			for i, step in steps do
				if step.Device == device then
					local open = chamber.NeedActive and i == done + 1
					enabled, action = open, step.Label
					object = if open
						then (if #steps > 1 then `STAGE {i} OF {#steps + 1}` else "STRUCTURAL STRESS")
						elseif chamber.NeedActive and i > done then "Waiting for the previous step"
						else "Nominal"
					prompt.HoldDuration = step.Duration or 2
				end
			end
		end
		if disrupted then
			enabled, object = false, "Equipment disrupted"
		end
		if prompt.Enabled ~= enabled then
			prompt.Enabled = enabled
		end
		if prompt.ActionText ~= action then
			prompt.ActionText = action
		end
		if prompt.ObjectText ~= object then
			prompt.ObjectText = object
		end
	end
	-- Device screens turn red while their maintenance is overdue.
	for device, light in rig.Lights do
		local overdue = false
		if chamber.NeedActive and req ~= nil then
			overdue = req.Device == device
			for i, step in ContainmentManager.stepsOf(req) do
				overdue = overdue or (step.Device == device and i > manager:StepsDone(chamber))
			end
		end
		local accent = Theme.Styles.Screen.Color
		for _, list in { ChamberLayout.Devices, ChamberLayout.Consoles } do
			for _, d in list do
				if d.Name == device then
					accent = (Theme.Styles :: any)[d.Accent].Color
				end
			end
		end
		local color = if overdue then Theme.Styles.Emergency.Color else accent
		if light.Color ~= color then
			light.Color = color
		end
	end
	if rig.Camera then
		local fault = chamber.NeedActive and chamber.AnomalyKey == "Watcher"
		local color = if fault then Theme.Styles.Emergency.Color else Theme.Styles.MetalDark.Color
		if rig.Camera.Color ~= color then
			rig.Camera.Color = color
			rig.Camera.Material = if fault then Enum.Material.Neon else Enum.Material.Metal
		end
	end
end

-- Phase 7E: this chamber's research income within its facility (duplicate research
-- and the owner's Applied Research bonus, the same rule EconomyService pays by).
local function incomeOf(chamber: Chamber): Income.Rate
	local list = ContainmentService:GetChambers(chamber.FacilityId)
	local upgrades = facilityUpgrades[chamber.FacilityId]
	local rates = Income.rates(list, EconomyConfig, if upgrades then upgrades.ResearchBonus else 0)
	for i, c in list do
		if c == chamber then
			return rates[i]
		end
	end
	return { Base = 0, Multiplier = 0, Duplicate = 1, Rate = 0 }
end

-- Writes the chamber's state to its room model (read by the dashboard and effects).
local function publish(rig: Rig, chamber: Chamber, now: number)
	local room = rig.Room
	local req = manager:RequirementOf(chamber)
	local contained = chamber.State == "Contained"
	local need = if contained and req then req.Need else ""
	local status = if contained and chamber.NeedActive then NEED_STATUS[need] else nil
	setIfChanged(room, A.ChamberState, chamber.State)
	setIfChanged(room, A.ChamberAnomalyId, chamber.AnomalyId or "")
	setIfChanged(room, A.ChamberUid, chamber.Uid or "")
	setIfChanged(room, A.Stability, if chamber.State == "Empty" then 0 else math.floor(chamber.Stability + 0.5))
	setIfChanged(room, A.StabilityStatus, if chamber.State == "Breached" then "Breach" else chamber.Status)
	setIfChanged(room, A.ChamberNeed, need)
	setIfChanged(room, A.NeedActive, contained and chamber.NeedActive)
	setIfChanged(room, A.SecurityStatus, if status then status.Security else "Nominal")
	local power = if status then status.Power else "Online"
	if now < rig.DisruptedUntil then
		power = "Disrupted"
	end
	setIfChanged(room, A.PowerStatus, power)
	local rate = incomeOf(chamber)
	setIfChanged(room, A.IncomeRate, math.floor(rate.Rate + 0.5))
	setIfChanged(room, A.IncomeMultiplier, math.floor(rate.Duplicate * 100 + 0.5) / 100)
	updateSign(rig, chamber)
	updatePrompts(rig, chamber, now)
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

local REFUSALS = {
	UnknownChamber = "Unknown chamber",
	NotOwner = "Only the facility owner can do that",
	TooFar = "Move closer to the chamber",
	Occupied = "Chamber already holds an anomaly",
	Breached = "Chamber is breached: recapture the anomaly first",
	NotInInventory = "That anomaly is not in your cells",
	UnknownAnomaly = "Unknown anomaly",
	Empty = "Chamber is empty",
	Unstable = "Too unstable to move: stabilise it above 50% first",
	InventoryFull = "Your containment cells are full",
	WrongDevice = "This anomaly does not need that",
	NeedsReinforced = "This anomaly needs Reinforced Containment (facility upgrade)",
	NeedsBackupPower = "This anomaly needs the Backup Power System (facility upgrade)",
	AlreadyDone = "Already done: go on to the next step",
	OutOfOrder = "Do the earlier maintenance step first",
	StepsPending = "Finish the earlier maintenance steps first",
	NotNeeded = "No maintenance needed right now",
	Unavailable = "Not available",
}

local function refuse(player: Player, reason: string?)
	alert(player, "Refused", { Reason = reason, Text = REFUSALS[reason or ""] or "Not possible" })
	log:Debug(`{player.Name} containment action refused: {reason}`)
end

local function onStore(player: Player, facilityId: number, slot: string, uid: string)
	local chamber, reason = manager:Store(player, facilityId, slot, uid, os.clock())
	if chamber == nil then
		refuse(player, reason)
		return
	end
	local rig = rigs[chamber.Key]
	if rig then
		showContained(rig, chamber)
		publish(rig, chamber, os.clock())
	end
	CaptureService:SendInventory(player)
	alert(player, "Stored", { Slot = slot, AnomalyId = chamber.AnomalyId })
	log:Info(`{player.Name} stored {nameOf(chamber.AnomalyId)} ({uid}) in chamber {chamber.Key}`)
	for _, listener in storedListeners do
		task.spawn(listener, player, chamber)
	end
end

local function onTransfer(player: Player, rig: Rig)
	local chamber = manager:Get(rig.FacilityId, rig.Slot)
	if chamber == nil then
		return
	end
	if chamber.State == "Contained" then
		local item, reason = manager:Retrieve(player, rig.FacilityId, rig.Slot)
		if item == nil then
			refuse(player, reason)
			return
		end
		removeContained(rig)
		clearManifestations(rig)
		publish(rig, chamber, os.clock())
		CaptureService:SendInventory(player)
		alert(player, "Retrieved", { Slot = rig.Slot, AnomalyId = item.AnomalyId })
		log:Info(`{player.Name} retrieved {nameOf(item.AnomalyId)} ({item.Uid}) from chamber {chamber.Key}`)
		return
	end
	if chamber.State ~= "Empty" then
		refuse(player, chamber.State == "Breached" and "Breached" or "Occupied")
		return
	end
	if FacilityService:GetOwner(rig.FacilityId) ~= player then
		refuse(player, "NotOwner")
		return
	end
	local items = {}
	for _, item in CaptureService:GetInventory(player) do
		table.insert(items, { Uid = item.Uid, AnomalyId = item.AnomalyId })
	end
	NetService:FireClient("ContainmentChoose", player, { FacilityId = rig.FacilityId, Slot = rig.Slot, Items = items })
end

local function onMaintain(player: Player, rig: Rig, device: string)
	local chamber, reason = manager:Maintain(player, rig.FacilityId, rig.Slot, device, os.clock())
	if chamber == nil then
		refuse(player, reason)
		return
	end
	clearManifestations(rig)
	publish(rig, chamber, os.clock())
	alert(player, "Maintained", { Slot = rig.Slot, Device = device, Stability = math.floor(chamber.Stability) })
	log:Info(`{player.Name} maintained chamber {chamber.Key} ({device})`)
	for _, listener in maintainedListeners do
		task.spawn(listener, player, chamber)
	end
end

local updateNeedEffects: (rig: Rig, chamber: Chamber) -> () -- defined below

-- A maintenance step at a console (Colossus integrity check; the Unknown's check
-- and energy recalibration). ContainmentManager.Step checks owner, range, order and
-- the active need; equipment must not be disrupted. When the last step is done the
-- marks (cracks / tears) appear (updateNeedEffects). Pays nothing by itself.
local function onStep(player: Player, rig: Rig, device: string)
	if os.clock() < rig.DisruptedUntil then
		refuse(player, "Unavailable")
		return
	end
	local chamber, reason = manager:Step(player, rig.FacilityId, rig.Slot, device, os.clock())
	if chamber == nil then
		refuse(player, reason)
		return
	end
	local req = manager:RequirementOf(chamber)
	local steps = ContainmentManager.stepsOf(req)
	local done = manager:StepsDone(chamber)
	updateNeedEffects(rig, chamber)
	publish(rig, chamber, os.clock())
	local marks = req.Marks or req.Cracks or 2
	if req.Need == "Integrity" then
		alert(player, "IntegrityChecked", { Slot = rig.Slot, Cracks = marks }) -- Phase 7B toast
	else
		alert(player, "StepDone", {
			Slot = rig.Slot,
			Device = device,
			Step = done,
			Steps = #steps,
			Marks = if done >= #steps then marks else nil,
		})
	end
	log:Info(`{player.Name} did maintenance step {done}/{#steps} ({device}) on chamber {chamber.Key}`)
end

-- Shard crystal growths (scenery with a removal prompt; never an item or reward).
local function clearGrowths(rig: Rig)
	for _, model in rig.Growths do
		model:Destroy()
	end
	table.clear(rig.Growths)
	growths:Clear(ContainmentManager.keyOf(rig.FacilityId, rig.Slot))
	rig.GrowthNeedSince = nil
end

local function onRemoveGrowth(player: Player, rig: Rig, id: string)
	local key = ContainmentManager.keyOf(rig.FacilityId, rig.Slot)
	local model = rig.Growths[id]
	local root = rootOf(player)
	if model == nil or model.PrimaryPart == nil or root == nil then
		return
	end
	if FacilityService:GetOwner(rig.FacilityId) ~= player and not canAssist(player, rig.FacilityId) then
		refuse(player, "NotOwner")
		return
	end
	local site = (model.PrimaryPart :: BasePart).Position
	if (root.Position - site).Magnitude > ContainmentConfig.InteractRange then
		refuse(player, "TooFar")
		return
	end
	local removed, remaining = growths:Remove(key, id)
	if not removed then
		return -- already removed (double trigger): nothing happens twice
	end
	rig.Growths[id] = nil
	model:Destroy()
	if remaining > 0 then
		alert(player, "GrowthRemoved", {
			Slot = rig.Slot,
			Remaining = remaining,
			Repaired = model.Name == ChamberLayout.CrackName, -- a crack is repaired, not removed
			Sealed = model.Name == ChamberLayout.TearName, -- a reality tear is sealed
		})
		return
	end
	rig.GrowthSite = site
	local chamber = manager:Get(rig.FacilityId, rig.Slot)
	local req = if chamber then manager:RequirementOf(chamber) else nil
	onMaintain(player, rig, if req then req.Device else ChamberLayout.GrowthName)
	rig.GrowthSite = nil
end

local function spawnGrowths(rig: Rig, chamber: Chamber, count: number)
	local key = ContainmentManager.keyOf(rig.FacilityId, rig.Slot)
	local area = ChamberLayout.GrowthArea
	local cell = ChamberLayout.Cell
	local req = manager:RequirementOf(chamber) or {}
	local cracks = req.Need == "Integrity"
	local tears = req.Need == "Reality"
	local name = if cracks
		then ChamberLayout.CrackName
		elseif tears then ChamberLayout.TearName
		else ChamberLayout.GrowthName
	for _, id in growths:Start(key, count) do
		local x = rng:range(area.MinX, area.MaxX)
		local z = rng:range(area.MinZ, area.MaxZ)
		local model
		if tears then
			local cf = rig.Core.WorldCFrame * CFrame.new(x, 0, z - cell.Center)
			model = AnomalyModels.realityTear(cf, rng:range(0.9, 1.15))
		elseif cracks then
			local cf = rig.Core.WorldCFrame
				* CFrame.new(x, 0, z - cell.Center)
				* CFrame.Angles(0, rng:range(0, 6.28), 0)
			model = AnomalyModels.structuralCrack(cf, rng:range(0.9, 1.2))
		else
			local cf = rig.Core.WorldCFrame
				* CFrame.new(x, 0, z - cell.Center)
				* CFrame.Angles(rng:range(-0.25, 0.25), rng:range(0, 6.28), rng:range(-0.25, 0.25))
			model = AnomalyModels.crystalGrowth(cf, rng:range(0.9, 1.25))
		end
		model.Name = name
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ChamberPrompt"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.ActionText = req.Label or "Remove crystal"
		prompt.ObjectText = `Chamber {rig.Slot}`
		prompt.HoldDuration = req.HoldDuration or 1.2
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute(A.ChamberDevice, name)
		prompt:AddTag(Keys.Tags.ChamberPrompt)
		prompt.Parent = model.PrimaryPart
		prompt.Triggered:Connect(function(player: Player)
			if rigs[key] == rig then
				onRemoveGrowth(player, rig, id)
			end
		end)
		model.Parent = rig.Room
		rig.Growths[id] = model
	end
end

-- Need-specific chamber effects, every tick:
--   Crystals: growths exist exactly while the Shard's need is active
--   Verification: the contained Mimic shows its human shape while unverified
function updateNeedEffects(rig: Rig, chamber: Chamber)
	local req = manager:RequirementOf(chamber)
	local contained = chamber.State == "Contained"
	local need = if contained and req then req.Need else nil
	if need == "Crystals" and chamber.NeedActive then
		if rig.GrowthNeedSince ~= chamber.NeedSince then
			clearGrowths(rig)
			rig.GrowthNeedSince = chamber.NeedSince
			spawnGrowths(rig, chamber, req.Growths or 3)
		end
	elseif
		(need == "Integrity" or need == "Reality")
		and chamber.NeedActive
		and #ContainmentManager.stepsOf(req) > 0
		and manager:StepsComplete(chamber)
	then
		-- Cracks (Colossus) / reality tears (Unknown) exist from the last step until
		-- the last one is repaired or sealed.
		if rig.GrowthNeedSince ~= chamber.NeedSince then
			clearGrowths(rig)
			rig.GrowthNeedSince = chamber.NeedSince
			spawnGrowths(rig, chamber, req.Marks or req.Cracks or 2)
		end
	elseif next(rig.Growths) ~= nil or rig.GrowthNeedSince ~= nil then
		clearGrowths(rig)
	end
	local disguise = need == "Verification" and chamber.NeedActive
	if rig.Contained and rig.ShowingDisguise ~= disguise then
		rig.ShowingDisguise = disguise
		AnomalyModels.setDisguised(rig.Contained, disguise)
	end
	-- Acoustics: while the suppressor is out of tune, the Echo calls through the glass.
	if need == "Acoustics" and chamber.NeedActive and rig.Contained then
		local now = os.clock()
		if now >= (rig.NextEchoCall or 0) then
			rig.NextEchoCall = now + 6
			local calls = rig.Contained:GetAttribute(A.EchoCall) or 0
			rig.Contained:SetAttribute(A.EchoCall, calls + 1)
		end
	end
end

---------------------------------------------------------------------------
-- Rigging facilities (on every build and rebuild)
---------------------------------------------------------------------------

local function makePrompt(rig: Rig, device: string, part: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChamberPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = ContainmentConfig.InteractRange - 4
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = if device == "TransferTerminal" then 0.4 else 1.5
	prompt.Enabled = device == "TransferTerminal"
	prompt.ActionText = if device == "TransferTerminal" then "Transfer anomaly" else ""
	prompt.ObjectText = ""
	prompt.UIOffset = Vector2.new(0, 0)
	prompt:SetAttribute(A.ChamberDevice, device)
	prompt:AddTag(Keys.Tags.ChamberPrompt)
	prompt.Parent = part
	rig.Prompts[device] = prompt
	prompt.Triggered:Connect(function(player: Player)
		if rigs[ContainmentManager.keyOf(rig.FacilityId, rig.Slot)] ~= rig then
			return -- facility was rebuilt
		end
		if device == "TransferTerminal" then
			onTransfer(player, rig)
		elseif ChamberLayout.isConsole(device) then
			-- A console is a step (check / recalibration before marks), or the final
			-- device itself (the Eclipse's EnergyConsole).
			local chamber = manager:Get(rig.FacilityId, rig.Slot)
			local req = if chamber then manager:RequirementOf(chamber) else nil
			if req and req.Device == device then
				onMaintain(player, rig, device)
			else
				onStep(player, rig, device)
			end
		else
			onMaintain(player, rig, device)
		end
	end)
end

local function rigFacility(facilityId: number, facility: Model)
	local rooms = facility:FindFirstChild("Rooms")
	if rooms == nil then
		return
	end
	for _, room in rooms:GetChildren() do
		if not room:IsA("Model") or room:GetAttribute(A.RoomType) ~= "Containment" then
			continue
		end
		local slot = string.match(room.Name, "(%u)$")
		if slot == nil or not table.find(SLOTS, slot) then
			continue
		end
		local existing = rigs[ContainmentManager.keyOf(facilityId, slot)]
		if existing and existing.Room == room then
			continue -- already rigged (an expansion chamber was added to this facility)
		end
		local core = room:FindFirstChild(ChamberLayout.CoreName, true)
		if core == nil or not core:IsA("Attachment") then
			log:Error(`{facility.Name}/{room.Name} has no {ChamberLayout.CoreName}`)
			continue
		end
		local sign = room:FindFirstChild("RoomSign")
		local label = sign and sign:FindFirstChildWhichIsA("TextLabel", true)
		local front = room:FindFirstChild(ChamberLayout.CellFrontName)
		local camera = room:FindFirstChild("Camera")
		local rig: Rig = {
			FacilityId = facilityId,
			Slot = slot,
			Room = room,
			Facility = facility,
			Core = core,
			CellFront = if front and front:IsA("BasePart") then front else nil,
			Camera = if camera and camera:IsA("BasePart") then camera else nil,
			SignLabel = if label and label:IsA("TextLabel") then label else nil,
			Devices = {},
			Lights = {},
			Prompts = {},
			Contained = nil,
			Manifestations = {},
			NextManifestAt = 0,
			DisruptedUntil = 0,
			Growths = {},
			GrowthSite = nil,
			GrowthNeedSince = nil,
			ShowingDisguise = false,
		}
		for _, list in { ChamberLayout.Devices, ChamberLayout.Consoles } do
			for _, d in list do
				local part = room:FindFirstChild(d.Name)
				local light = room:FindFirstChild(d.Name .. "Light")
				if part and part:IsA("BasePart") then
					rig.Devices[d.Name] = part
					makePrompt(rig, d.Name, part)
				end
				if light and light:IsA("BasePart") then
					rig.Lights[d.Name] = light
				elseif part and part:IsA("BasePart") and ChamberLayout.isConsole(d.Name) then
					rig.Lights[d.Name] = part -- a console is its own indicator
				end
			end
		end
		room:SetAttribute(A.ChamberSlot, slot)
		room:AddTag(Keys.Tags.ContainmentChamber)
		local key = ContainmentManager.keyOf(facilityId, slot)
		rigs[key] = rig
		local chamber = manager:Get(facilityId, slot)
		if chamber == nil then
			manager:AddFacility(facilityId, { slot })
			chamber = manager:Get(facilityId, slot)
		end
		publish(rig, chamber :: Chamber, os.clock())
	end
end

local function onReleased(facilityId: number, player: Player)
	if DataService then
		DataService:Capture(player, facilityId) -- save what is in the chambers first
	end
	local cleared = manager:ClearFacility(facilityId)
	for _, slot in SLOTS do
		local key = ContainmentManager.keyOf(facilityId, slot)
		local rig = rigs[key]
		if rig then
			removeContained(rig)
			clearManifestations(rig)
		end
		if not table.find(BASE_SLOTS, slot) then
			-- Expansion chambers belonged to the leaving owner's upgrades.
			manager:RemoveChamber(facilityId, slot)
			rigs[key] = nil
		end
	end
	facilityUpgrades[facilityId] = nil
	if #cleared > 0 then
		log:Info(`{player.Name} left: cleared {#cleared} chamber(s) of facility {facilityId}`)
	end
	for _, listener in clearedListeners do
		task.spawn(listener, facilityId, cleared)
	end
end

---------------------------------------------------------------------------
-- Dashboard feed (sent to the owner, so it works even when the facility is
-- streamed out on their client)
---------------------------------------------------------------------------

local function snapshot(facilityId: number): { [string]: any }
	local chambers = {}
	local now = os.clock()
	for _, slot in SLOTS do
		local chamber = manager:Get(facilityId, slot)
		local rig = rigs[ContainmentManager.keyOf(facilityId, slot)]
		if chamber and rig then
			local room = rig.Room
			table.insert(chambers, {
				Slot = slot,
				State = chamber.State,
				AnomalyId = chamber.AnomalyId or "",
				Stability = room:GetAttribute(A.Stability) or 0,
				Status = room:GetAttribute(A.StabilityStatus) or "Empty",
				Need = room:GetAttribute(A.ChamberNeed) or "",
				NeedActive = room:GetAttribute(A.NeedActive) == true,
				Security = room:GetAttribute(A.SecurityStatus) or "Nominal",
				Power = if now < rig.DisruptedUntil then "Disrupted" else room:GetAttribute(A.PowerStatus) or "Online",
				Income = room:GetAttribute(A.IncomeRate) or 0,
				Duplicate = room:GetAttribute(A.IncomeMultiplier) or 1,
			})
		end
	end
	local total = 0
	for _, c in chambers do
		total += c.Income
	end
	local upgrades = facilityUpgrades[facilityId]
	local bonus = Income.bonusOf(if upgrades then upgrades.ResearchBonus else 0, EconomyConfig)
	return { FacilityId = facilityId, Chambers = chambers, IncomePerMinute = total, ResearchBonus = bonus }
end

local function encode(data: { [string]: any }): string
	local parts = {}
	for _, c in data.Chambers do
		table.insert(
			parts,
			`{c.Slot}|{c.State}|{c.AnomalyId}|{c.Stability}|{c.Status}|{c.Need}|{c.NeedActive}|{c.Security}|{c.Power}|{c.Income}|{c.Duplicate}`
		)
	end
	-- Phase 7E: the research bonus too, so buying Applied Research refreshes the label.
	return table.concat(parts, ";") .. `;R{data.ResearchBonus or 0}`
end

local function sendDashboards(force: boolean?)
	for _, id in FacilityService:GetFacilityIds() do
		local owner: Player? = FacilityService:GetOwner(id)
		if owner == nil then
			lastDashboard[id] = nil
			continue
		end
		local data = snapshot(id)
		local key = `{owner.UserId}#{encode(data)}`
		if force or lastDashboard[id] ~= key then
			lastDashboard[id] = key
			NetService:FireClient("ContainmentDashboard", owner, data)
		end
	end
end

---------------------------------------------------------------------------
-- Update loop
---------------------------------------------------------------------------

local function handleEvent(event: ContainmentManager.Event, now: number)
	local chamber = event.Chamber
	local rig = rigs[chamber.Key]
	local owner: Player? = FacilityService:GetOwner(chamber.FacilityId)
	if event.Kind == "NeedStarted" then
		local req = manager:RequirementOf(chamber)
		alert(owner, "Need", {
			Slot = chamber.Slot,
			AnomalyId = chamber.AnomalyId,
			Need = if req then req.Need else "",
			Text = if req then req.Label else "",
		})
	elseif event.Kind == "StatusChanged" then
		if event.New == "Warning" or event.New == "Critical" then
			alert(owner, "Status", { Slot = chamber.Slot, AnomalyId = chamber.AnomalyId, Status = event.New })
		end
		if event.New ~= "Critical" and rig then
			clearManifestations(rig)
		end
	elseif event.Kind == "Breach" then
		if rig then
			removeContained(rig)
			clearManifestations(rig)
			publish(rig, chamber, now)
			for _, listener in breachListeners do
				task.spawn(listener, chamber, rig)
			end
		end
	end
end

local function tick(dt: number)
	local now = os.clock()
	for _, event in manager:Tick(dt, now) do
		handleEvent(event, now)
	end
	for key, rig in rigs do
		local chamber = manager:Get(rig.FacilityId, rig.Slot)
		if chamber == nil or rig.Room.Parent == nil then
			rigs[key] = nil
			continue
		end
		-- The Blob seeps harmless residue out of its cell while Critical.
		if chamber.State == "Contained" and chamber.AnomalyKey == "Blob" and chamber.Status == "Critical" then
			local m = ContainmentConfig.Manifestations
			if #rig.Manifestations < m.Max and now >= rig.NextManifestAt then
				rig.NextManifestAt = now + m.Interval
				spawnManifestation(rig)
			end
		end
		publish(rig, chamber, now)
		updateNeedEffects(rig, chamber)
	end
	sendDashboards()
end

---------------------------------------------------------------------------
-- Studio-only debug hook (never created in live servers)
---------------------------------------------------------------------------

local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_ContainmentDebug"
	-- Command bar (server): game.ServerStorage.CTU_ContainmentDebug:Invoke("SetStability", 1, "A", 10, true)
	hook.OnInvoke = function(command: string, ...: any)
		local args = { ... }
		if command == "SetStability" then
			-- ("SetStability", facilityId, slot, value, startNeed, agedCritical)
			manager:DebugSet(args[1], args[2], args[3], args[4], os.clock(), args[5])
			return "ok"
		elseif command == "Store" then
			-- ("Store", playerName, facilityId, slot, uid): same path as the ContainmentStore remote.
			local player = Players:FindFirstChild(args[1])
			if player and player:IsA("Player") then
				onStore(player, args[2], args[3], args[4])
				return "sent"
			end
			return "bad args"
		elseif command == "Capture" then
			-- ("Capture", playerName, uid): same path as the CaptureStart remote.
			local player = Players:FindFirstChild(args[1])
			if player and player:IsA("Player") then
				CaptureService:DebugStart(player, args[2])
				return "sent"
			end
			return "bad args"
		elseif command == "Give" then
			-- ("Give", playerName, anomalyId): adds a test anomaly to a player's cells.
			local player = Players:FindFirstChild(args[1])
			if player == nil or not player:IsA("Player") or AnomalyDefinitions.get(args[2]) == nil then
				return "bad args"
			end
			local uid = Uid.new("D")
			local ok, reason = CaptureService:GetInventoryStore():Add(player, {
				Uid = uid,
				AnomalyId = args[2],
				CapturedAt = os.time(),
			})
			CaptureService:SendInventory(player)
			return if ok then uid else reason
		elseif command == "State" then
			local out = {}
			for _, chamber in manager:Chambers() do
				if chamber.State ~= "Empty" then
					table.insert(
						out,
						string.format(
							"%s %s %s %.1f %s need=%s",
							chamber.Key,
							chamber.State,
							tostring(chamber.Uid),
							chamber.Stability,
							chamber.Status,
							tostring(chamber.NeedActive)
						)
					)
				end
			end
			return table.concat(out, "\n")
		end
		return "unknown command"
	end
	hook.Parent = ServerStorage
	log:Info("Studio debug hook ready: ServerStorage.CTU_ContainmentDebug")
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function ContainmentService:Init(services: { [string]: any })
	FacilityService = services.FacilityService
	CaptureService = services.CaptureService
	AnomalyService = services.AnomalyService
	NetService = services.NetService
	DataService = services.DataService
	assert(
		FacilityService and CaptureService and AnomalyService and NetService,
		"ContainmentService needs FacilityService, CaptureService, AnomalyService and NetService"
	)
	manager = ContainmentManager.new(world, CaptureService:GetInventoryStore(), ContainmentConfig)

	NetService:Connect(
		"ContainmentStore",
		Validate.Args(Validate.Integer(1, 64), Validate.OneOf(SLOTS), Validate.String(32)),
		onStore
	)
end

function ContainmentService:Start()
	FacilityService:OnBuilt(rigFacility)
	FacilityService:OnReleased(onReleased)
	createDebugHook()

	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulated += dt
		if accumulated < ContainmentConfig.TickInterval then
			return
		end
		local step = accumulated
		accumulated = 0
		local ok, err = pcall(tick, step)
		if not ok then
			log:Error("Containment tick failed: " .. tostring(err))
		end
	end)
	log:Info(`Ready: {#FacilityService:GetFacilityIds() * #BASE_SLOTS} chambers`)
end

---------------------------------------------------------------------------
-- API for BreachService
---------------------------------------------------------------------------

-- Called with (chamber, rig) when a chamber breaches (once per breach).
function ContainmentService:OnBreach(listener: (Chamber, Rig) -> ())
	table.insert(breachListeners, listener)
end

-- Called with (facilityId, chambers as they were) when an owner leaves.
function ContainmentService:OnCleared(listener: (number, { Chamber }) -> ())
	table.insert(clearedListeners, listener)
end

function ContainmentService:GetRig(facilityId: number, slot: string): Rig?
	return rigs[ContainmentManager.keyOf(facilityId, slot)]
end

function ContainmentService:GetChamberByUid(uid: string): Chamber?
	return manager:GetByUid(uid)
end

function ContainmentService:SetCellOpen(rig: Rig, open: boolean)
	setCellOpen(rig, open)
end

-- The escaped anomaly `uid` was recaptured: back in its cell. Returns the chamber or nil.
function ContainmentService:CompleteRecapture(uid: string): Chamber?
	local now = os.clock()
	local chamber = manager:CompleteRecapture(uid, now)
	if chamber == nil then
		return nil
	end
	local rig = rigs[chamber.Key]
	if rig then
		setCellOpen(rig, false)
		showContained(rig, chamber)
		publish(rig, chamber, now)
	end
	return chamber
end

-- Void pulse near a facility's equipment: its chamber prompts stop working briefly.
function ContainmentService:DisruptEquipment(facilityId: number, position: Vector3, radius: number, duration: number)
	local now = os.clock()
	local upgrades = facilityUpgrades[facilityId]
	duration *= if upgrades then upgrades.DisruptionMultiplier else 1 -- Backup Power
	for _, slot in SLOTS do
		local rig = rigs[ContainmentManager.keyOf(facilityId, slot)]
		if rig and (rig.Core.WorldPosition - position).Magnitude <= radius + 20 then
			rig.DisruptedUntil = math.max(rig.DisruptedUntil, now + duration)
			local chamber = manager:Get(facilityId, slot)
			if chamber then
				publish(rig, chamber, now)
			end
		end
	end
end

---------------------------------------------------------------------------
-- API for the economy (Phase 5)
---------------------------------------------------------------------------

-- Called with (player, chamber) after a player stores an anomaly.
function ContainmentService:OnStored(listener: (Player, Chamber) -> ())
	table.insert(storedListeners, listener)
end

-- Called with (player, chamber) after a successful maintenance interaction.
function ContainmentService:OnMaintained(listener: (Player, Chamber) -> ())
	table.insert(maintainedListeners, listener)
end

-- Phase 7D: lets non-owners maintain a facility while `rule(player, facilityId)` is
-- true (Containment Crisis); nil turns it off. Store and retrieve stay owner-only.
function ContainmentService:SetAssistRule(rule: ((player: Player, facilityId: number) -> boolean)?)
	assistRule = rule
end

-- The facility's chambers that are built (rigged), in slot order.
function ContainmentService:GetChambers(facilityId: number): { Chamber }
	local list = {}
	for _, slot in SLOTS do
		local chamber = manager:Get(facilityId, slot)
		if chamber and rigs[chamber.Key] then
			table.insert(list, chamber)
		end
	end
	return list
end

local function applyVisuals(facilityId: number)
	local upgrades = facilityUpgrades[facilityId]
	if upgrades == nil then
		return
	end
	for _, slot in SLOTS do
		local rig = rigs[ContainmentManager.keyOf(facilityId, slot)]
		if rig then
			if upgrades.Reinforced then
				UpgradeVisuals.reinforceChamber(rig.Room)
			end
			if upgrades.Feeder then
				UpgradeVisuals.feeder(rig.Room)
			end
		end
	end
end

-- Facility upgrade effects (from EconomyService); replaces earlier ones.
function ContainmentService:SetFacilityUpgrades(facilityId: number, effects: any)
	manager:SetModifiers(facilityId, {
		DecayMultiplier = effects.DecayMultiplier,
		NeedIntervalMultiplier = effects.NeedIntervalMultiplier,
		NeedDecayMultiplier = effects.NeedDecayMultiplier,
		Reinforced = effects.Owned.ReinforcedContainment == true,
		BackupPower = effects.Owned.BackupPower == true,
	})
	facilityUpgrades[facilityId] = {
		DisruptionMultiplier = effects.DisruptionMultiplier,
		Reinforced = effects.Owned.ReinforcedContainment == true,
		Feeder = effects.Owned.AutomaticFeeder == true,
		ResearchBonus = effects.ResearchBonus or 0,
	}
	local facility = FacilityService:GetFacilityModel(facilityId)
	if facility and effects.Owned.BackupPower then
		UpgradeVisuals.backupPower(facility)
	end
	if facility then
		local owned = {}
		for id in effects.Owned do
			table.insert(owned, id)
		end
		table.sort(owned)
		facility:SetAttribute(A.Upgrades, table.concat(owned, ","))
	end
	applyVisuals(facilityId)
end

function ContainmentService:GetManager(): ContainmentManager.Manager
	return manager
end

-- A returning owner's saved chambers (profile Chambers) go back into facility
-- `facilityId`. Returns ProfileSections.ChamberResult.
function ContainmentService:RestoreChambers(facilityId: number, saved: { [string]: any }): any
	local now = os.clock()
	local result = ProfileSections.applyChambers({ Containment = manager } :: any, facilityId, saved, now)
	for _, slot in result.Restored do
		local chamber = manager:Get(facilityId, slot)
		local rig = rigs[ContainmentManager.keyOf(facilityId, slot)]
		if chamber and rig then
			setCellOpen(rig, false)
			showContained(rig, chamber)
			publish(rig, chamber, now)
		end
	end
	sendDashboards(true)
	return result
end

-- Builds and rigs expansion chamber `slot` (C / D) at a facility. Returns true if it
-- exists afterwards.
function ContainmentService:AddExpansionChamber(facilityId: number, slot: string): boolean
	if table.find(SLOTS, slot) == nil or table.find(BASE_SLOTS, slot) then
		return false
	end
	local facility = FacilityService:GetFacilityModel(facilityId)
	local plotCF = FacilityService:GetPlotCFrame(facilityId)
	if facility == nil or plotCF == nil then
		return false
	end
	if rigs[ContainmentManager.keyOf(facilityId, slot)] == nil then
		FacilityBuilder.buildExpansionChamber(facility, plotCF, slot)
		rigFacility(facilityId, facility)
		applyVisuals(facilityId)
		log:Info(`Built expansion chamber {facilityId}:{slot}`)
	end
	return rigs[ContainmentManager.keyOf(facilityId, slot)] ~= nil
end

return ContainmentService
