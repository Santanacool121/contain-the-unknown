--!strict
-- Server-authoritative containment breaches, emergency recapture and anomaly damage.
--
-- Breach (ContainmentService reports a chamber reaching stability 0, once):
--   1. Alarm attribute on the facility and chamber (clients run emergency lights),
--      looping siren in the chamber
--   2. the cell's front glass breaks open (shards on the floor)
--   3. the anomaly is released into the facility with the SAME Uid
--      (AnomalyService:SpawnEscaped refuses duplicates), bounded to the plot + margin
--   4. the owner and nearby players are told; the owner gets a recapture objective
--   5. the Uid is reopened for exactly one recapture (CaptureService)
-- Recapture (anyone can help; CaptureService:OnRecaptured): the anomaly goes back
-- into its own chamber, which is restored and stabilised. Nobody's inventory
-- changes, so it cannot be stolen, and there are no rewards to duplicate.
-- Owner leaves during a breach: Breach.OwnerLeftPolicy ("Remove" or "Wild").
-- Damage: escaped anomalies hurt players through Containment/DamageRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local AttackShapes = require(Shared.Anomalies.AttackShapes)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)

local Server = script.Parent.Parent
local ChamberLayout = require(Server.World.ChamberLayout)
local ContainmentConfig = require(Server.Containment.ContainmentConfig)
local DamageRules = require(Server.Containment.DamageRules)
local FacilityLayout = require(Server.World.FacilityLayout)
local Theme = require(Server.World.Theme)
local WorldLayout = require(Server.World.WorldLayout)

local log = Logger.new("BreachService")
local A = Keys.Attributes
local B = ContainmentConfig.Breach

local BreachService = {
	Priority = 70, -- after ContainmentService
}

type Active = {
	Uid: string,
	FacilityId: number,
	Slot: string,
	AnomalyId: string,
	OwnerUserId: number,
	StartedAt: number,
}

local FacilityService: any
local ContainmentService: any
local AnomalyService: any
local CaptureService: any
local NetService: any
local rules = DamageRules.new(ContainmentConfig.Damage)
local safeAreas: { DamageRules.SafeArea } = {}
local active: { [string]: Active } = {} -- by Uid

local function alert(player: Player?, kind: string, data: { [string]: any })
	if player and player.Parent == Players then
		NetService:FireClient("ContainmentAlert", player, kind, data)
	end
end

local function nameOf(anomalyId: string): string
	local def = AnomalyDefinitions.get(anomalyId)
	return if def then def.DisplayName else anomalyId
end

local function rootOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

-- Everyone near facility `id` except its owner.
local function nearbyPlayers(id: number, owner: Player?): { Player }
	local plotCF = FacilityService:GetPlotCFrame(id)
	local list = {}
	if plotCF == nil then
		return list
	end
	for _, player in Players:GetPlayers() do
		local _, root = rootOf(player)
		if player ~= owner and root and (root.Position - plotCF.Position).Magnitude <= B.NotifyRadius then
			table.insert(list, player)
		end
	end
	return list
end

local function facilityAlarm(id: number)
	local model = FacilityService:GetFacilityModel(id)
	if model == nil then
		return
	end
	local any = false
	for _, entry in active do
		if entry.FacilityId == id then
			any = true
		end
	end
	model:SetAttribute(A.Alarm, any)
end

-- The siren and the screen alarm are played by clients (AmbienceController, using
-- Shared.Anomalies.AnomalyAudio.Alarm) from this attribute.
local function startAlarm(rig: any)
	rig.Room:SetAttribute(A.Alarm, true)
end

local function stopAlarm(rig: any)
	rig.Room:SetAttribute(A.Alarm, false)
end

-- Glass shards on the floor in front of the cell (removed when it is restored).
local function breakCell(rig: any)
	ContainmentService:SetCellOpen(rig, true)
	local debris = Instance.new("Folder")
	debris.Name = "BreachDebris"
	local cell = ChamberLayout.Cell
	local base = rig.Core.WorldCFrame * CFrame.new(0, 0.1, cell.Front - cell.Center)
	for i = 1, 5 do
		local shard = Instance.new("WedgePart")
		shard.Name = "Shard"
		shard.Size = Vector3.new(0.2, 0.8 + i * 0.15, 1.2)
		shard.CFrame = base
			* CFrame.new((i - 3) * 2.4, 0.1, -1 - (i % 2) * 1.4)
			* CFrame.Angles(math.pi / 2, i * 1.3, 0)
		shard.Color = Theme.Styles.ContainmentGlass.Color
		shard.Material = Theme.Styles.ContainmentGlass.Material
		shard.Transparency = 0.4
		shard.Anchored = true
		shard.CanCollide = false
		shard.CanTouch = false
		shard.CanQuery = false
		shard.CastShadow = false
		shard.Parent = debris
	end
	debris.Parent = rig.Room
end

local function boundsOf(id: number): { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
	local plotCF = FacilityService:GetPlotCFrame(id) :: CFrame
	local half = FacilityLayout.PlotSize.X / 2 + B.BoundsMargin
	local c = plotCF.Position
	return { MinX = c.X - half, MaxX = c.X + half, MinZ = c.Z - half, MaxZ = c.Z + half }
end

local function onBreach(chamber: any, rig: any)
	local uid, anomalyId = chamber.Uid :: string, chamber.AnomalyId :: string
	local def = AnomalyDefinitions.get(anomalyId)
	if def == nil or active[uid] then
		return
	end
	local owner: Player? = FacilityService:GetOwner(chamber.FacilityId)
	local cell = ChamberLayout.Cell
	-- Out through the broken front, a little in front of the glass.
	local cf = rig.Core.WorldCFrame * CFrame.new(0, def.Model.HoverHeight, cell.Front - cell.Center - 3)
	local ok, reason = AnomalyService:SpawnEscaped(def, uid, cf, {
		ChamberKey = chamber.Key,
		OwnerUserId = if owner then owner.UserId else 0,
		Bounds = boundsOf(chamber.FacilityId),
	})
	if not ok then
		log:Error(`Breach of {chamber.Key} could not release {uid}: {reason}`)
		return
	end
	active[uid] = {
		Uid = uid,
		FacilityId = chamber.FacilityId,
		Slot = chamber.Slot,
		AnomalyId = anomalyId,
		OwnerUserId = if owner then owner.UserId else 0,
		StartedAt = os.clock(),
	}
	CaptureService:ReopenForRecapture(uid)
	startAlarm(rig)
	breakCell(rig)
	facilityAlarm(chamber.FacilityId)

	local data = {
		FacilityId = chamber.FacilityId,
		Slot = chamber.Slot,
		AnomalyId = anomalyId,
		Uid = uid,
		Owner = if owner then owner.Name else "",
	}
	data.Own = true
	alert(owner, "Breach", data)
	local others = table.clone(data)
	others.Own = false
	for _, player in nearbyPlayers(chamber.FacilityId, owner) do
		alert(player, "Breach", others)
	end
	log:Warn(`BREACH: {nameOf(anomalyId)} ({uid}) escaped chamber {chamber.Key}`)
end

local function endBreach(entry: Active, kind: string, helpers: { Player }?)
	active[entry.Uid] = nil
	local rig = ContainmentService:GetRig(entry.FacilityId, entry.Slot)
	if rig then
		stopAlarm(rig)
	end
	facilityAlarm(entry.FacilityId)
	local owner = FacilityService:GetOwner(entry.FacilityId)
	local data = {
		FacilityId = entry.FacilityId,
		Slot = entry.Slot,
		AnomalyId = entry.AnomalyId,
		Uid = entry.Uid,
		Result = kind,
	}
	alert(owner, "BreachEnded", data)
	for _, player in helpers or {} do
		if player ~= owner then
			alert(player, "BreachEnded", data)
		end
	end
end

local function onRecaptured(uid: string, helpers: { Player })
	local entry = active[uid]
	if entry == nil then
		return
	end
	local chamber = ContainmentService:CompleteRecapture(uid)
	if chamber == nil then
		log:Error(`Recaptured {uid} but its chamber is gone`)
	end
	local names = {}
	for _, p in helpers do
		table.insert(names, p.Name)
	end
	log:Info(
		`{nameOf(entry.AnomalyId)} ({uid}) recaptured into chamber {entry.FacilityId}:{entry.Slot} by {table.concat(
			names,
			", "
		)}`
	)
	endBreach(entry, "Recaptured", helpers)
end

local function onCleared(facilityId: number, chambers: { any })
	for _, chamber in chambers do
		local entry = if chamber.Uid then active[chamber.Uid] else nil
		if entry == nil then
			continue
		end
		active[entry.Uid] = nil
		facilityAlarm(facilityId)
		if B.OwnerLeftPolicy == "Wild" and AnomalyService:ReleaseToWild(entry.Uid) then
			CaptureService:ReleaseToWild(entry.Uid)
			log:Info(`Owner left: {entry.Uid} released to the exploration zone`)
		else
			task.delay(B.OwnerLeftDelay, function()
				if AnomalyService:RemoveEscaped(entry.Uid, "owner left") then
					log:Info(`Owner left: escaped {entry.Uid} removed`)
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Damage
---------------------------------------------------------------------------

local function hit(player: Player, uid: string, key: string, now: number)
	local humanoid, root = rootOf(player)
	if humanoid == nil or root == nil then
		return
	end
	local amount = rules:TryHit(player, uid, key, now, root.Position, safeAreas)
	if amount > 0 then
		humanoid:TakeDamage(amount) -- respects ForceField
		alert(player, "Hurt", { Amount = amount, Key = key })
	end
end

local function onAttack(info: any)
	local d = ContainmentConfig.Damage
	if (info.Escaped and not d.InBreach) or (not info.Escaped and not d.InWild) then
		return
	end
	local now = os.clock()
	if info.Players then
		for _, player in info.Players do
			hit(player, info.Uid, info.Key, now)
		end
	end
	if info.Shape then
		-- Phase 7C: a shaped strike (lanes) hits whoever stands inside the shape.
		for _, player in Players:GetPlayers() do
			local _, root = rootOf(player)
			if root and AttackShapes.contains(info.Shape, root.Position) then
				hit(player, info.Uid, info.Key, now)
			end
		end
	end
	if info.Radius then
		for _, player in Players:GetPlayers() do
			local _, root = rootOf(player)
			if root and (root.Position - info.Position).Magnitude <= info.Radius then
				hit(player, info.Uid, info.Key, now)
			end
		end
		-- The Void also knocks out nearby chamber equipment.
		local entry = active[info.Uid]
		if entry then
			ContainmentService:DisruptEquipment(entry.FacilityId, info.Position, info.Radius, 6)
		end
	end
end

local function buildSafeAreas(zones: { any })
	table.clear(safeAreas)
	for _, zone in zones do
		table.insert(safeAreas, { Rect = zone.SafeZone })
	end
	local hq = WorldLayout.Headquarters
	table.insert(safeAreas, {
		Rect = {
			MinX = hq.Center.X - hq.Size.X / 2,
			MaxX = hq.Center.X + hq.Size.X / 2,
			MinZ = hq.Center.Y - hq.Size.Y / 2,
			MaxZ = hq.Center.Y + hq.Size.Y / 2,
		},
	})
	local spawn = WorldLayout.SpawnPad
	table.insert(safeAreas, { Circle = { Center = spawn.Position, Radius = spawn.Size } })
	for _, id in FacilityService:GetFacilityIds() do
		local cf = FacilityService:GetFacilitySpawn(id)
		if cf then
			table.insert(
				safeAreas,
				{ Circle = { Center = cf.Position, Radius = ContainmentConfig.Damage.SpawnSafeRadius } }
			)
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function BreachService:Init(services: { [string]: any })
	FacilityService = services.FacilityService
	ContainmentService = services.ContainmentService
	AnomalyService = services.AnomalyService
	CaptureService = services.CaptureService
	NetService = services.NetService
	assert(
		FacilityService and ContainmentService and AnomalyService and CaptureService and NetService,
		"BreachService needs FacilityService, ContainmentService, AnomalyService, CaptureService and NetService"
	)
	AnomalyService:SetRecaptureChannelMultiplier(ContainmentConfig.Recapture.ChannelMultiplier)
	buildSafeAreas(services.WorldService:GetZones())
end

function BreachService:Start()
	ContainmentService:OnBreach(onBreach)
	ContainmentService:OnCleared(onCleared)
	CaptureService:OnRecaptured(onRecaptured)
	AnomalyService:OnAttack(onAttack)

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			rules:MarkSpawned(player, os.clock())
		end)
		if player.Character then
			rules:MarkSpawned(player, os.clock())
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		rules:RemovePlayer(player)
	end)
end

-- Number of breaches in progress (escaped anomalies waiting for recapture).
function BreachService:GetActiveCount(): number
	local n = 0
	for _ in active do
		n += 1
	end
	return n
end

return BreachService
