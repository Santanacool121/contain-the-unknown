--!strict
-- Phase 7D: world events. Server-authoritative: the server picks the event, makes
-- its objects, checks every interaction, keeps progress and pays rewards. Clients
-- only display the WorldEvent messages and the replicated objects.
--
--   EventScheduler  when (one major event at a time, gaps, cooldowns, warnings)
--   EventRun        objectives, participation, rewards (each paid once)
--   EventRules      eligibility, the surge zone, crisis target, strike targets
--
-- Events (Shared/Events/EventDefinitions):
--   PowerFailure       hub generators to restore; stability pressure on veterans'
--                      chambers (never below the Warning band; less with Backup Power)
--   ContainmentCrisis  veterans' maintenance needs brought forward; anyone may
--                      maintain anyone's chambers; maintenance and recaptures count
--   AnomalousSurge     rarer tiers weigh more in one zone; captures there count
--   RealityCollapse    tears and pylons in Site Zero; telegraphed collapse strikes
--
-- Cleanup: every object lives in workspace.WorldEvent and is destroyed at the end;
-- pressure, the assist rule and surge weights are cleared; strike threads check the
-- run they belong to before landing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventDefinitions = require(Shared.Events.EventDefinitions)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local ZoneAccess = require(Shared.ZoneAccess)
local ZoneInfo = require(Shared.ZoneInfo)

local Server = script.Parent.Parent
local EventRules = require(Server.Events.EventRules)
local EventRun = require(Server.Events.EventRun)
local EventScheduler = require(Server.Events.EventScheduler)
local DebugAccess = require(Server.Util.DebugAccess)
local Rng = require(Server.Util.Rng)

type Definition = EventDefinitions.Definition

local log = Logger.new("EventService")

local EventService = {
	Priority = 89, -- after ZoneService and ResearchService, before DataService
}

local Schedule = EventDefinitions.Schedule

local NetService: any
local ContainmentService: any
local CaptureService: any
local AnomalyService: any
local ResearchService: any
local EconomyService: any
local FacilityService: any
local WorldService: any
local DataService: any

local rng = Rng.new()
local scheduler: EventScheduler.Scheduler
local run: EventRun.Run? = nil
local folder: Folder
local lastSent: { [Player]: string } = {}

-- Interactive objects of the running event: id -> { Part, Done }.
type Object = { Id: string, Objective: string, Part: BasePart, Done: boolean, Hold: number }
local objects: { [string]: Object } = {}
local nextStrikeAt = math.huge

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil, nil
	end
	return humanoid, root
end

local function loadedPlayers(): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if DataService == nil or DataService:IsLoaded(player) then
			table.insert(out, player)
		end
	end
	return out
end

local function isBeginner(player: Player): boolean
	local progress = ResearchService:ZoneProgress(player)
	local tutorial = DataService and DataService:GetSection(player, "Tutorial")
	local inTutorial = tutorial ~= nil and not tutorial.Done and not tutorial.Skipped
	return EventRules.isBeginner(progress.Rank, inTutorial)
end

-- Contained chambers that have maintenance, in a facility.
local function maintainedChambers(facilityId: number): number
	local manager = ContainmentService:GetManager()
	local count = 0
	for _, chamber in ContainmentService:GetChambers(facilityId) do
		if chamber.State == "Contained" and manager:RequirementOf(chamber) then
			count += 1
		end
	end
	return count
end

local function facts(): EventRules.Facts
	local players = loadedPlayers()
	local f: EventRules.Facts = { Players = #players, Veterans = 0, VeteranChambers = 0, Enterable = {} }
	for _, player in players do
		if not isBeginner(player) then
			f.Veterans += 1
			local id = FacilityService:GetFacilityId(player)
			if id then
				f.VeteranChambers += maintainedChambers(id)
			end
		end
		for _, zone in ZoneAccess.Zones do
			if ResearchService:CanEnterZone(player, zone.Id) then
				f.Enterable[zone.Id] = (f.Enterable[zone.Id] or 0) + 1
			end
		end
	end
	return f
end

local function zoneName(zone: string?): string?
	if zone == nil then
		return nil
	end
	local info = ZoneAccess.get(zone)
	return if info then info.DisplayName else zone
end

local function announce(text: string, color: string?)
	NetService:FireAllClients("WorldEvent", "Announce", { Text = text, Color = color or "Amber" })
end

local function groundAt(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local anomalies = workspace:FindFirstChild("Anomalies")
	if anomalies then
		table.insert(exclude, anomalies)
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(position + Vector3.new(0, 12, 0), Vector3.new(0, -60, 0), params)
	return if hit then hit.Position else position
end

---------------------------------------------------------------------------
-- Client state
---------------------------------------------------------------------------

local function stateFor(player: Player): { [string]: any }?
	local current = scheduler.Current
	local r = run
	if current == nil or r == nil then
		return nil
	end
	local def = current.Def
	local objectives = {}
	for _, o in r.Objectives do
		table.insert(objectives, { Label = o.Label, Progress = o.Progress, Target = o.Target })
	end
	local offset = serverNow() - os.clock()
	return {
		Id = def.Id,
		Name = def.Name,
		Description = def.Description,
		Color = def.Color,
		Phase = current.Phase,
		StartsAt = current.StartAt + offset,
		EndsAt = current.EndAt + offset,
		Zone = r.Zone,
		ZoneName = zoneName(r.Zone),
		Objectives = objectives,
		Score = r:ScoreOf(player.UserId),
		MinScore = r:MinScore(),
	}
end

local function encode(state: { [string]: any }): string
	local parts = { state.Id, state.Phase, tostring(state.Score), tostring(math.floor(state.EndsAt)) }
	for _, o in state.Objectives do
		table.insert(parts, `{o.Progress}/{o.Target}`)
	end
	return table.concat(parts, "|")
end

local function sendState(player: Player, force: boolean?)
	local state = stateFor(player)
	if state == nil then
		if lastSent[player] ~= nil then
			lastSent[player] = nil
			NetService:FireClient("WorldEvent", player, "Clear", {})
		end
		return
	end
	local key = encode(state)
	if force or lastSent[player] ~= key then
		lastSent[player] = key
		NetService:FireClient("WorldEvent", player, "State", state)
	end
end

local function sendAll()
	for _, player in Players:GetPlayers() do
		sendState(player)
	end
end

---------------------------------------------------------------------------
-- Objects (generators, tears, pylons)
---------------------------------------------------------------------------

local function contribute(player: Player, objectiveId: string, points: number, token: string?): boolean
	local r = run
	local current = scheduler.Current
	if r == nil or current == nil or current.Phase ~= "Active" then
		return false
	end
	local ok = r:Contribute(player.UserId, objectiveId, points, token, os.clock())
	if ok then
		sendAll()
	end
	return ok
end

local finish: (outcome: EventRun.Outcome) -> ()

-- Server side of an object's prompt: the event must be active, the object not done,
-- the player alive and within reach. Exposed (DebugInteract) for Studio tests.
local function interact(player: Player, id: string): (boolean, string?)
	local object = objects[id]
	local current = scheduler.Current
	if object == nil or current == nil or run == nil then
		return false, "NoObject"
	end
	if current.Phase ~= "Active" then
		return false, "NotActive"
	end
	if object.Done then
		return false, "Done"
	end
	local _, root = rootOf(player)
	if root == nil then
		return false, "NoCharacter"
	end
	if (root.Position - object.Part.Position).Magnitude > 14 then
		return false, "TooFar"
	end
	if not contribute(player, object.Objective, 1, id) then
		return false, "Refused"
	end
	object.Done = true
	object.Part.Color = Color3.fromRGB(132, 204, 128)
	local prompt = object.Part:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
	end
	if object.Objective == "Tears" then
		object.Part.Transparency = 1
		object.Part.CanQuery = false
	end
	log:Info(`{player.Name} completed {id} ({current.Def.Id})`)
	if run and run:IsComplete() then
		finish("Success")
	end
	return true
end

local function addObject(
	id: string,
	objective: string,
	part: BasePart,
	action: string,
	objectText: string,
	hold: number
)
	part.Name = id
	part.Anchored = true
	part.CanCollide = objective ~= "Tears"
	part.CastShadow = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EventPrompt"
	prompt.ActionText = action
	prompt.ObjectText = objectText
	prompt.HoldDuration = hold
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player: Player)
		interact(player, id)
	end)
	part.Parent = folder
	objects[id] = { Id = id, Objective = objective, Part = part, Done = false, Hold = hold }
end

local GENERATOR_SPOTS = {
	Vector3.new(-50, 0, 6),
	Vector3.new(50, 0, 6),
	Vector3.new(-50, 0, 34),
	Vector3.new(50, 0, 34),
	Vector3.new(-26, 0, 38),
	Vector3.new(26, 0, 38),
}

local function makeGenerators(count: number, hold: number)
	for i = 1, math.min(count, #GENERATOR_SPOTS) do
		local ground = groundAt(GENERATOR_SPOTS[i])
		local part = Instance.new("Part")
		part.Size = Vector3.new(4, 5, 4)
		part.Material = Enum.Material.Metal
		part.Color = Color3.fromRGB(226, 72, 58)
		part.CFrame = CFrame.new(ground + Vector3.new(0, 2.5, 0))
		addObject(`Generator{i}`, "Generators", part, "Restore generator", "Emergency generator", hold)
	end
end

-- Site Zero spawn points sit on walkable floor away from the safe entry.
local function siteZeroSpots(count: number): { Vector3 }
	local built = WorldService:GetZoneByName("SiteZero")
	local pool = {}
	if built then
		for _, p in built.SpawnPoints do
			table.insert(pool, p.Position)
		end
	end
	local out = {}
	while #pool > 0 and #out < count do
		table.insert(out, table.remove(pool, rng:int(1, #pool)) :: Vector3)
	end
	return out
end

local function makeCollapse(tears: number, pylons: number, tuning: { [string]: any })
	local spots = siteZeroSpots(tears + pylons)
	for i, spot in spots do
		local ground = groundAt(spot)
		local part = Instance.new("Part")
		if i <= tears then
			part.Size = Vector3.new(0.4, 7, 3)
			part.Material = Enum.Material.Neon
			part.Color = Color3.fromRGB(150, 70, 230)
			part.Transparency = 0.25
			part.CFrame = CFrame.new(ground + Vector3.new(0, 4.5, 0)) * CFrame.Angles(0, rng:range(0, 6.28), 0.2)
			addObject(`Tear{i}`, "Tears", part, "Seal tear", "Reality tear", tuning.TearHold)
		else
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(8, 2.4, 2.4)
			part.Material = Enum.Material.Metal
			part.Color = Color3.fromRGB(226, 72, 58)
			part.CFrame = CFrame.new(ground + Vector3.new(0, 4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			addObject(`Pylon{i - tears}`, "Pylons", part, "Stabilise pylon", "Field pylon", tuning.PylonHold)
		end
	end
	return #spots
end

---------------------------------------------------------------------------
-- Collapse strikes
---------------------------------------------------------------------------

local function strike(center: Vector3, tuning: { [string]: any }, runId: string)
	local ring = Instance.new("Part")
	ring.Name = "CollapseWarning"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, tuning.StrikeRadius * 2, tuning.StrikeRadius * 2)
	ring.CFrame = CFrame.new(center + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(226, 72, 58)
	ring.Transparency = 0.55
	ring.Parent = folder
	task.delay(tuning.StrikeWarning, function()
		local current = scheduler.Current
		if ring.Parent == nil or current == nil or current.RunId ~= runId or current.Phase ~= "Active" then
			ring:Destroy()
			return
		end
		ring.Transparency = 0.1
		for _, player in Players:GetPlayers() do
			local humanoid, root = rootOf(player)
			if humanoid and root and EventRules.inStrike(center, tuning.StrikeRadius, root.Position) then
				humanoid:TakeDamage(tuning.StrikeDamage)
			end
		end
		task.delay(0.4, function()
			ring:Destroy()
		end)
	end)
end

local function strikeWave(tuning: { [string]: any }, runId: string)
	local positions = {}
	for _, player in Players:GetPlayers() do
		local _, root = rootOf(player)
		if root and ZoneInfo.inRect(root.Position, ZoneInfo.Zones.SiteZero.Bounds) then
			table.insert(positions, root.Position)
		end
	end
	local targets = EventRules.strikeTargets(positions, tuning.StrikeTargetsMax, ZoneInfo.Zones.SiteZero.SafeZone, rng)
	for _, p in targets do
		strike(groundAt(p), tuning, runId)
	end
end

---------------------------------------------------------------------------
-- Event lifecycle
---------------------------------------------------------------------------

local function exemptFacilities(): { [number]: boolean }
	local exempt = {}
	for _, player in Players:GetPlayers() do
		local id = FacilityService:GetFacilityId(player)
		if id and isBeginner(player) then
			exempt[id] = true
		end
	end
	return exempt
end

local function applyPressure()
	local current = scheduler.Current
	if current == nil or current.Def.Id ~= "PowerFailure" or current.Phase ~= "Active" then
		return
	end
	local t = current.Def.Tuning
	ContainmentService:GetManager():SetPressure({
		DrainPerSecond = t.DrainPerSecond,
		Floor = t.Floor,
		BackupPowerMultiplier = t.BackupPowerMultiplier,
		Exempt = exemptFacilities(),
	})
end

-- Creates the run (objectives scaled to the players now) when the warning starts.
local function prepare(current: EventScheduler.Current, zone: string?): EventRun.Run
	local def = current.Def
	local f = facts()
	local t = def.Tuning
	local r: EventRun.Run
	if def.Id == "PowerFailure" then
		r = EventRun.new(def, current.RunId, {
			{ Id = "Generators", Label = "Restore generators", Spec = t.Generators },
		}, f.Players)
	elseif def.Id == "ContainmentCrisis" then
		r = EventRun.new(def, current.RunId, {
			{
				Id = "Stabilise",
				Label = "Maintain or recapture",
				Target = EventRules.crisisTarget(f.Players, f.VeteranChambers),
			},
		}, f.Players)
	elseif def.Id == "AnomalousSurge" then
		local players = math.max(1, f.Enterable[zone or ""] or 1)
		r = EventRun.new(def, current.RunId, {
			{ Id = "Captures", Label = `Capture anomalies in {zoneName(zone) or "the zone"}`, Spec = t.Target },
		}, players)
		r.Zone = zone
	else
		local players = math.max(1, f.Enterable.SiteZero or 1)
		r = EventRun.new(def, current.RunId, {
			{ Id = "Tears", Label = "Seal reality tears", Spec = t.Tears },
			{ Id = "Pylons", Label = "Stabilise field pylons", Spec = t.Pylons },
		}, players)
		r.Zone = "SiteZero"
	end
	return r
end

local function start(current: EventScheduler.Current)
	local def = current.Def
	local r = run :: EventRun.Run
	local t = def.Tuning
	local now = os.clock()
	ReplicatedStorage:SetAttribute(Keys.Attributes.WorldEvent, def.Id)
	if def.Id == "PowerFailure" then
		makeGenerators((r:Objective("Generators") :: EventRun.Objective).Target, t.HoldDuration)
		applyPressure()
		announce("CRITICAL POWER FAILURE - restore the emergency generators in the hub!", def.Color)
	elseif def.Id == "ContainmentCrisis" then
		local manager = ContainmentService:GetManager()
		for _, player in Players:GetPlayers() do
			local id = FacilityService:GetFacilityId(player)
			if id and not isBeginner(player) then
				manager:BringNeedsForward(id, t.NeedWithin, now)
			end
		end
		if t.AssistOthers then
			ContainmentService:SetAssistRule(function(player: Player, facilityId: number)
				local c = scheduler.Current
				return c ~= nil
					and c.Def.Id == "ContainmentCrisis"
					and c.Phase == "Active"
					and FacilityService:GetOwner(facilityId) ~= nil
					and FacilityService:GetOwner(facilityId) ~= player
			end)
			ReplicatedStorage:SetAttribute(Keys.Attributes.CrisisAssist, true)
		end
		announce("CONTAINMENT CRISIS - help keep every chamber stable!", def.Color)
	elseif def.Id == "AnomalousSurge" then
		AnomalyService:SetZoneWeightMultipliers(r.Zone, t.WeightMultipliers)
		announce(`ANOMALOUS SURGE in {zoneName(r.Zone)} - rarer anomalies are appearing!`, def.Color)
	elseif def.Id == "RealityCollapse" then
		local tears = (r:Objective("Tears") :: EventRun.Objective).Target
		local pylons = (r:Objective("Pylons") :: EventRun.Objective).Target
		local made = makeCollapse(tears, pylons, t)
		if made < tears + pylons then
			log:Warn(`Reality Collapse: only {made} spots for {tears + pylons} objects`)
		end
		nextStrikeAt = now + t.StrikeInterval
		announce("REALITY COLLAPSE at Site Zero - seal the tears, stabilise the pylons!", def.Color)
	end
	log:Info(`Event started: {def.Id} ({current.RunId})`)
	sendAll()
end

local function cleanup()
	ContainmentService:GetManager():SetPressure(nil)
	ContainmentService:SetAssistRule(nil)
	ReplicatedStorage:SetAttribute(Keys.Attributes.CrisisAssist, false)
	ReplicatedStorage:SetAttribute(Keys.Attributes.WorldEvent, "")
	for _, zone in WorldService:GetZones() do
		AnomalyService:SetZoneWeightMultipliers(zone.Name, nil)
	end
	table.clear(objects)
	folder:ClearAllChildren()
	nextStrikeAt = math.huge
end

local function pay(r: EventRun.Run)
	local ledger = EconomyService:GetLedger()
	local now = os.clock()
	for userId, payout in r:Payouts() do
		local player = Players:GetPlayerByUserId(userId)
		if player == nil or not ledger:IsOpen(player) then
			log:Info(`Event reward for {userId} forfeited (not in the server)`)
			continue
		end
		if not r:MarkPaid(userId) then
			continue
		end
		if payout.Credits > 0 then
			ledger:Credit(player, payout.Credits, `Event: {r.Def.Name}`, now)
		end
		ResearchService:GrantXp(player, payout.Xp)
		EconomyService:MarkDirty(player)
		NetService:FireClient("WorldEvent", player, "Result", {
			Name = r.Def.Name,
			Outcome = r.Outcome,
			Credits = payout.Credits,
			Xp = payout.Xp,
			Score = payout.Score,
			Color = r.Def.Color,
		})
		log:Info(`{player.Name} earned {payout.Credits} CR, {payout.Xp} XP from {r.RunId}`)
	end
end

finish = function(outcome: EventRun.Outcome)
	local current = scheduler.Current
	local r = run
	if current == nil then
		return
	end
	local wasActive = current.Phase == "Active"
	scheduler:Finish(os.clock())
	run = nil
	cleanup()
	if r == nil then
		return
	end
	r:Finish(outcome)
	if wasActive then
		local paidTo = {}
		for userId in r:Payouts() do
			paidTo[userId] = true
		end
		pay(r)
		local text = if outcome == "Success"
			then `{r.Def.Name} resolved. Well done, agents.`
			elseif outcome == "Failed" then `{r.Def.Name} is over. Objectives not completed.`
			else `{r.Def.Name} cancelled.`
		announce(text, if outcome == "Success" then "Good" else "Dim")
		for _, player in Players:GetPlayers() do
			if not paidTo[player.UserId] and r.Participants[player.UserId] and outcome ~= "Cancelled" then
				NetService:FireClient("WorldEvent", player, "Result", {
					Name = r.Def.Name,
					Outcome = outcome,
					Credits = 0,
					Xp = 0,
					Score = r:ScoreOf(player.UserId),
					MinScore = r:MinScore(),
					Color = r.Def.Color,
				})
			end
		end
	end
	log:Info(`Event ended: {r.RunId} {outcome}`)
	sendAll()
end

-- Announces an event (warning phase). `warning` overrides WarningTime (debug).
local function begin(def: Definition, zone: string?, warning: number?): (boolean, string?)
	local now = os.clock()
	local current, reason = scheduler:Begin(def, now, warning)
	if current == nil then
		return false, reason
	end
	if def.Id == "AnomalousSurge" and zone == nil then
		zone = EventRules.pickSurgeZone(facts(), rng)
		if zone == nil then
			scheduler:Finish(now)
			return false, "NoZone"
		end
	end
	run = prepare(current, zone)
	local seconds = math.floor(current.StartAt - now + 0.5)
	announce(EventDefinitions.format(def.Warning, { seconds = seconds, zone = zoneName(zone) or "" }), def.Color)
	log:Info(`Event warning: {def.Id} ({current.RunId}) in {seconds}s`)
	sendAll()
	return true
end

local function tick()
	local now = os.clock()
	if scheduler:Due(now) then
		local def = scheduler:Pick(now, EventRules.eligible(facts()))
		if def then
			begin(def)
		end
	end
	local transition = scheduler:Advance(now)
	local current = scheduler.Current
	if transition == "Started" and current then
		start(current)
	elseif transition == "Expired" then
		finish(if run and run:IsComplete() then "Success" else "Failed")
		return
	end
	current = scheduler.Current
	if current and current.Phase == "Active" then
		if current.Def.Id == "PowerFailure" then
			applyPressure() -- beginners joining or ranking up mid-event
		elseif current.Def.Id == "RealityCollapse" and now >= nextStrikeAt then
			nextStrikeAt = now + current.Def.Tuning.StrikeInterval
			strikeWave(current.Def.Tuning, current.RunId)
		end
	end
	sendAll()
end

---------------------------------------------------------------------------
-- Contributions from other services
---------------------------------------------------------------------------

local function activeId(): string?
	local current = scheduler.Current
	return if current and current.Phase == "Active" then current.Def.Id else nil
end

local function onMaintained(player: Player, chamber: any)
	if activeId() == "ContainmentCrisis" then
		contribute(player, "Stabilise", 1, nil)
		log:Info(`{player.Name} maintained {chamber.Key} during the crisis`)
		if run and run:IsComplete() then
			finish("Success")
		end
	end
end

local function onRecaptured(uid: string, helpers: { Player })
	if activeId() ~= "ContainmentCrisis" then
		return
	end
	local points = (scheduler.Current :: EventScheduler.Current).Def.Tuning.RecapturePoints
	for _, player in helpers do
		contribute(player, "Stabilise", points, `{uid}:{player.UserId}`)
	end
	if run and run:IsComplete() then
		finish("Success")
	end
end

local function onCaptured(player: Player, uid: string, _anomalyId: string)
	local r = run
	if activeId() ~= "AnomalousSurge" or r == nil then
		return
	end
	local _, root = rootOf(player)
	if root and AnomalyService:ZoneAt(root.Position) == r.Zone then
		contribute(player, "Captures", 1, uid)
		if r:IsComplete() then
			finish("Success")
		end
	end
end

local function onPlayerRemoving(player: Player)
	lastSent[player] = nil
	local r = run
	if r == nil then
		return
	end
	-- Fewer players: lower scaled targets (never below progress made), so the rest
	-- can still finish. Contributions stay with the UserId for a rejoin.
	task.defer(function()
		if run ~= r then
			return
		end
		local f = facts()
		local players = if r.Zone then math.max(1, f.Enterable[r.Zone] or 1) else math.max(1, f.Players)
		r:Rescale(players)
		sendAll()
	end)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function EventService:Init(services: { [string]: any })
	NetService = services.NetService
	ContainmentService = services.ContainmentService
	CaptureService = services.CaptureService
	AnomalyService = services.AnomalyService
	ResearchService = services.ResearchService
	EconomyService = services.EconomyService
	FacilityService = services.FacilityService
	WorldService = services.WorldService
	DataService = services.DataService
	assert(
		NetService
			and ContainmentService
			and CaptureService
			and AnomalyService
			and ResearchService
			and EconomyService
			and FacilityService
			and WorldService,
		"EventService is missing a service"
	)
	scheduler = EventScheduler.new(Schedule, EventDefinitions.List, rng, os.clock())
	folder = Instance.new("Folder")
	folder.Name = "WorldEvent"
	folder.Parent = workspace
	ReplicatedStorage:SetAttribute(Keys.Attributes.WorldEvent, "")
	ReplicatedStorage:SetAttribute(Keys.Attributes.CrisisAssist, false)
end

-- Studio-only testing aid (DebugAccess):
--   game.ServerStorage.CTU_EventDebug:Invoke("Start", "PowerFailure", 5)        -- warning seconds
--   game.ServerStorage.CTU_EventDebug:Invoke("Start", "AnomalousSurge", 5, "Blackwood")
--   game.ServerStorage.CTU_EventDebug:Invoke("Status")
--   game.ServerStorage.CTU_EventDebug:Invoke("Interact", "Player1", "Generator1") -- as that player's prompt
--   game.ServerStorage.CTU_EventDebug:Invoke("End", "Failed")                    -- or "Success" / "Cancelled"
--   game.ServerStorage.CTU_EventDebug:Invoke("Next", 60)                         -- next scheduled pick in 60 s
--   game.ServerStorage.CTU_EventDebug:Invoke("Expire")                           -- run out the clock now
local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_EventDebug"
	hook.OnInvoke = function(command: string, a: any, b: any, c: any)
		if command == "Start" then
			local def = typeof(a) == "string" and EventDefinitions.get(a) or nil
			if def == nil then
				return "unknown event"
			end
			local ok, reason = begin(def, if typeof(c) == "string" then c else nil, tonumber(b))
			return if ok then "ok" else tostring(reason)
		elseif command == "Status" then
			local current = scheduler.Current
			local r = run
			if current == nil or r == nil then
				return `idle; next pick in {math.floor(scheduler.NextAt - os.clock())}s`
			end
			local lines = {
				`{current.RunId} {current.Phase} zone={r.Zone or "-"} ends in {math.floor(current.EndAt - os.clock())}s`,
			}
			for _, o in r.Objectives do
				table.insert(lines, `  {o.Id} {o.Progress}/{o.Target}`)
			end
			for userId, p in r.Participants do
				table.insert(lines, `  user {userId} score {p.Score}`)
			end
			local ids = {}
			for id, o in objects do
				table.insert(ids, id .. (if o.Done then "*" else ""))
			end
			table.sort(ids)
			table.insert(lines, "  objects: " .. table.concat(ids, " "))
			local pressure = ContainmentService:GetManager():GetPressure()
			table.insert(lines, `  pressure={pressure ~= nil} folder={#folder:GetChildren()}`)
			return table.concat(lines, "\n")
		elseif command == "Interact" then
			local player = Players:FindFirstChild(tostring(a))
			if player == nil or not player:IsA("Player") then
				return "no player"
			end
			local ok, reason = interact(player, tostring(b))
			return if ok then "ok" else tostring(reason)
		elseif command == "End" then
			finish(if a == "Success" or a == "Failed" then a else "Cancelled")
			return "ok"
		elseif command == "Expire" then
			local current = scheduler.Current
			if current == nil then
				return "idle"
			end
			current.StartAt = math.min(current.StartAt, os.clock())
			current.EndAt = os.clock()
			tick()
			tick()
			return "ok"
		elseif command == "Next" then
			scheduler.NextAt = os.clock() + (tonumber(a) or 0)
			return "ok"
		elseif command == "Strike" then
			local current = scheduler.Current
			if current == nil or current.Def.Id ~= "RealityCollapse" then
				return "no collapse"
			end
			strikeWave(current.Def.Tuning, current.RunId)
			return "ok"
		end
		return "unknown command"
	end
	hook.Parent = ServerStorage
	log:Info("Studio debug hook ready: ServerStorage.CTU_EventDebug")
end

function EventService:Start()
	createDebugHook()
	ContainmentService:OnMaintained(onMaintained)
	CaptureService:OnRecaptured(onRecaptured)
	CaptureService:OnCaptured(onCaptured)
	Players.PlayerAdded:Connect(function(player: Player)
		task.delay(2, function()
			if player.Parent == Players then
				sendState(player, true)
			end
		end)
	end)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulated += dt
		if accumulated < Schedule.UpdateInterval then
			return
		end
		accumulated = 0
		local ok, err = pcall(tick)
		if not ok then
			log:Error("Event tick failed: " .. tostring(err))
		end
	end)
	log:Info(`Ready: first event check in {math.floor(scheduler.NextAt - os.clock())}s`)
end

-- For other services and tests.
function EventService:GetActiveEventId(): string?
	return activeId()
end

function EventService:GetRun(): EventRun.Run?
	return run
end

return EventService
