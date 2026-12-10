--!strict
-- Research progression (Phase 5), server side: discoveries for the encyclopedia,
-- research contracts, experience and ranks. Rules live in the pure Progression
-- module; this service feeds it server-verified gameplay events only:
--
--   Captured     CaptureService:OnCaptured (a wild capture the server completed)
--   Discovered   ScanDiscover(uid) from the scanner, checked here (range + line of
--                sight from the server), and every capture
--   Contained    ContainmentService:OnStored
--   Maintained   ContainmentService:OnMaintained
--   Recaptured   CaptureService:OnRecaptured (every helper)
--   SecureTime   chamber stability, sampled on each income payout
--   Research XP  income actually paid (EconomyService:OnIncome)
--
-- Contract rewards are paid through the EconomyService ledger with once-only ids.
-- Progress is saved with the profile (DataService opens it from the save).
--
-- Phase 7A: archive statistics per species (encounters, captures, containments,
-- first sighting; saved, never rewarded) and zone access (Shared/ZoneAccess).
-- A disguised Mimic is never discovered: the scan only counts once it is revealed.

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)
local ZoneAccess = require(Shared.ZoneAccess)

local Server = script.Parent.Parent
local Progression = require(Server.Economy.Progression)
local DebugAccess = require(Server.Util.DebugAccess)
local AnomalyModels = require(Server.Anomalies.AnomalyModels)

local log = Logger.new("ResearchService")

local ResearchService = {
	Priority = 85, -- after EconomyService (uses its ledger)
}

local NetService: any
local EconomyService: any
local CaptureService: any
local ContainmentService: any
local AnomalyService: any
local FacilityService: any
local DataService: any

local progression: Progression.Progression

local function keyOf(anomalyId: string?): string?
	local def = if anomalyId then AnomalyDefinitions.get(anomalyId) else nil
	return if def then def.Key else nil
end

local function report(player: Player, results: { Progression.Result })
	if #results == 0 or player.Parent ~= Players then
		return
	end
	for _, r in results do
		if r.Kind == "ContractComplete" then
			local contract = EconomyConfig.contract(r.Id or "")
			NetService:FireClient("EconomyFeedback", player, "ContractComplete", {
				Id = r.Id,
				Title = if contract then contract.Title else r.Id,
				Reward = r.Reward,
			})
			log:Info(`{player.Name} completed contract {r.Id} (+{r.Reward} CR)`)
		elseif r.Kind == "RankUp" then
			NetService:FireClient("EconomyFeedback", player, "RankUp", { Rank = r.Rank, Name = r.Name })
			log:Info(`{player.Name} reached rank {r.Rank} {r.Name}`)
		elseif r.Kind == "Discovered" then
			NetService:FireClient("EconomyFeedback", player, "Discovered", { AnomalyId = r.Id })
			log:Info(`{player.Name} discovered {r.Id}`)
		end
	end
	EconomyService:MarkDirty(player)
end

local function discover(player: Player, anomalyId: string)
	local anomalyKey = keyOf(anomalyId)
	if anomalyKey then
		report(player, progression:Discovered(player, anomalyId, anomalyKey, os.clock()))
	end
end

local function stat(player: Player, anomalyId: string, field: string, uid: string?)
	if progression:RecordStat(player, anomalyId, field, uid, os.time()) then
		EconomyService:MarkDirty(player)
	end
end

-- Client says its scanner sees anomaly `uid`. Accepted only if the server agrees:
-- the anomaly exists, is within DiscoveryRange of the character and in line of sight.
local function onScanDiscover(player: Player, uid: string)
	local info = AnomalyService:GetCaptureInfo(uid)
	if info == nil or info.Concealed then
		return -- a disguised Mimic reads as staff: nothing to discover yet
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	if (root.Position - info.Position).Magnitude > EconomyConfig.DiscoveryRange then
		return
	end
	if not AnomalyService:HasLineOfSight(player, uid) then
		return
	end
	discover(player, info.AnomalyId)
	stat(player, info.AnomalyId, "Encounters", uid)
end

function ResearchService:Init(services: { [string]: any })
	NetService = services.NetService
	EconomyService = services.EconomyService
	CaptureService = services.CaptureService
	ContainmentService = services.ContainmentService
	AnomalyService = services.AnomalyService
	FacilityService = services.FacilityService
	DataService = services.DataService
	assert(
		NetService and EconomyService and CaptureService and ContainmentService and AnomalyService and FacilityService,
		"ResearchService needs NetService, EconomyService, CaptureService, ContainmentService, AnomalyService, FacilityService"
	)
	local rarityOf = {}
	for _, def in AnomalyDefinitions.List do
		rarityOf[def.Key] = def.Rarity
	end
	progression = Progression.new(EconomyConfig, EconomyService:GetLedger(), rarityOf)
	NetService:Connect("ScanDiscover", Validate.Args(Validate.String(32)), onScanDiscover)
end

-- Static, anchored copies of every anomaly model for the client archive's 3D
-- preview (ReplicatedStorage.AnomalyPreviews). Untagged and without movers or
-- lights, so they are inert. The client shows one only once it is discovered.
local function buildPreviews()
	local folder = Instance.new("Folder")
	folder.Name = "AnomalyPreviews"
	for _, def in AnomalyDefinitions.List do
		local ok, model = pcall(AnomalyModels.build, def, CFrame.new(), "preview")
		if not ok then
			log:Warn(`No archive preview for {def.Id}: {model}`)
			continue
		end
		model.Name = def.Id
		for _, tag in model:GetTags() do
			model:RemoveTag(tag)
		end
		for _, d in model:GetDescendants() do
			if d:IsA("Constraint") or d:IsA("Light") or d:IsA("Script") or d:IsA("ParticleEmitter") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		model.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

-- Studio-only testing aid (DebugAccess), for zone access checks:
--   game.ServerStorage.CTU_ResearchDebug:Invoke("Discover", playerName, "CTU-001")
--   game.ServerStorage.CTU_ResearchDebug:Invoke("AddXp", playerName, 600)
--   game.ServerStorage.CTU_ResearchDebug:Invoke("Zones", playerName)
local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_ResearchDebug"
	hook.OnInvoke = function(command: string, name: string, arg: any)
		local player = Players:FindFirstChild(name)
		if player == nil or not player:IsA("Player") then
			return "bad player"
		end
		if command == "Discover" and typeof(arg) == "string" and AnomalyDefinitions.get(arg) then
			discover(player, arg)
		elseif command == "AddXp" and typeof(arg) == "number" then
			report(player, progression:AddXp(player, arg))
		elseif command ~= "Zones" then
			return "unknown command"
		end
		local progress = ResearchService:ZoneProgress(player)
		local owned = {}
		for id in progress.Owned do
			table.insert(owned, id)
		end
		return `rank={progress.Rank} discovered={progress.Discovered} owned={table.concat(owned, ",")}`
	end
	hook.Parent = ServerStorage
end

function ResearchService:Start()
	createDebugHook()
	buildPreviews()
	-- Progression is opened from the saved profile by DataService (ProfileSections).
	Players.PlayerRemoving:Connect(function(player: Player)
		if DataService then
			DataService:Capture(player)
		end
		progression:Close(player)
	end)

	CaptureService:OnCaptured(function(player: Player, uid: string, anomalyId: string)
		discover(player, anomalyId) -- you know what you caught
		stat(player, anomalyId, "Encounters", uid)
		stat(player, anomalyId, "Captures", uid)
		local anomalyKey = keyOf(anomalyId)
		if anomalyKey then
			report(player, progression:Captured(player, anomalyKey, uid, os.clock()))
		end
	end)
	ContainmentService:OnStored(function(player: Player, chamber: any)
		if chamber.AnomalyId then
			discover(player, chamber.AnomalyId) -- whatever is in your chamber is known to you
			stat(player, chamber.AnomalyId, "Contained", chamber.Uid)
		end
		if chamber.AnomalyKey and chamber.Uid then
			report(player, progression:Contained(player, chamber.AnomalyKey, chamber.Uid, os.clock()))
		end
	end)
	ContainmentService:OnMaintained(function(player: Player, chamber: any)
		report(player, progression:Maintained(player, chamber.AnomalyKey or "", os.clock()))
	end)
	CaptureService:OnRecaptured(function(uid: string, helpers: { Player })
		local chamber = ContainmentService:GetChamberByUid(uid)
		local owner = if chamber then FacilityService:GetOwner(chamber.FacilityId) else nil
		local anomalyKey = if chamber then chamber.AnomalyKey else nil
		for _, helper in helpers do
			if helper.Parent == Players then
				report(helper, progression:Recaptured(helper, anomalyKey or "", uid, helper == owner, os.clock()))
			end
		end
	end)
	EconomyService:OnIncome(function(player: Player, paid: number, chambers: { any }, dt: number)
		local now = os.clock()
		local results = progression:Researched(player, paid)
		for _, chamber in chambers do
			for _, r in
				progression:SecureTick(player, chamber.Key, chamber.Stability, chamber.State == "Contained", dt, now)
			do
				table.insert(results, r)
			end
		end
		report(player, results)
	end)
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------

-- A player arrived in an exploration zone through its lift (ZoneService, server-checked).
function ResearchService:ZoneEntered(player: Player, zoneName: string)
	report(player, progression:EnteredZone(player, zoneName, os.clock()))
end

-- Phase 7D: XP from a world event reward (rank-ups are announced as usual).
-- Phase 7E: a specimen was transferred to the archive (statistic only, never paid).
function ResearchService:RecordArchived(player: Player, anomalyId: string)
	if progression:RecordStat(player, anomalyId, "Archived") then
		EconomyService:MarkDirty(player)
	end
end

function ResearchService:GrantXp(player: Player, amount: number)
	if amount > 0 then
		report(player, progression:AddXp(player, amount))
	end
end

function ResearchService:GetProgression(): Progression.Progression
	return progression
end

function ResearchService:ForgetPlayer(player: Player)
	progression:Close(player)
end

-- Zone access for this player (Shared/ZoneAccess): each zone with what is missing.
function ResearchService:ZoneProgress(player: Player): ZoneAccess.Progress
	local snap = progression:Snapshot(player)
	local owned = {}
	for _, id in EconomyService:GetUpgrades():Owned(player) do
		owned[id] = true
	end
	return {
		Rank = if snap then snap.Rank else 1,
		Discovered = if snap then #snap.Discovered else 0,
		Owned = owned,
	}
end

-- For future zone gates: may `player` enter zone `id` now? Blackwood: always.
function ResearchService:CanEnterZone(player: Player, id: string): (boolean, string?)
	return ZoneAccess.canEnter(id, ResearchService:ZoneProgress(player))
end

function ResearchService:Snapshot(player: Player): any
	local snap: any = progression:Snapshot(player)
	if snap == nil then
		return nil
	end
	local stats = progression:Stats(player)
	local parts = {}
	for id, s in stats do
		table.insert(parts, `{id}:{s.Encounters}:{s.Captures}:{s.Contained}:{s.Archived or 0}`)
	end
	table.sort(parts)
	snap.Stats = stats
	snap.StatsKey = table.concat(parts, ",")
	local progress = ResearchService:ZoneProgress(player)
	local zones = {}
	for _, zone in ZoneAccess.Zones do
		local missing = ZoneAccess.missing(zone, progress)
		table.insert(
			zones,
			{ Id = zone.Id, Built = zone.Built, Allowed = zone.Built and #missing == 0, Missing = missing }
		)
	end
	snap.Zones = zones
	return snap
end

return ResearchService
