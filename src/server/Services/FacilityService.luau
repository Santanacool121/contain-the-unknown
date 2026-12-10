--!strict
-- Server-authoritative facility ownership.
--
--   * Builds a facility on every plot at start-up.
--   * Assigns each joining player the lowest-numbered free plot (one per player),
--     using the pure FacilityRegistry (unit-tested in tests/specs).
--   * Provides each owner's spawn point (SpawnService does the spawning).
--   * When an owner leaves, rebuilds the facility from the layout so nothing
--     they changed carries over, and frees the plot for the next player.
--   * Is the only authority on who owns what. Future code that changes a facility
--     must call FacilityService:AuthorizeModification first.
--
-- Facilities stay open to visitors: anyone can walk in. Only changes are owner-only.
--
-- Ownership lives only in the registry. The PlotId/OwnerUserId attributes on models
-- and FacilityId on players are display copies written by the server; clients
-- cannot change them on the server, and this module never reads them back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)

local FacilityRegistry = require(script.Parent.Parent.Facilities.FacilityRegistry)
local FacilityBuilder = require(script.Parent.Parent.World.FacilityBuilder)
local FacilityLayout = require(script.Parent.Parent.World.FacilityLayout)
local DebugAccess = require(script.Parent.Parent.Util.DebugAccess)

local log = Logger.new("FacilityService")

type Plot = {
	Id: number,
	CFrame: CFrame,
	Model: Model,
	SignLabel: TextLabel,
	SpawnCFrame: CFrame,
}

local FacilityService = {
	Priority = 20, -- needs WorldService
}

local plotById: { [number]: Plot } = {}
local registry: FacilityRegistry.FacilityRegistry
local container: Folder

-- Called with (player, facilityId) when a player who was waiting gets a facility.
local assignedListeners: { (Player, number) -> () } = {}
-- Called with (facilityId, formerOwner) before a released facility is rebuilt.
local releasedListeners: { (number, Player) -> () } = {}
-- Called with (facilityId, model) after a facility is (re)built.
local builtListeners: { (number, Model) -> () } = {}

local function refreshOwnerDisplay(plot: Plot)
	local owner: Player? = registry:GetOwner(plot.Id)
	plot.Model:SetAttribute(Keys.Attributes.OwnerUserId, if owner then owner.UserId else 0)
	plot.Model:SetAttribute(Keys.Attributes.OwnerName, if owner then owner.Name else "")
	plot.SignLabel.Text = string.format("FACILITY %02d\n%s", plot.Id, if owner then owner.Name else "VACANT")
end

local function buildFacility(plot: Plot)
	local result = FacilityBuilder.build(plot.Id, plot.CFrame, container)
	plot.Model = result.Model
	plot.SignLabel = result.SignLabel
	plot.SpawnCFrame = result.SpawnCFrame
	refreshOwnerDisplay(plot)
	for _, listener in builtListeners do
		listener(plot.Id, plot.Model) -- synchronous: listeners must not yield
	end
end

local function checkInvariants()
	if not Config.DEBUG then
		return
	end
	for _, problem in registry:Check() do
		log:Error("Ownership invariant: " .. problem)
	end
end

-- Gives the player a facility if they have none. Never yields, so two joins
-- cannot both take the same plot. Returns the facility id, or nil if full.
local function assign(player: Player): number?
	if player.Parent ~= Players then
		return nil
	end
	local id, isNew = registry:Assign(player)
	if id == nil then
		if player:GetAttribute(Keys.Attributes.FacilityId) ~= 0 then
			player:SetAttribute(Keys.Attributes.FacilityId, 0)
			log:Warn(`No free facility for {player.Name}; they wait at headquarters`)
		end
		return nil
	end
	if isNew then
		refreshOwnerDisplay(plotById[id])
		player:SetAttribute(Keys.Attributes.FacilityId, id)
		log:Info(`Assigned facility {id} to {player.Name}`)
		checkInvariants()
	end
	return id
end

local function onPlayerRemoving(player: Player)
	local id = registry:Release(player)
	if id == nil then
		return
	end
	local plot = plotById[id]
	for _, listener in releasedListeners do
		local ok, err = pcall(listener, id, player)
		if not ok then
			log:Error(`Facility {id} release listener failed: {err}`)
		end
	end

	-- Rebuild from the layout: wipes anything that changed while it was owned.
	plot.Model:Destroy()
	buildFacility(plot)
	log:Info(`Released facility {id} from {player.Name}`)
	checkInvariants()

	-- Someone may have been waiting without a facility (server over capacity).
	for _, other in Players:GetPlayers() do
		if other ~= player and registry:GetId(other) == nil then
			local given = assign(other)
			if given then
				for _, listener in assignedListeners do
					task.spawn(listener, other, given)
				end
			end
			break
		end
	end
end

function FacilityService:Init(services: { [string]: any })
	local WorldService = services.WorldService
	assert(WorldService, "FacilityService needs WorldService")
	container = WorldService:GetFacilitiesFolder()

	local startTime = os.clock()
	local plots = WorldService:GetPlots()
	local ids = {}
	for _, def in plots do
		table.insert(ids, def.Id)
	end
	registry = FacilityRegistry.new(ids) -- errors on duplicate ids

	for _, def in plots do
		local plot = { Id = def.Id, CFrame = def.CFrame } :: any
		plotById[def.Id] = plot
		buildFacility(plot)
	end
	log:Info(string.format("Built %d facilities in %.0f ms", #plots, (os.clock() - startTime) * 1000))
end

function FacilityService:Start()
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		assign(player)
	end
end

-- Assigns a facility now if the player has none (idempotent). Returns its id or nil.
-- SpawnService calls this before the first spawn so players appear at their facility.
function FacilityService:EnsureAssigned(player: Player): number?
	return assign(player)
end

-- Studio testing aid (DataService "Reload"): releases the player's facility as if
-- they had left (it is rebuilt) and assigns them the lowest free one again, which is
-- how a returning player is reconstructed on a different plot. The plot they just
-- left is held back for the moment, so they always land on a different one.
function FacilityService:DebugReassign(player: Player): number?
	if not DebugAccess.enabled() then
		return nil
	end
	local placeholder = {}
	local old = registry:GetId(player)
	onPlayerRemoving(player)
	if old and registry:GetOwner(old) == nil then
		registry:Assign(placeholder) -- the lowest free plot is the one just freed
	end
	local id = assign(player)
	registry:Release(placeholder)
	if id then
		for _, listener in assignedListeners do
			task.spawn(listener, player, id)
		end
	end
	return id
end

-- Where `player` should spawn: their facility's spawn point, or nil (use HQ).
function FacilityService:GetSpawnCFrame(player: Player): CFrame?
	local id = registry:GetId(player)
	return if id then plotById[id].SpawnCFrame else nil
end

-- Register a callback for players who get a facility after waiting at HQ.
function FacilityService:OnLateAssignment(callback: (Player, number) -> ())
	table.insert(assignedListeners, callback)
end

-- Register a callback for (facilityId, formerOwner), run before the facility is rebuilt.
function FacilityService:OnReleased(callback: (number, Player) -> ())
	table.insert(releasedListeners, callback)
end

-- Register a callback for (facilityId, model) whenever a facility is built or rebuilt.
-- It is also called right away for every facility that already exists. Must not yield.
function FacilityService:OnBuilt(callback: (number, Model) -> ())
	table.insert(builtListeners, callback)
	for id, plot in plotById do
		if plot.Model then
			callback(id, plot.Model)
		end
	end
end

-- Every facility id, ascending.
function FacilityService:GetFacilityIds(): { number }
	local ids = {}
	for id in plotById do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

-- Plot centre (ground level, -Z facing the avenue) of facility `id`, or nil.
function FacilityService:GetPlotCFrame(id: number): CFrame?
	local plot = plotById[id]
	return if plot then plot.CFrame else nil
end

-- Spawn point of facility `id` (whether or not it is owned), or nil.
function FacilityService:GetFacilitySpawn(id: number): CFrame?
	local plot = plotById[id]
	return if plot then plot.SpawnCFrame else nil
end

-- The facility id assigned to `player`, or nil.
function FacilityService:GetFacilityId(player: Player): number?
	return registry:GetId(player)
end

-- The player who owns facility `id`, or nil.
function FacilityService:GetOwner(id: number): Player?
	return registry:GetOwner(id)
end

-- The facility model for `id`, or nil.
function FacilityService:GetFacilityModel(id: number): Model?
	local plot = plotById[id]
	return if plot then plot.Model else nil
end

-- A security door slot in facility `id` (see FacilityLayout SecurityDoor), or nil.
-- Doors are open placeholders for now; a future owner-only lock must change them
-- here on the server after AuthorizeModification.
function FacilityService:GetSecurityDoor(id: number, doorId: string): BasePart?
	local model = self:GetFacilityModel(id)
	local folder = model and model:FindFirstChild("SecurityDoors")
	local door = folder and folder:FindFirstChild(doorId)
	return if door and door:IsA("BasePart") then door else nil
end

-- Gatekeeper for any future change to a facility (equipment, upgrades, door locks...).
-- `facilityId` may come from a client, so it is type-checked here as well.
-- Returns false and a reason when `player` may not modify that facility.
-- Phase 7E: true while the player stands on the plot of the facility they own
-- (the same rule as the shop terminal's "at your facility").
function FacilityService:IsAtOwnFacility(player: Player): boolean
	local id = FacilityService:GetFacilityId(player)
	if id == nil or FacilityService:GetOwner(id) ~= player then
		return false
	end
	local plotCF = FacilityService:GetPlotCFrame(id)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if plotCF == nil or root == nil or not root:IsA("BasePart") then
		return false
	end
	local p = plotCF:PointToObjectSpace(root.Position)
	local half = FacilityLayout.PlotSize.X / 2 + 2
	return math.abs(p.X) <= half and math.abs(p.Z) <= half
end

function FacilityService:AuthorizeModification(player: Player, facilityId: any): (boolean, string?)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent ~= Players then
		return false, "player is not in the game"
	end
	if typeof(facilityId) ~= "number" or facilityId % 1 ~= 0 or not registry:Has(facilityId) then
		return false, "unknown facility"
	end
	if not registry:IsOwner(player, facilityId) then
		return false, "not the owner"
	end
	return true
end

return FacilityService
