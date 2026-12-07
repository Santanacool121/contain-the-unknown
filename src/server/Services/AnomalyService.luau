--!strict
-- Spawns, runs and removes anomalies in the exploration zone. Server-authoritative:
-- clients only see the models and their attributes.
--
-- Scheduling (no per-frame AI):
--   * one loop every AnomalyConfig.TickInterval (0.2 s)
--   * each anomaly decides only when its NextThink time comes (ThinkInterval near
--     players, DormantThinkInterval when nobody is within ActivationRange)
--   * between decisions, AlignPosition moves the model by physics, which clients
--     interpolate smoothly
--   * spawning is checked every SpawnInterval, only while players are in the zone
--   * obstacle avoidance (Steering) runs once per decision: a few sphere casts
--     against collidable parts, never per frame
--
-- Decisions come from pure behaviour modules (Anomalies/Behaviors), states are
-- guarded by AnomalyStateMachine, spawn rules by AnomalySpawner.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local Server = script.Parent.Parent
local AnomaliesFolder = Server.Anomalies
local AnomalyConfig = require(AnomaliesFolder.AnomalyConfig)
local AnomalyModels = require(AnomaliesFolder.AnomalyModels)
local AnomalySpawner = require(AnomaliesFolder.AnomalySpawner)
local AnomalyStateMachine = require(AnomaliesFolder.AnomalyStateMachine)
local Common = require(AnomaliesFolder.Behaviors.Common)
local Observation = require(AnomaliesFolder.Observation)
local Rng = require(Server.Util.Rng)
local Steering = require(AnomaliesFolder.Steering)
local ZoneBuilder = require(Server.World.ZoneBuilder)

type Definition = AnomalyDefinitions.Definition

local log = Logger.new("AnomalyService")

local AnomalyService = {
	Priority = 40, -- after WorldService (zone) and NetService
}

type Record = {
	Uid: string,
	Def: Definition,
	Behavior: Common.Behavior,
	Model: Model,
	Root: BasePart,
	Align: AlignPosition,
	Orient: AlignOrientation,
	Machine: AnomalyStateMachine.StateMachine,
	Home: Vector3,
	PointId: string,
	Target: Vector3?,
	NextThink: number,
	LastActiveAt: number,
	Data: { [string]: any },
	CapturedBy: Player?,
	Removing: boolean,
	Phase: number,
}

type PlayerSnapshot = {
	Player: Player,
	Root: Vector3,
	Eye: Vector3,
	InZone: boolean,
}

local records: { [string]: Record } = {}
local behaviors: { [string]: Common.Behavior } = {}
local zone: ZoneBuilder.BuiltZone
local spawner: AnomalySpawner.Spawner
local folder: Folder
local rng = Rng.new()
local nextUid = 0
local looks: { [Player]: Observation.LookReport } = {}
local snapshots: { PlayerSnapshot } = {}
local sightParams = RaycastParams.new()
local obstacleParams = RaycastParams.new()
obstacleParams.RespectCanCollide = true
local lastPlayerInZoneAt = -math.huge
local nextSpawnCheck = 0

local pulseListeners: { (position: Vector3, radius: number, duration: number) -> () } = {}
local disruptListeners: { (players: { Player }, duration: number) -> () } = {}
local removedListeners: { (uid: string) -> () } = {}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function clampToBounds(p: Vector3): Vector3
	local b = zone.AnomalyBounds
	return Vector3.new(math.clamp(p.X, b.MinX, b.MaxX), p.Y, math.clamp(p.Z, b.MinZ, b.MaxZ))
end

local function groundTarget(record: Record, p: Vector3, now: number): Vector3
	local c = clampToBounds(p)
	local y = record.Def.Model.HoverHeight
	if record.Def.Key == "Void" then
		y += math.sin(now * 1.3 + record.Phase) * 0.8
	end
	return Vector3.new(c.X, y, c.Z)
end

local function setAttributeIfChanged(instance: Instance, name: string, value: any)
	if instance:GetAttribute(name) ~= value then
		instance:SetAttribute(name, value)
	end
end

local function snapshotPlayers()
	table.clear(snapshots)
	local exclude: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			table.insert(exclude, character)
			local head = character:FindFirstChild("Head")
			local eye = if head and head:IsA("BasePart") then head.Position else root.Position + Vector3.new(0, 1.5, 0)
			table.insert(snapshots, {
				Player = player,
				Root = root.Position,
				Eye = eye,
				InZone = ZoneBuilder.inRect(root.Position, zone.Bounds),
			})
		end
	end
	sightParams.FilterType = Enum.RaycastFilterType.Exclude
	sightParams.FilterDescendantsInstances = exclude
	obstacleParams.FilterType = Enum.RaycastFilterType.Exclude
	obstacleParams.FilterDescendantsInstances = exclude
end

-- True when a sphere moving from origin along displacement hits a collidable part.
local function blocked(origin: Vector3, displacement: Vector3): boolean
	return workspace:Spherecast(origin, AnomalyConfig.SteerRadius, displacement, obstacleParams) ~= nil
end

local function snapshotOf(player: Player): PlayerSnapshot?
	for _, s in snapshots do
		if s.Player == player then
			return s
		end
	end
	return nil
end

-- Clear line from `from` to the anomaly's root (characters and anomalies are ignored).
local function clearSight(from: Vector3, record: Record): boolean
	local to = record.Root.Position
	local result = workspace:Raycast(from, to - from, sightParams)
	return result == nil
end

local function observing(s: PlayerSnapshot, record: Record, now: number): boolean
	local t = record.Def.Tuning
	local report = looks[s.Player]
	if not Observation.isFresh(report, now) then
		return false
	end
	local range = t.ObserveRange or record.Def.DetectionRange
	local angle = t.ObserveAngle or 35
	if
		not Observation.inView(s.Eye, (report :: Observation.LookReport).Direction, record.Root.Position, range, angle)
	then
		return false
	end
	return clearSight(s.Eye, record)
end

---------------------------------------------------------------------------
-- Spawning and removal
---------------------------------------------------------------------------

local function activeCounts(): ({ [string]: number }, number, { [string]: boolean })
	local byDef, total, occupied = {}, 0, {}
	for _, r in records do
		byDef[r.Def.Id] = (byDef[r.Def.Id] or 0) + 1
		total += 1
		occupied[r.PointId] = true
	end
	return byDef, total, occupied
end

local function spawnAnomaly(def: Definition, point: AnomalySpawner.SpawnPoint, now: number)
	nextUid += 1
	local uid = "A" .. nextUid
	local cf = CFrame.new(point.Position + Vector3.new(0, def.Model.HoverHeight, 0))
		* CFrame.Angles(0, rng:range(0, math.pi * 2), 0)
	local model = AnomalyModels.build(def, cf, uid)
	local root = model.PrimaryPart :: BasePart
	model.Parent = folder
	pcall(root.SetNetworkOwner, root, nil) -- server simulates it; clients cannot move it

	records[uid] = {
		Uid = uid,
		Def = def,
		Behavior = behaviors[def.Behavior],
		Model = model,
		Root = root,
		Align = root:FindFirstChild("AlignPosition") :: AlignPosition,
		Orient = root:FindFirstChild("AlignOrientation") :: AlignOrientation,
		Machine = AnomalyStateMachine.new(def.States, now, "Idle"),
		Home = point.Position,
		PointId = point.Id,
		Target = nil,
		NextThink = now + rng:range(0, def.ThinkInterval),
		LastActiveAt = now,
		Data = {},
		CapturedBy = nil,
		Removing = false,
		Phase = rng:range(0, math.pi * 2),
	}
	spawner:MarkSpawned(point.Id, now)
	log:Debug(`Spawned {def.Id} {def.DisplayName} ({uid}) at {point.Id}`)
end

local function remove(record: Record, now: number, reason: string, delay: number?)
	if record.Removing then
		return
	end
	record.Removing = true
	records[record.Uid] = nil
	spawner:MarkRemoved(record.Def.Id, now)
	for _, listener in removedListeners do
		task.spawn(listener, record.Uid)
	end
	log:Debug(`Removed {record.Def.Id} ({record.Uid}): {reason}`)
	if delay and delay > 0 then
		task.delay(delay, function()
			record.Model:Destroy()
		end)
	else
		record.Model:Destroy()
	end
end

local function trySpawn(now: number)
	if now < nextSpawnCheck then
		return
	end
	nextSpawnCheck = now + AnomalyConfig.SpawnInterval

	local byDef, total, occupied = activeCounts()
	local positions = {}
	for _, s in snapshots do
		table.insert(positions, s.Root)
	end
	local state = { ActiveByDef = byDef, ActiveTotal = total, OccupiedPoints = occupied, PlayerPositions = positions }
	local def, point = spawner:Choose(now, state)
	if def and point then
		-- Validate again right before creating it (server-side spawn validation).
		local ok, reason = spawner:Validate(def.Id, point.Id, now, state)
		if ok then
			spawnAnomaly(def, point, now)
		else
			log:Warn(`Spawn of {def.Id} at {point.Id} refused: {reason}`)
		end
	end
end

---------------------------------------------------------------------------
-- AI
---------------------------------------------------------------------------

local function applyDecision(record: Record, decision: Common.Decision, now: number)
	local ok, reason = record.Machine:Set(decision.State, now)
	if not ok then
		log:Debug(`{record.Uid} state change refused: {reason}`)
	end
	setAttributeIfChanged(record.Model, Keys.Attributes.AnomalyState, record.Machine.State)

	local def = record.Def
	local root = record.Root
	if decision.Teleport then
		local p = groundTarget(record, decision.Teleport, now)
		record.Model:PivotTo(CFrame.new(p) * root.CFrame.Rotation)
		record.Align.Position = p
		record.Target = nil
	elseif decision.Hold or decision.Target == nil then
		record.Align.Position = groundTarget(record, root.Position, now)
		record.Align.MaxVelocity = def.MoveSpeed
		record.Target = nil
	else
		local goal = groundTarget(record, decision.Target :: Vector3, now)
		local origin =
			Vector3.new(root.Position.X, math.max(root.Position.Y, AnomalyConfig.SteerHeight), root.Position.Z)
		local waypoint = Steering.steer(origin, goal, blocked, record.Data)
		local target = groundTarget(record, waypoint, now)
		record.Target = goal
		record.Align.Position = target
		record.Align.MaxVelocity = def.MoveSpeed * (decision.SpeedMultiplier or 1)
		local dir = Common.flat(target - root.Position)
		if dir.Magnitude > 0.5 then
			record.Orient.CFrame = CFrame.lookAt(Vector3.zero, dir.Unit)
		end
	end

	if decision.Pulse then
		setAttributeIfChanged(
			record.Model,
			Keys.Attributes.PulseCount,
			(record.Model:GetAttribute(Keys.Attributes.PulseCount) or 0) + 1
		)
		for _, listener in pulseListeners do
			task.spawn(listener, root.Position, def.Tuning.PulseRadius or 20, decision.DisruptDuration or 2)
		end
	end
	if decision.Disrupt and #decision.Disrupt > 0 then
		local players = {}
		for _, key in decision.Disrupt do
			if typeof(key) == "Instance" and key:IsA("Player") then
				table.insert(players, key)
			end
		end
		for _, listener in disruptListeners do
			task.spawn(listener, players, decision.DisruptDuration or 2)
		end
	end
end

local function think(record: Record, now: number)
	local def = record.Def
	local position = record.Root.Position
	local views: { Common.PlayerView } = {}
	local wantsObservation = def.Tuning.ObserveRange ~= nil or def.Capture.RequiresObservation
	for _, s in snapshots do
		if s.InZone then
			local distance = Common.flat(s.Root - position).Magnitude
			if distance <= AnomalyConfig.ActivationRange then
				table.insert(views, {
					Key = s.Player,
					Position = s.Root,
					Distance = distance,
					Observing = wantsObservation and observing(s, record, now),
				})
			end
		end
	end

	if #views == 0 then
		-- Dormant: nobody near. Stand still and check rarely; clean up if left alone too long.
		record.NextThink = now + AnomalyConfig.DormantThinkInterval
		if now - record.LastActiveAt > AnomalyConfig.IdleDespawnAfter then
			remove(record, now, "idle cleanup")
			return
		end
		if record.Machine.State ~= "Idle" and record.Machine:CanEnter("Idle") then
			applyDecision(record, { State = "Idle", Hold = true }, now)
		end
		return
	end

	record.LastActiveAt = now
	table.sort(views, function(a, b)
		return a.Distance < b.Distance
	end)
	local agent: Common.Agent = {
		Def = def,
		State = record.Machine.State,
		StateTime = record.Machine:TimeIn(now),
		Position = position,
		Home = record.Home,
		Target = record.Target,
		BeingCaptured = record.CapturedBy ~= nil,
		Data = record.Data,
	}
	local ok, decision = pcall(record.Behavior.decide, agent, { Players = views, Nearest = views[1] }, now, rng)
	if not ok then
		log:Error(`{def.Id} behaviour failed: {decision}`)
		record.NextThink = now + 1
		return
	end
	applyDecision(record, decision, now)
	record.NextThink = now + def.ThinkInterval
end

local function tick(now: number)
	snapshotPlayers()

	local anyoneInZone = false
	for _, s in snapshots do
		if s.InZone then
			anyoneInZone = true
			break
		end
	end

	if anyoneInZone then
		lastPlayerInZoneAt = now
		trySpawn(now)
	elseif now - lastPlayerInZoneAt > AnomalyConfig.EmptyZoneDespawnAfter and next(records) ~= nil then
		for _, record in records do
			remove(record, now, "zone empty")
		end
	end

	for _, record in records do
		if not record.Removing and record.Machine.State ~= "Captured" and now >= record.NextThink then
			think(record, now)
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function AnomalyService:Init(services: { [string]: any })
	local WorldService = services.WorldService
	local NetService = services.NetService
	assert(WorldService and NetService, "AnomalyService needs WorldService and NetService")

	for _, def in AnomalyDefinitions.List do
		local module = AnomaliesFolder.Behaviors:FindFirstChild(def.Behavior)
		assert(module and module:IsA("ModuleScript"), `No behaviour module {def.Behavior} for {def.Id}`)
		behaviors[def.Behavior] = (require :: any)(module)
	end

	zone = WorldService:GetZone()
	local defs = {}
	for _, def in AnomalyDefinitions.List do
		if table.find(def.Spawn.Zones, zone.Name) then
			table.insert(defs, def)
		end
	end
	spawner = AnomalySpawner.new({
		Zone = zone.Name,
		MaxActive = AnomalyConfig.MaxActive,
		RarityWeights = AnomalyConfig.RarityWeights,
		PointCooldown = AnomalyConfig.PointCooldown,
	}, defs, zone.SpawnPoints, rng)

	folder = Instance.new("Folder")
	folder.Name = "Anomalies"
	folder.Parent = workspace

	NetService:Connect(
		"ObserveReport",
		Validate.Args(Validate.UnitVector3()),
		function(player: Player, direction: Vector3)
			looks[player] = { Direction = direction, At = os.clock() }
		end
	)
end

function AnomalyService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		looks[player] = nil
	end)

	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulated += dt
		if accumulated < AnomalyConfig.TickInterval then
			return
		end
		accumulated = 0
		local ok, err = pcall(tick, os.clock())
		if not ok then
			log:Error("AI tick failed: " .. tostring(err))
		end
	end)
	log:Info(`Ready: {#zone.SpawnPoints} spawn points, max {AnomalyConfig.MaxActive} active`)
end

---------------------------------------------------------------------------
-- API for CaptureService
---------------------------------------------------------------------------

export type CaptureInfo = {
	Uid: string,
	AnomalyId: string,
	Position: Vector3,
	Capturable: boolean,
	Capture: AnomalyDefinitions.CaptureSpec,
}

function AnomalyService:GetCaptureInfo(uid: string): CaptureInfo?
	local record = records[uid]
	if record == nil or record.Removing then
		return nil
	end
	return {
		Uid = uid,
		AnomalyId = record.Def.Id,
		Position = record.Root.Position,
		Capturable = record.Machine.State ~= "Captured",
		Capture = record.Def.Capture,
	}
end

function AnomalyService:HasLineOfSight(player: Player, uid: string): boolean
	local record = records[uid]
	local s = snapshotOf(player)
	return record ~= nil and s ~= nil and clearSight(s.Eye, record)
end

function AnomalyService:IsObserving(player: Player, uid: string): boolean
	local record = records[uid]
	local s = snapshotOf(player)
	return record ~= nil and s ~= nil and observing(s, record, os.clock())
end

-- Marks who is capturing an anomaly (nil when the attempt ends). The anomaly reacts
-- on its next decision, which is brought forward to now.
function AnomalyService:SetCapturing(uid: string, player: Player?)
	local record = records[uid]
	if record == nil then
		return
	end
	record.CapturedBy = player
	record.NextThink = 0
	setAttributeIfChanged(record.Model, Keys.Attributes.CapturingUserId, if player then player.UserId else 0)
end

function AnomalyService:MarkCaptured(uid: string)
	local record = records[uid]
	if record == nil then
		return
	end
	local now = os.clock()
	record.Machine:Set("Captured", now)
	record.CapturedBy = nil
	record.Align.Position = record.Root.Position
	setAttributeIfChanged(record.Model, Keys.Attributes.AnomalyState, "Captured")
	setAttributeIfChanged(record.Model, Keys.Attributes.CapturingUserId, 0)
	remove(record, now, "captured", AnomalyConfig.CapturedRemoveDelay)
end

function AnomalyService:OnPulse(listener: (position: Vector3, radius: number, duration: number) -> ())
	table.insert(pulseListeners, listener)
end

function AnomalyService:OnDisrupt(listener: (players: { Player }, duration: number) -> ())
	table.insert(disruptListeners, listener)
end

function AnomalyService:OnRemoved(listener: (uid: string) -> ())
	table.insert(removedListeners, listener)
end

function AnomalyService:GetActiveCount(): number
	local n = 0
	for _ in records do
		n += 1
	end
	return n
end

return AnomalyService
