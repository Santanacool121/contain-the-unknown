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
--
-- Escaped anomalies (containment breaches, Phase 4) run on the same loop with the
-- same behaviours, but:
--   * keep the Uid they had in their chamber (BreachService creates them with SpawnEscaped)
--   * stay inside their own Bounds (the facility plot plus a margin), not the zone
--   * react to players inside those bounds, not to players in the zone
--   * do not count toward zone spawn limits and are never despawned for idling or
--     an empty zone; only recapture, the owner leaving, or BreachService removes them
--
-- Phase 7B:
--   * Echo false signals (decoys) are records with Decoy = true. In a zone they sit
--     at spawn points; during a breach the escaped Echo throws them around inside
--     the facility bounds (Area). A decoy is never capturable and never discovered
--     (GetCaptureInfo reports it Concealed), so it can't give credits, items, XP
--     or contract progress.
--   * Colossus slams: a Windup decision publishes where and when the slam lands
--     (attributes SlamCenter / SlamRadius / SlamWindup, counter SlamWarn); the Slam
--     decision lands it (counter SlamCount) and goes to the pulse listeners
--     (scanners knocked out in the ring) and attack listeners (BreachService damage)
--     with the ring's centre and radius, so only players still inside are hit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local AttackShapes = require(Shared.Anomalies.AttackShapes)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local Server = script.Parent.Parent
local AnomaliesFolder = Server.Anomalies
local AnomalyConfig = require(AnomaliesFolder.AnomalyConfig)
local AnomalyModels = require(AnomaliesFolder.AnomalyModels)
local AnomalySpawner = require(AnomaliesFolder.AnomalySpawner)
local ZonePresence = require(AnomaliesFolder.ZonePresence)
local AnomalyStateMachine = require(AnomaliesFolder.AnomalyStateMachine)
local Common = require(AnomaliesFolder.Behaviors.Common)
local Observation = require(AnomaliesFolder.Observation)
local DebugAccess = require(Server.Util.DebugAccess)
local Rng = require(Server.Util.Rng)
local Uid = require(Server.Util.Uid)
local Steering = require(AnomaliesFolder.Steering)
local ZoneBuilder = require(Server.World.ZoneBuilder)

type Definition = AnomalyDefinitions.Definition

local log = Logger.new("AnomalyService")

local AnomalyService = {
	Priority = 40, -- after WorldService (zone) and NetService
}

type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

export type EscapeInfo = {
	ChamberKey: string,
	OwnerUserId: number,
	Bounds: Rect,
}

-- An anomaly acting on players, for BreachService (damage) and CaptureService (disruption).
export type AttackInfo = {
	Uid: string,
	Key: string, -- definition Key
	Escaped: boolean,
	Position: Vector3,
	Radius: number?, -- pulse: everyone within this radius
	Players: { Player }?, -- direct: these players
	Shape: AttackShapes.Attack?, -- Phase 7C: hit shape (lanes); when set, it decides who is hit
	Kind: string?, -- Phase 7C: "Flare", "Rift", "Fold", "Collapse" (nil: slam / pulse)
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
	Escape: EscapeInfo?,
	Disguised: boolean, -- Mimic: concealed until revealed by scanning
	Growths: { Model }, -- Shard: crystals it grew in the wild (scenery)
	Zone: ZoneState?, -- the exploration zone it lives in (nil while escaped)
	-- Echo (Phase 7B): a false signal is a record of its own with Decoy = true and
	-- Source = the real Echo; the Echo keeps its live false signals in Decoys.
	-- False signals never count towards spawn limits and never escape.
	Decoy: boolean,
	Source: Record?,
	Decoys: { Record },
	Area: Rect?, -- a breach decoy keeps to the facility it was thrown into
}

-- One per exploration zone (Phase 7B: Blackwood and The Hollow Mines). Each has
-- its own spawner, spawn timer and empty-zone timer.
type ZoneState = {
	Built: ZoneBuilder.BuiltZone,
	Spawner: AnomalySpawner.Spawner,
	LastPlayerAt: number,
	NextSpawnCheck: number,
}

type PlayerSnapshot = {
	Player: Player,
	Root: Vector3,
	Eye: Vector3,
	Zone: string?, -- name of the exploration zone the player is in
	HasScanner: boolean, -- the containment scanner is equipped
}

local records: { [string]: Record } = {}
local behaviors: { [string]: Common.Behavior } = {}
local zoneStates: { ZoneState } = {}
local zoneByName: { [string]: ZoneState } = {}
local folder: Folder
local rng = Rng.new()
local presence = ZonePresence.new(AnomalyConfig.Presence)
local nextUid = 0
local looks: { [Player]: Observation.LookReport } = {}
local snapshots: { PlayerSnapshot } = {}
local sightParams = RaycastParams.new()
local obstacleParams = RaycastParams.new()
obstacleParams.RespectCanCollide = true

local pulseListeners: { (position: Vector3, radius: number, duration: number) -> () } = {}
local shapeListeners: { (shape: AttackShapes.Attack, duration: number) -> () } = {}
local blackoutListeners: { (position: Vector3, radius: number, scannerDuration: number) -> () } = {}
local disruptListeners: { (players: { Player }, duration: number) -> () } = {}
local removedListeners: { (uid: string) -> () } = {}
local attackListeners: { (info: AttackInfo) -> () } = {}
local RecaptureChannelMultiplier = 1

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function inRect(p: Vector3, r: Rect): boolean
	return p.X >= r.MinX and p.X <= r.MaxX and p.Z >= r.MinZ and p.Z <= r.MaxZ
end

local function clampToBounds(record: Record, p: Vector3): Vector3
	local b = if record.Escape
		then record.Escape.Bounds
		elseif record.Area then record.Area
		elseif record.Zone then record.Zone.Built.AnomalyBounds
		else nil
	if b == nil then
		return p
	end
	return Vector3.new(math.clamp(p.X, b.MinX, b.MaxX), p.Y, math.clamp(p.Z, b.MinZ, b.MaxZ))
end

local function groundTarget(record: Record, p: Vector3, now: number): Vector3
	local c = clampToBounds(record, p)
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

local function zoneAt(p: Vector3): string?
	for _, zs in zoneStates do
		if ZoneBuilder.inRect(p, zs.Built.Bounds) then
			return zs.Built.Name
		end
	end
	return nil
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
			local tool = character:FindFirstChildWhichIsA("Tool")
			table.insert(snapshots, {
				Player = player,
				Root = root.Position,
				Eye = eye,
				Zone = zoneAt(root.Position),
				HasScanner = tool ~= nil and tool:HasTag(Keys.Tags.ContainmentScanner),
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

local function activeCounts(zs: ZoneState): ({ [string]: number }, number, { [string]: boolean })
	local byDef, total, occupied = {}, 0, {}
	for _, r in records do
		if r.Escape == nil and r.Zone == zs and not r.Decoy then
			byDef[r.Def.Id] = (byDef[r.Def.Id] or 0) + 1
			total += 1
			occupied[r.PointId] = true
		end
	end
	return byDef, total, occupied
end

-- Mimic disguise: model visuals and the attribute clients read.
local function setDisguised(record: Record, disguised: boolean)
	record.Disguised = disguised
	record.Data.Revealed = not disguised
	AnomalyModels.setDisguised(record.Model, disguised)
end

-- Shard: a crystal grows where it stands. Scenery only: no tag, no prompt, no
-- value; it crumbles after GrowthLifetime and when the Shard is removed.
local function growCrystal(record: Record, now: number)
	local t = record.Def.Tuning
	for i = #record.Growths, 1, -1 do
		if record.Growths[i].Parent == nil then
			table.remove(record.Growths, i)
		end
	end
	if #record.Growths >= (t.MaxGrowths or 0) then
		return
	end
	local ground = groundTarget(record, record.Root.Position, now) - Vector3.new(0, record.Def.Model.HoverHeight, 0)
	local offset = rng:inDisc(Vector3.zero, 3)
	local crystal = AnomalyModels.crystalGrowth(
		CFrame.new(ground + offset) * CFrame.Angles(rng:range(-0.3, 0.3), rng:range(0, 6.28), rng:range(-0.3, 0.3)),
		rng:range(0.8, 1.3)
	)
	crystal:SetAttribute(Keys.Attributes.GrownBy, record.Uid)
	crystal.Parent = folder
	table.insert(record.Growths, crystal)
	task.delay(t.GrowthLifetime or 30, function()
		crystal:Destroy()
	end)
end

local function spawnAnomaly(def: Definition, point: AnomalySpawner.SpawnPoint, now: number, zs: ZoneState)
	nextUid += 1
	local uid = Uid.new("A") -- unique across servers (anomalies are saved)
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
		Disguised = false,
		Growths = {},
		Zone = zs,
		Decoy = false,
		Source = nil,
		Decoys = {},
	}
	if def.Capture.RequiresReveal then
		setDisguised(records[uid], true)
	end
	zs.Spawner:MarkSpawned(point.Id, now)
	log:Debug(`Spawned {def.Id} {def.DisplayName} ({uid}) at {point.Id}`)
end

local function remove(record: Record, now: number, reason: string, delay: number?)
	if record.Removing then
		return
	end
	record.Removing = true
	records[record.Uid] = nil
	for _, crystal in record.Growths do
		crystal:Destroy()
	end
	if record.Decoy then
		local source = record.Source
		if source then
			local i = table.find(source.Decoys, record)
			if i then
				table.remove(source.Decoys, i)
			end
		end
	elseif record.Escape == nil and record.Zone then
		record.Zone.Spawner:MarkRemoved(record.Def.Id, now)
	end
	for _, d in table.clone(record.Decoys) do
		remove(d, now, "its Echo is gone")
	end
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

-- Echo: a false signal at one of the zone's spawn points (always open floor), not
-- too close to and not too far from the real Echo.
-- Breach: a spot inside the facility bounds that the escaped Echo can "see" (no wall
-- between them), 10..DecoyDistance studs away, or nil.
local function breachDecoySpot(source: Record): Vector3?
	local escape = source.Escape :: EscapeInfo
	local here = source.Root.Position
	local b = escape.Bounds
	for _ = 1, 8 do
		local a = rng:range(0, math.pi * 2)
		local d = rng:range(10, source.Def.Tuning.DecoyDistance)
		local p = here + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		p = Vector3.new(math.clamp(p.X, b.MinX, b.MaxX), 0, math.clamp(p.Z, b.MinZ, b.MaxZ))
		local from = Vector3.new(here.X, math.max(here.Y, AnomalyConfig.SteerHeight), here.Z)
		local to = Vector3.new(p.X, from.Y, p.Z)
		if Common.flat(p - here).Magnitude >= 8 and not blocked(from, to - from) then
			return p
		end
	end
	return nil
end

local function spawnDecoy(source: Record, now: number)
	local zs = source.Zone
	local escape = source.Escape
	if zs == nil and escape == nil then
		return
	end
	local t = source.Def.Tuning
	local here = source.Root.Position
	local point: { Id: string, Position: Vector3 }? = nil
	if escape then
		local spot = breachDecoySpot(source)
		if spot then
			point = { Id = "breach", Position = spot }
		end
	elseif zs then
		local taken = {}
		for _, d in source.Decoys do
			taken[d.Home] = true
		end
		local candidates = {}
		for _, p in zs.Built.SpawnPoints do
			local d = Common.flat(p.Position - here).Magnitude
			if d >= 12 and d <= t.DecoyDistance * 2.5 and not taken[p.Position] then
				table.insert(candidates, p)
			end
		end
		point = rng:pick(candidates)
	end
	if point == nil then
		return
	end
	local uid = Uid.new("A")
	local cf = CFrame.new(point.Position + Vector3.new(0, source.Def.Model.HoverHeight, 0))
		* CFrame.Angles(0, rng:range(0, math.pi * 2), 0)
	local model = AnomalyModels.build(source.Def, cf, uid)
	local root = model.PrimaryPart :: BasePart
	model.Parent = folder
	pcall(root.SetNetworkOwner, root, nil)
	local decoy: Record = {
		Uid = uid,
		Def = source.Def,
		Behavior = source.Behavior,
		Model = model,
		Root = root,
		Align = root:FindFirstChild("AlignPosition") :: AlignPosition,
		Orient = root:FindFirstChild("AlignOrientation") :: AlignOrientation,
		Machine = AnomalyStateMachine.new(source.Def.States, now, "Idle"),
		Home = point.Position,
		PointId = point.Id .. "~decoy",
		Target = nil,
		NextThink = now + rng:range(0, source.Def.ThinkInterval),
		LastActiveAt = now,
		Data = { Decoy = true, ExpireAt = now + t.DecoyLifetime },
		CapturedBy = nil,
		Removing = false,
		Phase = rng:range(0, math.pi * 2),
		Disguised = false,
		Growths = {},
		Zone = zs,
		Decoy = true,
		Source = source,
		Decoys = {},
		Area = if escape then escape.Bounds else nil,
	}
	records[uid] = decoy
	if escape then
		-- Thrown during a breach: it looks exactly like the escaped Echo.
		setDisguised(decoy, false)
		model:SetAttribute(Keys.Attributes.Escaped, true)
	else
		setDisguised(decoy, true)
	end
	table.insert(source.Decoys, decoy)
	log:Debug(`{source.Def.Id} ({source.Uid}) projected a false signal ({uid}) at {point.Id}`)
end

-- Echo: a false signal is exposed (or fades). Clients show "FALSE SIGNAL" from the
-- attribute before the model goes.
local function dissolve(record: Record, now: number, exposed: boolean, why: string?)
	if exposed then
		record.Model:SetAttribute(Keys.Attributes.FalseSignal, true)
	end
	local source = record.Source
	log:Info(
		`{record.Def.Id} false signal {record.Uid} {why or (if exposed then "exposed by a scanner" else "faded")} (Echo {if source
			then source.Uid
			else "?"})`
	)
	remove(record, now, if exposed then "false signal exposed" else "false signal faded", if exposed then 1.2 else 0)
end

-- Echo: project another false signal, or throw its voice from one of its signals
-- (itself included, so the call never tells which one is real).
local function echo(record: Record, now: number)
	if #record.Decoys < (record.Def.Tuning.MaxDecoys or 0) then
		spawnDecoy(record, now)
		return
	end
	local signals = table.clone(record.Decoys)
	table.insert(signals, record)
	local pick = rng:pick(signals)
	if pick then
		setAttributeIfChanged(
			pick.Model,
			Keys.Attributes.EchoCall,
			(pick.Model:GetAttribute(Keys.Attributes.EchoCall) or 0) + 1
		)
	end
end

local function trySpawn(zs: ZoneState, now: number)
	if now < zs.NextSpawnCheck then
		return
	end
	zs.NextSpawnCheck = now + AnomalyConfig.SpawnInterval
	local spawner = zs.Spawner

	local byDef, total, occupied = activeCounts(zs)
	local positions = {}
	local inZone = 0
	for _, s in snapshots do
		table.insert(positions, s.Root)
		if s.Zone == zs.Built.Name then
			inZone += 1
		end
	end
	local state = {
		ActiveByDef = byDef,
		ActiveTotal = total,
		OccupiedPoints = occupied,
		PlayerPositions = positions,
		ZonePlayers = inZone,
		EligiblePlayers = presence:Count(zs.Built.Name, now),
	}
	local def, point = spawner:Choose(now, state)
	if def and point then
		-- Validate again right before creating it (server-side spawn validation).
		local ok, reason = spawner:Validate(def.Id, point.Id, now, state)
		if ok then
			spawnAnomaly(def, point, now, zs)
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

	if decision.Disguised ~= nil and decision.Disguised ~= record.Disguised then
		if decision.Disguised and record.Escape then
			record.Data.Revealed = true -- an escaped Mimic stays identified until recaptured
		else
			setDisguised(record, decision.Disguised)
		end
	end
	if decision.Grow then
		growCrystal(record, now)
	end
	if decision.Dissolve or decision.Fade then
		if record.Decoy then
			dissolve(record, now, decision.Dissolve == true)
		end
		return
	end
	if decision.Collapse then
		log:Info(`{record.Def.Id} {record.Uid} verified as the real Echo; {#record.Decoys} false signal(s) collapse`)
		for _, d in table.clone(record.Decoys) do
			dissolve(d, now, true, "collapsed: the real Echo was found")
		end
	end
	if decision.Echo and not record.Decoy then
		echo(record, now)
	end

	if decision.Windup then
		local center = decision.Windup :: Vector3
		record.Model:SetAttribute(Keys.Attributes.SlamCenter, Vector3.new(center.X, 0, center.Z))
		record.Model:SetAttribute(Keys.Attributes.SlamRadius, decision.SlamRadius or 12)
		record.Model:SetAttribute(Keys.Attributes.SlamWindup, decision.WindupTime or 1.5)
		-- Phase 7C: the attack's name and shape (lanes) for the client's warning.
		record.Model:SetAttribute(Keys.Attributes.AttackKind, decision.AttackKind or "")
		record.Model:SetAttribute(
			Keys.Attributes.AttackLanes,
			if decision.Lanes then AttackShapes.encodeAngles(decision.Lanes) else ""
		)
		record.Model:SetAttribute(Keys.Attributes.AttackLaneWidth, decision.LaneWidth or 0)
		record.Model:SetAttribute(Keys.Attributes.AttackLaneLength, decision.LaneLength or 0)
		record.Model:SetAttribute(
			Keys.Attributes.SlamWarn,
			(record.Model:GetAttribute(Keys.Attributes.SlamWarn) or 0) + 1
		)
	end
	if decision.Slam then
		local center = decision.Slam :: Vector3
		local radius = decision.SlamRadius or 12
		record.Model:SetAttribute(
			Keys.Attributes.SlamCount,
			(record.Model:GetAttribute(Keys.Attributes.SlamCount) or 0) + 1
		)
		local shape: AttackShapes.Attack? = nil
		if decision.Lanes then
			shape = {
				Shape = "Lanes",
				Center = center,
				Angles = decision.Lanes,
				Width = decision.LaneWidth or 6,
				Length = decision.LaneLength or 30,
			}
			for _, listener in shapeListeners do
				task.spawn(listener, shape :: AttackShapes.Attack, decision.DisruptDuration or 2)
			end
		else
			for _, listener in pulseListeners do
				task.spawn(listener, center, radius, decision.DisruptDuration or 2)
			end
		end
		local info: AttackInfo = {
			Uid = record.Uid,
			Key = def.Key,
			Escaped = record.Escape ~= nil,
			Position = center,
			Radius = if shape then nil else radius,
			Shape = shape,
			Kind = decision.AttackKind,
		}
		for _, listener in attackListeners do
			task.spawn(listener, info)
		end
	end
	-- Eclipse blackouts (Phase 7C, never damaging): the warning dims the corona; the
	-- blackout puts the lights out on clients and knocks scanners out server-side.
	if decision.BlackoutWarn then
		record.Model:SetAttribute(Keys.Attributes.BlackoutRadius, decision.BlackoutRadius or 24)
		record.Model:SetAttribute(Keys.Attributes.SlamWindup, decision.BlackoutWarn)
		record.Model:SetAttribute(
			Keys.Attributes.BlackoutWarn,
			(record.Model:GetAttribute(Keys.Attributes.BlackoutWarn) or 0) + 1
		)
	end
	if decision.Blackout then
		local radius = decision.BlackoutRadius or 24
		record.Model:SetAttribute(Keys.Attributes.BlackoutRadius, radius)
		record.Model:SetAttribute(Keys.Attributes.BlackoutDuration, decision.BlackoutDuration or 6)
		record.Model:SetAttribute(
			Keys.Attributes.BlackoutCount,
			(record.Model:GetAttribute(Keys.Attributes.BlackoutCount) or 0) + 1
		)
		for _, listener in blackoutListeners do
			task.spawn(listener, root.Position, radius, decision.DisruptDuration or 3)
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
		local info: AttackInfo = {
			Uid = record.Uid,
			Key = def.Key,
			Escaped = record.Escape ~= nil,
			Position = root.Position,
			Radius = def.Tuning.PulseRadius or 20,
		}
		for _, listener in attackListeners do
			task.spawn(listener, info)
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
		local info: AttackInfo = {
			Uid = record.Uid,
			Key = def.Key,
			Escaped = record.Escape ~= nil,
			Position = root.Position,
			Players = players,
		}
		for _, listener in attackListeners do
			task.spawn(listener, info)
		end
	end
end

local function think(record: Record, now: number)
	local def = record.Def
	local position = record.Root.Position
	local views: { Common.PlayerView } = {}
	local wantsObservation = def.Tuning.ObserveRange ~= nil or def.Capture.RequiresObservation
	local escape = record.Escape
	for _, s in snapshots do
		local area = if escape then escape.Bounds else record.Area
		local near = if area then inRect(s.Root, area) else record.Zone ~= nil and s.Zone == record.Zone.Built.Name
		if near then
			local distance = Common.flat(s.Root - position).Magnitude
			if distance <= AnomalyConfig.ActivationRange then
				local looking = wantsObservation and observing(s, record, now)
				local scanning = looking and s.HasScanner
				table.insert(views, {
					Key = s.Player,
					Position = s.Root,
					Distance = distance,
					Observing = looking,
					Scanning = scanning,
					Lit = scanning,
				})
			end
		end
	end

	if #views == 0 then
		-- Dormant: nobody near. Stand still and check rarely; clean up if left alone too long.
		record.NextThink = now + AnomalyConfig.DormantThinkInterval
		if record.Decoy and now >= (record.Data.ExpireAt or math.huge) then
			dissolve(record, now, false)
			return
		end
		if escape == nil and now - record.LastActiveAt > AnomalyConfig.IdleDespawnAfter then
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
	local perception =
		{ Players = views, Nearest = views[1], Lamps = if record.Zone then record.Zone.Built.Lamps else {} }
	local ok, decision = pcall(record.Behavior.decide, agent, perception, now, rng)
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
	local present = {}
	for _, snap in snapshots do
		table.insert(present, { Key = snap.Player, Zone = snap.Zone, Position = snap.Root })
	end
	presence:Sync(present, now)

	for _, zs in zoneStates do
		local occupied = false
		for _, snap in snapshots do
			if snap.Zone == zs.Built.Name then
				occupied = true
				break
			end
		end
		if occupied then
			zs.LastPlayerAt = now
			trySpawn(zs, now)
		elseif now - zs.LastPlayerAt > AnomalyConfig.EmptyZoneDespawnAfter then
			for _, record in records do
				if record.Escape == nil and record.Zone == zs then
					remove(record, now, "zone empty")
				end
			end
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

	for _, built in WorldService:GetZones() do
		local defs = {}
		for _, def in AnomalyDefinitions.List do
			if table.find(def.Spawn.Zones, built.Name) then
				table.insert(defs, def)
			end
		end
		local zs: ZoneState = {
			Built = built,
			Spawner = AnomalySpawner.new({
				Zone = built.Name,
				MaxActive = AnomalyConfig.ZoneMaxActive[built.Name] or AnomalyConfig.MaxActive,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = AnomalyConfig.PointCooldown,
				ActiveCooldown = AnomalyConfig.ActiveCooldown,
			}, defs, built.SpawnPoints, rng),
			LastPlayerAt = -math.huge,
			NextSpawnCheck = 0,
		}
		table.insert(zoneStates, zs)
		zoneByName[built.Name] = zs
	end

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

-- Studio-only testing aid (DebugAccess): spawn a species at a named spawn point
-- (ignoring its spawn rules) and list live anomalies.
--   game.ServerStorage.CTU_AnomalyDebug:Invoke("Spawn", "CTU-006", "BW05")
--   game.ServerStorage.CTU_AnomalyDebug:Invoke("List")
local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_AnomalyDebug"
	hook.OnInvoke = function(command: string, a: any, b: any)
		if command == "Spawn" then
			local def = typeof(a) == "string" and AnomalyDefinitions.get(a) or nil
			local point, pointZone
			for _, zs in zoneStates do
				for _, p in zs.Built.SpawnPoints do
					if p.Id == b then
						point, pointZone = p, zs
					end
				end
			end
			if def == nil or point == nil or pointZone == nil then
				return "bad args"
			end
			spawnAnomaly(def, point, os.clock(), pointZone)
			return "ok"
		elseif command == "Cooldowns" then
			-- Phase 7E: active (eligible-time) cooldowns and eligible players per zone.
			local out = {}
			local now = os.clock()
			for _, zs in zoneStates do
				local parts = {}
				for _, def in AnomalyDefinitions.List do
					local left = zs.Spawner:ActiveCooldownLeft(def.Id)
					if left > 0 then
						table.insert(parts, string.format("%s %.0fs", def.Key, left))
					end
				end
				table.insert(
					out,
					`{zs.Built.Name}: eligible {presence:Count(zs.Built.Name, now)}; {table.concat(parts, ", ")}`
				)
			end
			return table.concat(out, "\n")
		elseif command == "List" then
			local out = {}
			for uid, r in records do
				local p = r.Root.Position
				table.insert(
					out,
					string.format(
						"%s %s %s %s disguised=%s growths=%d at %.0f,%.0f,%.0f",
						uid,
						if r.Zone then r.Zone.Built.Name else "-",
						r.Def.Key,
						r.Machine.State,
						tostring(r.Disguised),
						#r.Growths,
						p.X,
						p.Y,
						p.Z
					)
				)
			end
			return table.concat(out, "\n")
		end
		return "unknown command"
	end
	hook.Parent = ServerStorage
	log:Info("Studio debug hook ready: ServerStorage.CTU_AnomalyDebug")
end

function AnomalyService:Start()
	createDebugHook()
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
	local parts = {}
	for _, zs in zoneStates do
		local max = AnomalyConfig.ZoneMaxActive[zs.Built.Name] or AnomalyConfig.MaxActive
		table.insert(parts, `{zs.Built.Name} {#zs.Built.SpawnPoints} points (max {max} active)`)
	end
	log:Info(`Ready: {table.concat(parts, ", ")}`)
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
	Recapture: boolean,
	Concealed: boolean, -- a disguised Mimic: not yet identified, so not capturable or discoverable
	FalseSignal: boolean, -- an Echo decoy: never capturable or discoverable, whatever it looks like
}

function AnomalyService:GetCaptureInfo(uid: string): CaptureInfo?
	local record = records[uid]
	if record == nil or record.Removing then
		return nil
	end
	local capture = record.Def.Capture
	if record.Escape then
		-- Emergency recapture takes longer than a wild capture.
		capture = table.clone(capture)
		capture.ChannelTime *= RecaptureChannelMultiplier
	end
	return {
		Uid = uid,
		AnomalyId = record.Def.Id,
		Position = record.Root.Position,
		Capturable = record.Machine.State ~= "Captured" and not record.Decoy,
		Capture = capture,
		Recapture = record.Escape ~= nil,
		-- A false signal is never real: report it concealed so capture refuses it
		-- (Unidentified) and research never counts it as a discovery.
		Concealed = record.Disguised or record.Decoy,
		FalseSignal = record.Decoy,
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

-- Called with every attack (Void pulse, Watcher reach) for damage rules.
-- Phase 7C: a shaped strike (the Unknown's lanes): scanners inside are disrupted.
function AnomalyService:OnShapedPulse(listener: (shape: AttackShapes.Attack, duration: number) -> ())
	table.insert(shapeListeners, listener)
end

-- Phase 7C: an Eclipse blackout at `position` (scanners within `radius` go down).
function AnomalyService:OnBlackout(listener: (position: Vector3, radius: number, scannerDuration: number) -> ())
	table.insert(blackoutListeners, listener)
end

function AnomalyService:OnAttack(listener: (info: AttackInfo) -> ())
	table.insert(attackListeners, listener)
end

---------------------------------------------------------------------------
-- API for BreachService (escaped anomalies)
---------------------------------------------------------------------------

function AnomalyService:SetRecaptureChannelMultiplier(multiplier: number)
	RecaptureChannelMultiplier = multiplier
end

-- Creates an escaped anomaly with an existing Uid at `cf`. Fails if that Uid is
-- already in the world (so a breach can never duplicate an anomaly).
function AnomalyService:SpawnEscaped(def: Definition, uid: string, cf: CFrame, escape: EscapeInfo): (boolean, string?)
	if records[uid] ~= nil then
		return false, "Duplicate"
	end
	local now = os.clock()
	local model = AnomalyModels.build(def, cf, uid)
	model:SetAttribute(Keys.Attributes.Escaped, true)
	local root = model.PrimaryPart :: BasePart
	model.Parent = folder
	pcall(root.SetNetworkOwner, root, nil)
	records[uid] = {
		Uid = uid,
		Def = def,
		Behavior = behaviors[def.Behavior],
		Model = model,
		Root = root,
		Align = root:FindFirstChild("AlignPosition") :: AlignPosition,
		Orient = root:FindFirstChild("AlignOrientation") :: AlignOrientation,
		Machine = AnomalyStateMachine.new(def.States, now, "Idle"),
		Home = cf.Position,
		PointId = "",
		Target = nil,
		NextThink = now + 0.5,
		LastActiveAt = now,
		Data = {},
		CapturedBy = nil,
		Removing = false,
		Phase = rng:range(0, math.pi * 2),
		Escape = escape,
		Disguised = false, -- an escaped Mimic is already known: it never hides again
		Growths = {},
		Decoy = false,
		Source = nil,
		Decoys = {},
	}
	records[uid].Data.Revealed = true
	records[uid].Data.Escaped = true -- behaviours: breach variants (Echo signals, Colossus slams)
	log:Info(`{def.DisplayName} ({uid}) escaped from chamber {escape.ChamberKey}`)
	return true
end

function AnomalyService:IsEscaped(uid: string): boolean
	local record = records[uid]
	return record ~= nil and record.Escape ~= nil and not record.Removing
end

function AnomalyService:GetEscapedCount(): number
	local n = 0
	for _, record in records do
		if record.Escape then
			n += 1
		end
	end
	return n
end

function AnomalyService:GetPosition(uid: string): Vector3?
	local record = records[uid]
	return if record then record.Root.Position else nil
end

-- Removes an escaped anomaly (its owner left). Returns true if it existed.
function AnomalyService:RemoveEscaped(uid: string, reason: string): boolean
	local record = records[uid]
	if record == nil or record.Escape == nil then
		return false
	end
	remove(record, os.clock(), reason)
	return true
end

-- Turns an escaped anomaly into an ordinary wild one in the exploration zone
-- (Breach.OwnerLeftPolicy = "Wild"). It keeps its Uid but can now be captured
-- into an inventory again.
function AnomalyService:ReleaseToWild(uid: string): boolean
	local record = records[uid]
	if record == nil or record.Escape == nil then
		return false
	end
	local zs = zoneByName[record.Def.Spawn.Zones[1]] or zoneStates[1]
	if zs == nil or #zs.Built.SpawnPoints == 0 then
		return false
	end
	local point = zs.Built.SpawnPoints[rng:int(1, #zs.Built.SpawnPoints)]
	record.Escape = nil
	record.Zone = zs
	record.Home = point.Position
	record.PointId = point.Id
	record.Model:SetAttribute(Keys.Attributes.Escaped, nil)
	record.Data.Escaped = nil
	local p = groundTarget(record, point.Position, os.clock())
	record.Model:PivotTo(CFrame.new(p))
	record.Align.Position = p
	record.Target = nil
	return true
end

-- Phase 7D (Anomalous Surge): rarity weight multipliers for one zone's spawner
-- (nil clears them). Returns false for an unknown zone.
function AnomalyService:SetZoneWeightMultipliers(zone: string, multipliers: { [string]: number }?): boolean
	local zs = zoneByName[zone]
	if zs == nil then
		return false
	end
	zs.Spawner:SetWeightMultipliers(multipliers)
	return true
end

-- Phase 7D: which exploration zone a position is in (nil: hub or a facility).
function AnomalyService:ZoneAt(position: Vector3): string?
	return zoneAt(position)
end

function AnomalyService:GetActiveCount(): number
	local n = 0
	for _, record in records do
		if not record.Decoy then
			n += 1
		end
	end
	return n
end

return AnomalyService
