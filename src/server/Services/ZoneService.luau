--!strict
-- Zone travel (Phase 7B): the mine lifts and who may use them.
--
--   * Every lift call panel (a part named "LiftCall" with a LiftTo attribute, built by
--     MineBuilder) gets a ProximityPrompt. The server decides everything: the player
--     must be alive, beside the panel, and - for a zone - pass
--     ResearchService:CanEnterZone. A refused player gets a ZoneFeedback "Denied"
--     message listing exactly what is missing.
--   * Travel: ZoneFeedback "Travel" (the client fades the screen), a short pause,
--     then the server streams the destination in and moves the character.
--   * A sweep once a second returns anyone inside a gated zone who is not allowed
--     there (for example after a rank or equipment change, or a teleport exploit).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)
local ZoneAccess = require(Shared.ZoneAccess)

local WorldFolder = script.Parent.Parent.World
local MineBuilder = require(WorldFolder.MineBuilder)

local log = Logger.new("ZoneService")

local ZoneService = {
	Priority = 88, -- after ResearchService (zone access rules)
}

local USE_RANGE = 14 -- studs from the panel
local COOLDOWN = 2.5 -- seconds between lift rides per player
local TRAVEL_DELAY = 0.45 -- lets the client fade out first
local SWEEP_PERIOD = 1

local WorldService: any
local ResearchService: any
local NetService: any

local lastRide: { [Player]: number } = {}
local travelling: { [Player]: boolean } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function inRect(p: Vector3, r: any): boolean
	return p.X >= r.MinX and p.X <= r.MaxX and p.Z >= r.MinZ and p.Z <= r.MaxZ
end

local function displayName(zoneId: string): string
	local zone = ZoneAccess.get(zoneId)
	return if zone then zone.DisplayName else zoneId
end

-- (allowed, lines): lines explain a refusal.
local function check(player: Player, zoneId: string): (boolean, { string })
	local ok, reason = ResearchService:CanEnterZone(player, zoneId)
	if ok then
		return true, {}
	end
	local zone = ZoneAccess.get(zoneId)
	if zone == nil or reason == "UnknownZone" then
		return false, { "Unknown destination." }
	end
	if reason == "NotBuilt" then
		return false, { "This site has not been surveyed yet." }
	end
	return false, ZoneAccess.describe(ZoneAccess.missing(zone, ResearchService:ZoneProgress(player)))
end

local function moveTo(player: Player, target: CFrame)
	local character = player.Character
	if character == nil then
		return
	end
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Character == character and character.Parent ~= nil then
		character:PivotTo(target)
	end
end

local function travel(player: Player, to: string)
	if travelling[player] then
		return
	end
	travelling[player] = true
	local target = if to == "Hub" then MineBuilder.arrival(nil, "Hub") else MineBuilder.arrival(nil, "Mine")
	NetService:FireClient("ZoneFeedback", player, "Travel", { Zone = to, DisplayName = displayName(to) })
	task.delay(TRAVEL_DELAY, function()
		travelling[player] = nil
		if player.Parent == Players and rootOf(player) ~= nil then
			moveTo(player, target)
			log:Info(`{player.Name} took the lift to {to}`)
			if to ~= "Hub" and ResearchService.ZoneEntered then
				ResearchService:ZoneEntered(player, to) -- contracts ("Into the Dark")
			end
		end
	end)
end

-- Server-side handling of a lift prompt. Exposed for tests.
function ZoneService:RequestLift(player: Player, panel: BasePart): (boolean, string?)
	local to = panel:GetAttribute(MineBuilder.LiftAttribute)
	if typeof(to) ~= "string" then
		return false, "NoLift"
	end
	local root = rootOf(player)
	if root == nil then
		return false, "NotAlive"
	end
	if (root.CFrame.Position - panel.CFrame.Position).Magnitude > USE_RANGE then
		return false, "TooFar"
	end
	local now = os.clock()
	if lastRide[player] and now - lastRide[player] < COOLDOWN then
		return false, "Cooldown"
	end
	if to ~= "Hub" then
		local ok, lines = check(player, to)
		if not ok then
			NetService:FireClient(
				"ZoneFeedback",
				player,
				"Denied",
				{ Zone = to, DisplayName = displayName(to), Lines = lines }
			)
			return false, "Denied"
		end
	end
	lastRide[player] = now
	travel(player, to)
	return true
end

local function attachPrompt(panel: BasePart)
	if panel:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LiftPrompt"
	prompt.ActionText = tostring(panel:GetAttribute("LiftLabel") or "Use lift")
	prompt.ObjectText = "Mine lift"
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	prompt.Triggered:Connect(function(player: Player)
		ZoneService:RequestLift(player, panel)
	end)
end

-- Anyone inside a gated zone who may not be there goes back to the hub lift.
function ZoneService:Sweep()
	for _, zone in WorldService:GetZones() do
		local info = ZoneAccess.get(zone.Name)
		if info == nil or next(info.Requires) == nil then
			continue
		end
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root and inRect(root.CFrame.Position, zone.Bounds) and not travelling[player] then
				local ok, lines = check(player, zone.Name)
				if not ok then
					NetService:FireClient(
						"ZoneFeedback",
						player,
						"Removed",
						{ Zone = zone.Name, DisplayName = info.DisplayName, Lines = lines }
					)
					log:Warn(`{player.Name} was inside {zone.Name} without access; returned to the hub`)
					moveTo(player, MineBuilder.arrival(nil, "Hub"))
				end
			end
		end
	end
end

function ZoneService:Init(services: { [string]: any })
	WorldService = services.WorldService
	ResearchService = services.ResearchService
	NetService = services.NetService
	assert(
		WorldService and ResearchService and NetService,
		"ZoneService needs WorldService, ResearchService and NetService"
	)
end

function ZoneService:Start()
	local panels = 0
	for _, d in workspace:GetDescendants() do
		if d.Name == "LiftCall" and d:IsA("BasePart") and d:GetAttribute(MineBuilder.LiftAttribute) ~= nil then
			attachPrompt(d)
			panels += 1
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRide[player] = nil
		travelling[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(SWEEP_PERIOD)
			local ok, err = pcall(ZoneService.Sweep, ZoneService)
			if not ok then
				log:Warn(`Zone sweep failed: {err}`)
			end
		end
	end)
	log:Info(`Zone lifts ready ({panels} panels)`)
end

return ZoneService
