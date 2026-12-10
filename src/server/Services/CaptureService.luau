--!strict
-- Capture equipment and captured-anomaly inventory, server side.
--
--   * Gives every character a Containment Scanner (rebuilt on respawn).
--   * Handles CaptureStart / CaptureStop from clients. All rules live in the pure
--     CaptureManager; this service supplies it with live world data (positions,
--     equipped tool, line of sight, observation) from the engine and AnomalyService.
--   * Ticks running attempts every TICK seconds and sends feedback to the player.
--   * Applies equipment disruption from anomalies (Void pulse, Watcher reach).
--   * Keeps the inventory (CaptureInventory) and sends it to its owner. It is saved
--     with the profile (DataService restores it on join); captures are refused until
--     the profile has loaded, and on leave the save snapshot is taken first.
--   * Emergency recapture (Phase 4): escaped anomalies are captured cooperatively and
--     go back to their owner's chamber (OnRecaptured -> BreachService), never into
--     the capturer's inventory.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local AttackShapes = require(Shared.Anomalies.AttackShapes)
local Equipment = require(Shared.Equipment)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local AnomaliesFolder = script.Parent.Parent.Anomalies
local CaptureInventory = require(AnomaliesFolder.CaptureInventory)
local CaptureManager = require(AnomaliesFolder.CaptureManager)
local ScannerTool = require(AnomaliesFolder.ScannerTool)
local DebugAccess = require(script.Parent.Parent.Util.DebugAccess)
local ContainmentConfig = require(script.Parent.Parent.Containment.ContainmentConfig)

local log = Logger.new("CaptureService")

local TICK = 0.1

local CaptureService = {
	Priority = 50, -- after AnomalyService
}

local NetService: any
local AnomalyService: any
local DataService: any
local FacilityService: any
local ResearchService: any
local inventory: CaptureInventory.Inventory
local manager: CaptureManager.Manager
local scanners: { [Player]: Tool } = {}
local recapturedListeners: { (uid: string, helpers: { Player }) -> () } = {}
local recaptureHelpers: { [string]: { Player } } = {}
local capturedListeners: { (player: Player, uid: string, anomalyId: string) -> () } = {}
local scannerTier: { [Player]: string } = {}

local function aliveCharacter(player: Player): (Model?, BasePart?)
	local character = player.Character
	if character == nil or character.Parent == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	return character, root
end

-- Live data for CaptureManager. Keys are Player instances.
local world: CaptureManager.World = {
	getPlayer = function(player: any)
		if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
			return nil
		end
		local character, root = aliveCharacter(player)
		if character == nil or root == nil then
			return { Position = Vector3.zero, Alive = false, HasScanner = false }
		end
		local tool = scanners[player]
		return {
			Position = root.Position,
			Alive = true,
			HasScanner = tool ~= nil and tool.Parent == character,
			ScannerTier = Equipment.ScannerTiers[scannerTier[player] or "Standard"] or 0,
		}
	end,
	getAnomaly = function(uid: string)
		return AnomalyService:GetCaptureInfo(uid)
	end,
	hasLineOfSight = function(player: any, uid: string)
		return AnomalyService:HasLineOfSight(player, uid)
	end,
	isObserving = function(player: any, uid: string)
		return AnomalyService:IsObserving(player, uid)
	end,
}

local function feedback(player: Player, kind: string, data: { [string]: any })
	if player.Parent == Players then
		NetService:FireClient("CaptureFeedback", player, kind, data)
	end
end

local function sendInventory(player: Player)
	if player.Parent ~= Players then
		return
	end
	local items = {}
	for _, item in inventory:Get(player) do
		table.insert(items, { Uid = item.Uid, AnomalyId = item.AnomalyId })
	end
	NetService:FireClient("InventoryUpdate", player, { Capacity = inventory:CapacityOf(player), Items = items })
end

local function nameOf(anomalyId: string): string
	local def = AnomalyDefinitions.get(anomalyId)
	return if def then def.DisplayName else anomalyId
end

-- Who the anomaly treats as its capturer: the longest-running remaining capturer.
local function refreshCapturing(uid: string)
	local capturers = manager:CapturersOf(uid)
	AnomalyService:SetCapturing(uid, capturers[1])
end

local function handle(event: CaptureManager.Event)
	local player = event.Key :: Player
	if event.Kind == "Started" then
		refreshCapturing(event.Uid)
		feedback(player, "Started", {
			Uid = event.Uid,
			AnomalyId = event.AnomalyId,
			Duration = event.Duration,
			Progress = event.Progress,
			Recapture = event.Recapture,
		})
		log:Debug(`{player.Name} started capturing {nameOf(event.AnomalyId)} ({event.Uid})`)
	elseif event.Kind == "Interrupted" then
		refreshCapturing(event.Uid)
		feedback(player, "Interrupted", { Uid = event.Uid, AnomalyId = event.AnomalyId, Reason = event.Reason })
		log:Debug(`{player.Name} capture of {event.Uid} interrupted: {event.Reason}`)
	elseif event.Kind == "Success" and event.Recapture then
		-- One Success per helper in the same tick; the anomaly is returned once.
		local helpers = recaptureHelpers[event.Uid]
		if helpers == nil then
			helpers = {}
			recaptureHelpers[event.Uid] = helpers
			task.defer(function()
				recaptureHelpers[event.Uid] = nil
				AnomalyService:MarkCaptured(event.Uid)
				for _, listener in recapturedListeners do
					task.spawn(listener, event.Uid, helpers)
				end
			end)
		end
		table.insert(helpers, player)
		feedback(player, "Success", { Uid = event.Uid, AnomalyId = event.AnomalyId, Recapture = true })
		log:Info(`{player.Name} helped recapture {nameOf(event.AnomalyId)} ({event.Uid})`)
	elseif event.Kind == "Success" then
		AnomalyService:MarkCaptured(event.Uid)
		feedback(player, "Success", { Uid = event.Uid, AnomalyId = event.AnomalyId })
		sendInventory(player)
		for _, listener in capturedListeners do
			task.spawn(listener, player, event.Uid, event.AnomalyId)
		end
		log:Info(`{player.Name} captured {event.AnomalyId} {nameOf(event.AnomalyId)} ({event.Uid})`)
	end
end

local function disrupt(player: Player, duration: number)
	local now = os.clock()
	local event = manager:Disrupt(player, now, duration)
	feedback(player, "Disrupted", { Duration = duration })
	if event then
		handle(event)
	end
end

local function onCaptureStart(player: Player, uid: string)
	if DataService and not DataService:IsLoaded(player) then
		feedback(player, "Rejected", { Uid = uid, Reason = "NotReady" })
		return
	end
	local event, reason = manager:Start(player, uid, os.clock())
	if event then
		handle(event)
	else
		feedback(player, "Rejected", { Uid = uid, Reason = reason })
		log:Debug(`{player.Name} capture of {uid} refused: {reason}`)
	end
end

-- Phase 7E: Transfer to the Archive. The client confirmed in a dialog naming the
-- specimen and its rarity; the server re-checks everything. Nothing is paid, the
-- discovery record and archive statistics stay, and the uid can never come back.
local ARCHIVE_REFUSALS = {
	NotReady = "Your profile is still loading",
	NotHeld = "That specimen is not in your cells",
	Mismatch = "That specimen is not the one you confirmed",
	Capturing = "Finish or cancel your capture first",
	NotAtFacility = "Return to your facility to transfer specimens",
}

function CaptureService:ArchiveSpecimen(player: Player, uid: string, anomalyId: string): (boolean, string?)
	if DataService and not DataService:IsLoaded(player) then
		return false, "NotReady"
	end
	local held
	for _, item in inventory:Get(player) do
		if item.Uid == uid then
			held = item
		end
	end
	if held == nil then
		return false, "NotHeld"
	end
	if held.AnomalyId ~= anomalyId then
		return false, "Mismatch"
	end
	if manager:GetSession(player) then
		return false, "Capturing"
	end
	if FacilityService and not FacilityService:IsAtOwnFacility(player) then
		return false, "NotAtFacility"
	end
	local item = inventory:Archive(player, uid)
	if item == nil then
		return false, "NotHeld"
	end
	if ResearchService then
		ResearchService:RecordArchived(player, item.AnomalyId)
	end
	if DataService and DataService.RequestSave then
		DataService:RequestSave(player, "Archive") -- Phase 7F: do not wait for the autosave
	end
	sendInventory(player)
	log:Info(`{player.Name} transferred {item.AnomalyId} {nameOf(item.AnomalyId)} ({item.Uid}) to the archive`)
	return true
end

local function onArchive(player: Player, uid: string, anomalyId: string)
	local ok, reason = CaptureService:ArchiveSpecimen(player, uid, anomalyId)
	if ok then
		feedback(player, "Archived", { Uid = uid, AnomalyId = anomalyId })
	else
		feedback(player, "ArchiveRefused", {
			Uid = uid,
			AnomalyId = anomalyId,
			Reason = reason,
			Text = ARCHIVE_REFUSALS[reason or ""] or "Not possible",
		})
	end
end

local function onCaptureStop(player: Player)
	local event = manager:Stop(player, os.clock(), "Released")
	if event then
		handle(event)
	end
end

local function giveScanner(player: Player, character: Model)
	local backpack = player:WaitForChild("Backpack", 10)
	if backpack == nil or player.Character ~= character then
		return
	end
	local old = scanners[player]
	if old then
		old:Destroy()
	end
	local tool = ScannerTool.build()
	ScannerTool.applyTier(tool, scannerTier[player])
	tool.Parent = backpack
	scanners[player] = tool
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		giveScanner(player, character)
	end)
	if player.Character then
		task.spawn(giveScanner, player, player.Character)
	end
	sendInventory(player)
end

function CaptureService:Init(services: { [string]: any })
	NetService = services.NetService
	AnomalyService = services.AnomalyService
	DataService = services.DataService
	FacilityService = services.FacilityService
	ResearchService = services.ResearchService
	assert(NetService and AnomalyService, "CaptureService needs NetService and AnomalyService")

	inventory = CaptureInventory.new(Equipment.Inventory.Capacity)
	manager = CaptureManager.new(world, inventory, Equipment.Scanner, ContainmentConfig.Recapture)

	NetService:Connect("CaptureStart", Validate.Args(Validate.String(32)), onCaptureStart)
	NetService:Connect("CaptureStop", Validate.NoArgs, onCaptureStop)
	NetService:Connect("ArchiveSpecimen", Validate.Args(Validate.String(32), Validate.String(16)), onArchive)
end

function CaptureService:Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		if DataService then
			DataService:Capture(player) -- save snapshot before the inventory is cleared
		end
		inventory:Clear(player)
		local session = manager:GetSession(player)
		manager:RemovePlayer(player)
		if session then
			refreshCapturing(session.Uid)
			log:Debug(`{player.Name} left during a capture of {session.Uid}; attempt cancelled`)
		end
		scanners[player] = nil
		scannerTier[player] = nil
	end)

	AnomalyService:OnPulse(function(position: Vector3, radius: number, duration: number)
		for _, player in Players:GetPlayers() do
			local _, root = aliveCharacter(player)
			if root and (root.Position - position).Magnitude <= radius then
				disrupt(player, duration)
			end
		end
	end)
	-- Phase 7C: shaped strikes (the Unknown's fold lanes) and Eclipse blackouts also
	-- knock out the scanners of everyone caught in them.
	AnomalyService:OnShapedPulse(function(shape: AttackShapes.Attack, duration: number)
		for _, player in Players:GetPlayers() do
			local _, root = aliveCharacter(player)
			if root and AttackShapes.contains(shape, root.Position) then
				disrupt(player, duration)
			end
		end
	end)
	AnomalyService:OnBlackout(function(position: Vector3, radius: number, duration: number)
		for _, player in Players:GetPlayers() do
			local _, root = aliveCharacter(player)
			if root and (root.Position - position).Magnitude <= radius then
				disrupt(player, duration)
			end
		end
	end)
	AnomalyService:OnDisrupt(function(players: { Player }, duration: number)
		for _, player in players do
			disrupt(player, duration)
		end
	end)
	AnomalyService:OnRemoved(function(uid: string)
		for _, event in manager:AnomalyRemovedAll(uid, os.clock()) do
			handle(event)
		end
	end)

	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulated += dt
		if accumulated < TICK then
			return
		end
		accumulated = 0
		local ok, err = pcall(function()
			for _, event in manager:Tick(os.clock()) do
				handle(event)
			end
		end)
		if not ok then
			log:Error("Capture tick failed: " .. tostring(err))
		end
	end)
end

-- Forgets the player's inventory and scanner upgrade (debug reload; leaving does
-- the same in its PlayerRemoving handler).
function CaptureService:ForgetPlayer(player: Player)
	local session = manager:GetSession(player)
	manager:RemovePlayer(player)
	if session then
		refreshCapturing(session.Uid)
	end
	inventory:Clear(player)
	scannerTier[player] = nil
	manager:SetChannelMultiplier(player, 1)
	sendInventory(player)
end

-- Read-only copy of a player's captured anomalies.
function CaptureService:GetInventory(player: Player): { CaptureInventory.Item }
	return inventory:Get(player)
end

-- The inventory store itself, for ContainmentService (Take / Restore only).
function CaptureService:GetInventoryStore(): CaptureInventory.Inventory
	return inventory
end

function CaptureService:SendInventory(player: Player)
	sendInventory(player)
end

-- An escaped anomaly is back in the world: allow one recapture of it.
function CaptureService:ReopenForRecapture(uid: string)
	manager:Reopen(uid)
end

-- The escaped anomaly became an ordinary wild one (its owner left): it may be
-- captured into an inventory again.
function CaptureService:ReleaseToWild(uid: string)
	inventory:Forget(uid)
end

-- Studio testing aid (ContainmentService debug hook): the CaptureStart handler.
function CaptureService:DebugStart(player: Player, uid: string)
	if DebugAccess.enabled() then
		onCaptureStart(player, uid)
	end
end

-- Called after every successful wild capture (not emergency recaptures).
function CaptureService:OnCaptured(listener: (player: Player, uid: string, anomalyId: string) -> ())
	table.insert(capturedListeners, listener)
end

-- Scanner upgrade (Phase 5): capture time multiplier and the visible tier.
function CaptureService:SetScanner(player: Player, multiplier: number, tier: string?)
	manager:SetChannelMultiplier(player, multiplier)
	scannerTier[player] = tier
	local tool = scanners[player]
	if tool and tool.Parent then
		ScannerTool.applyTier(tool, tier)
	end
end

-- Quantum Scanner (Phase 7E): longer capture range for some rarities.
function CaptureService:SetRange(player: Player, multiplier: number, rarities: { string })
	manager:SetRangeMultiplier(player, multiplier, rarities)
end

-- Inventory Expansion (Phase 5).
function CaptureService:SetCapacity(player: Player, capacity: number)
	inventory:SetCapacity(player, capacity)
	sendInventory(player)
end

-- Called once per recaptured anomaly with everyone who was beaming at it.
function CaptureService:OnRecaptured(listener: (uid: string, helpers: { Player }) -> ())
	table.insert(recapturedListeners, listener)
end

return CaptureService
