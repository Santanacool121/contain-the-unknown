--!strict
-- Saved player data (Phase 6). Server-authoritative: profiles are built only from
-- server state (pure managers), never from anything a client sends.
--
-- Lifecycle of one player:
--   join      ProfileStatus "Loading" -> ProfileStore:Load (session lock, retries)
--             -> ProfileSections.applyAccount (balance, upgrades, research, inventory)
--             -> EconomyService:ApplyEffects (scanner, capacity, chambers C/D)
--             -> ContainmentService:RestoreChambers (if they have a facility now;
--                otherwise when one is assigned later) -> TutorialService -> "Loaded"
--   playing   autosave every DataConfig.AutosaveInterval seconds (lock refreshed)
--   leave     Capture() once, before any service forgets the player (services call
--             it first in their own leave handlers), then Save with lock release
--   shutdown  BindToClose saves every loaded profile (bounded by ShutdownTimeout)
--
-- Failure rules:
--   * A profile that cannot be loaded (DataStore down, locked by another server,
--     unreadable, newer version) is never replaced by a fresh one. The player sees
--     an error with Retry / Leave; nothing is opened, captured or saved for them.
--   * A save only writes while this session holds the lock; if another session has
--     taken over, the stale server stops saving and the player is disconnected.
--   * Studio uses the development store. If Studio has no DataStore access (an
--     unpublished place), an in-memory store is used for that test session.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local Server = script.Parent.Parent
local DataConfig = require(Server.Data.DataConfig)
local StoreChoice = require(Server.Data.StoreChoice)
local MemoryStore = require(Server.Data.MemoryStore)
local ProfileSchema = require(Server.Data.ProfileSchema)
local ProfileSections = require(Server.Data.ProfileSections)
local ProfileStore = require(Server.Data.ProfileStore)
local PrioritySave = require(Server.Data.PrioritySave)
local DebugAccess = require(Server.Util.DebugAccess)

local log = Logger.new("DataService")

local DataService = {
	Priority = 90, -- after every gameplay service: it drives their join/leave data
}

type Profile = {
	Player: Player,
	UserId: number, -- key used for the profile (the player's UserId, or a debug override)
	Session: string,
	Status: "Loading" | "Loaded" | "Failed",
	Data: { [string]: any }?, -- last loaded or exported profile
	Final: { [string]: any }?, -- snapshot taken when the player started leaving
	PendingChambers: { [string]: any }?, -- saved chambers waiting for a facility
	Leaving: boolean,
	Released: boolean,
	Attempt: number,
	Saving: boolean?, -- a save of this profile is in flight (saves never overlap)
}

local NetService: any
local FacilityService: any
local EconomyService: any
local ResearchService: any
local CaptureService: any
local ContainmentService: any
local TutorialService: any
local SpawnService: any

local store: ProfileStore.ProfileStore
local storeName = "?"
local usingMemory = false
local profiles: { [Player]: Profile } = {}
local releasing: { [number]: boolean } = {} -- userId -> a leave save is in flight
local loadedListeners: { (Player, { [string]: any }) -> () } = {}
local closing = false
local early = PrioritySave.new(DataConfig.PrioritySave)

local MESSAGES = {
	Loading = "Loading your facility records...",
	Locked = "Your data is still being saved by another server. Try again in a moment.",
	Corrupt = "Your saved data could not be read. It has not been changed. Please contact support.",
	NewerVersion = "Your data was saved by a newer version of the game. Please rejoin a newer server.",
	Failed = "The data service is not responding. Your progress is safe; try again shortly.",
}

---------------------------------------------------------------------------
-- Store selection
---------------------------------------------------------------------------

local function chooseStore(): (any, string, boolean)
	local name =
		StoreChoice.name(RunService:IsStudio(), game.PlaceId, DataConfig.StoreNames, DataConfig.ProductionPlaceIds)
	local ok, result = pcall(function()
		local ds = DataStoreService:GetDataStore(name)
		ds:GetAsync("__probe") -- fails fast when the place has no DataStore access
		return ds
	end)
	if ok then
		return result, name, false
	end
	if RunService:IsStudio() then
		log:Warn(`DataStore unavailable in Studio ({result}); using an in-memory store for this session`)
		return MemoryStore.new(), name .. " (memory)", true
	end
	-- A live server keeps the real store: requests retry and loads fail safely.
	log:Error(`DataStore probe failed: {result}`)
	return DataStoreService:GetDataStore(name), name, false
end

local function budget(): number
	if usingMemory then
		return 100
	end
	return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function parts(): ProfileSections.Parts
	return {
		Ledger = EconomyService:GetLedger(),
		Upgrades = EconomyService:GetUpgrades(),
		Progression = ResearchService:GetProgression(),
		Inventory = CaptureService:GetInventoryStore(),
		Containment = ContainmentService:GetManager(),
	}
end

local function sendStatus(profile: Profile, status: string, message: string?)
	local player = profile.Player
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("ProfileStatus", status)
	local data = profile.Data
	NetService:FireClient("ProfileStatus", player, status, {
		Message = message or "",
		Settings = if status == "Loaded" and data then data.Settings else nil,
	})
end

local function ownFacility(player: Player): number?
	local id = FacilityService:GetFacilityId(player)
	if id and FacilityService:GetOwner(id) == player then
		return id
	end
	return nil
end

-- Restores saved chambers once the player holds a facility (and its upgrades are applied).
local function restoreChambers(profile: Profile)
	local pending = profile.PendingChambers
	local id = ownFacility(profile.Player)
	if pending == nil or next(pending) == nil or id == nil then
		return
	end
	local result = ContainmentService:RestoreChambers(id, pending)
	profile.PendingChambers = if next(result.Kept) then result.Kept else nil
	for _, problem in result.Dropped do
		log:Warn(`{profile.Player.Name}: saved chamber not restored ({problem})`)
	end
	if #result.Restored > 0 then
		log:Info(
			`{profile.Player.Name}: restored chambers {table.concat(result.Restored, ",")} at facility {id}`
				.. (
					if #result.Recovered > 0
						then ` (recovered from breach: {table.concat(result.Recovered, ",")})`
						else ""
				)
		)
	end
	if #result.Recovered > 0 then
		NetService:FireClient("ContainmentAlert", profile.Player, "Recovered", {
			Slots = result.Recovered,
			Text = "Breach recovered while you were away: stability reduced, maintenance required",
		})
	end
end

local function apply(profile: Profile, data: { [string]: any })
	local player = profile.Player
	local p = parts()
	local restored = ProfileSections.applyAccount(p, player, data, os.clock())
	if restored < #data.Inventory.Items then
		log:Warn(`{player.Name}: {#data.Inventory.Items - restored} inventory item(s) already held on this server`)
	end
	profile.PendingChambers = data.Chambers
	EconomyService:ApplyEffects(player) -- scanner tier, capacity, chambers C/D
	restoreChambers(profile)
	CaptureService:SendInventory(player)
	EconomyService:MarkDirty(player)
	for _, listener in loadedListeners do
		task.spawn(listener, player, data)
	end
end

---------------------------------------------------------------------------
-- Load
---------------------------------------------------------------------------

local function load(profile: Profile)
	local player = profile.Player
	profile.Attempt += 1
	local attempt = profile.Attempt
	profile.Status = "Loading"
	sendStatus(profile, "Loading", MESSAGES.Loading)

	-- Rejoining the same server: wait for the previous visit's save to finish.
	local waited = 0
	while releasing[profile.UserId] and waited < DataConfig.ShutdownTimeout do
		task.wait(0.5)
		waited += 0.5
	end

	local data, status, fixes = store:Load(profile.UserId, profile.Session)
	if profiles[player] ~= profile or profile.Attempt ~= attempt or player.Parent ~= Players then
		-- Left while loading: if the lock was taken, give it back unchanged.
		if data then
			store:Save(profile.UserId, profile.Session, data, true)
		end
		return
	end
	if data == nil then
		profile.Status = "Failed"
		log:Warn(`{player.Name} ({profile.UserId}): profile load failed: {status}`)
		sendStatus(profile, "Failed", MESSAGES[status] or MESSAGES.Failed)
		return
	end
	if fixes and #fixes > 0 then
		log:Warn(`{player.Name}: profile repaired: {table.concat(fixes, "; ")}`)
	end
	profile.Data = data
	local ok, err = pcall(apply, profile, data)
	if not ok then
		-- Never leave a half-applied profile running: give the lock back untouched.
		log:Error(`{player.Name}: applying profile failed: {err}`)
		profile.Status = "Failed"
		profile.Data = nil
		store:Save(profile.UserId, profile.Session, data, true)
		sendStatus(profile, "Failed", MESSAGES.Failed)
		return
	end
	profile.Status = "Loaded"
	log:Info(
		`{player.Name}: profile {status} from {storeName} (save #{data.SaveCount}, {data.Economy.Balance} CR, {#data.Inventory.Items} item(s))`
	)
	sendStatus(profile, "Loaded")
end

---------------------------------------------------------------------------
-- Capture and save
---------------------------------------------------------------------------

-- Current state as a profile table (nil if the profile is not loaded).
local function snapshot(profile: Profile, facilityId: number?): { [string]: any }?
	local base = profile.Data
	if profile.Status ~= "Loaded" or base == nil then
		return nil
	end
	local id = facilityId or ownFacility(profile.Player)
	return ProfileSections.export(parts(), profile.Player, base, id, profile.PendingChambers)
end

local function save(profile: Profile, release: boolean): boolean
	-- One save per profile at a time, so an older snapshot never lands after a newer
	-- one (a release waits for an autosave or early save in flight).
	local waited = os.clock()
	while profile.Saving and os.clock() - waited < DataConfig.ShutdownTimeout do
		task.wait(0.1)
	end
	local data = if release then profile.Final else snapshot(profile)
	if data == nil then
		return false
	end
	profile.Saving = true
	local okCall, okSave, saveStatus = pcall(store.Save, store, profile.UserId, profile.Session, data, release)
	profile.Saving = false
	if not okCall then
		error(okSave)
	end
	local ok, status = okSave, saveStatus
	if ok then
		early:Saved(profile.Player)
	end
	if ok then
		-- profile.Data stays the live table (Tutorial / Settings are edited in place).
		profile.Data.SaveCount = (profile.Data.SaveCount or 0) + 1
		log:Debug(`{profile.Player.Name}: saved ({if release then "released" else "autosave"})`)
	elseif status == "LockLost" then
		profile.Status = "Failed"
		log:Warn(`{profile.Player.Name}: another server owns this profile now; disconnecting this session`)
		if profile.Player.Parent == Players then
			profile.Player:Kick("Your data was loaded on another server. Please rejoin.")
		end
	else
		log:Error(`{profile.Player.Name}: save failed after retries ({status})`)
	end
	return ok
end

local function releaseProfile(profile: Profile)
	if profile.Released then
		return
	end
	profile.Released = true
	if profile.Status ~= "Loaded" or profile.Final == nil then
		return -- never loaded: nothing of ours to write
	end
	releasing[profile.UserId] = true
	local ok = pcall(save, profile, true)
	releasing[profile.UserId] = nil
	if not ok then
		log:Error(`{profile.Player.Name}: final save errored`)
	end
end

---------------------------------------------------------------------------
-- Player events
---------------------------------------------------------------------------

local function newSession(): string
	return `{if game.JobId ~= "" then game.JobId else "studio"}:{HttpService:GenerateGUID(false)}`
end

local function onPlayerAdded(player: Player, userId: number?)
	if profiles[player] or closing then
		return
	end
	local profile: Profile = {
		Player = player,
		UserId = userId or player.UserId,
		Session = newSession(),
		Status = "Loading",
		Data = nil,
		Final = nil,
		PendingChambers = nil,
		Leaving = false,
		Released = false,
		Attempt = 0,
	}
	profiles[player] = profile
	task.spawn(load, profile)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile == nil then
		return
	end
	DataService:Capture(player)
	releaseProfile(profile)
	early:Forget(player)
	profiles[player] = nil
end

local function autosave()
	while true do
		task.wait(DataConfig.AutosaveInterval)
		for player, profile in profiles do
			if profile.Status == "Loaded" and not profile.Leaving and not closing then
				local ok, err = pcall(save, profile, false)
				if not ok then
					log:Error(`Autosave for {player.Name} errored: {err}`)
				end
				task.wait(DataConfig.AutosaveSpread)
			end
		end
	end
end

-- Phase 7F: serves early-save requests (DataService:RequestSave) within budget.
local function earlySaves()
	while true do
		task.wait(1)
		if closing then
			continue
		end
		for _, player in early:Due(os.clock(), budget()) do
			local profile = profiles[player]
			if profile == nil or profile.Status ~= "Loaded" or profile.Leaving then
				early:Forget(player) -- the leave save covers it
			elseif profile.Saving then
				early:Request(player, os.clock()) -- try again after the save in flight
			else
				task.spawn(function()
					local ok, result = pcall(save, profile, false)
					if ok and result then
						log:Info(`{player.Name}: early save done`)
					else
						log:Warn(`{player.Name}: early save failed; retrying (the autosave also covers it)`)
						if profile.Status == "Loaded" and not profile.Leaving then
							early:Request(player, os.clock())
						end
					end
				end)
			end
		end
	end
end

local function onClose()
	closing = true
	local pending = 0
	for player, profile in profiles do
		pending += 1
		task.spawn(function()
			DataService:Capture(player)
			releaseProfile(profile)
			pending -= 1
		end)
	end
	local started = os.clock()
	while pending > 0 and os.clock() - started < DataConfig.ShutdownTimeout do
		task.wait(0.25)
	end
	if pending > 0 then
		log:Error(`Shutdown: {pending} profile(s) were still saving when time ran out`)
	end
end

---------------------------------------------------------------------------
-- Client requests
---------------------------------------------------------------------------

local function onRetry(player: Player)
	local profile = profiles[player]
	if profile and profile.Status == "Failed" and not profile.Leaving then
		task.spawn(load, profile)
	end
end

local SETTING_KEYS = {}
for key in ProfileSchema.SettingsSpec do
	table.insert(SETTING_KEYS, key)
end

local function anyValue(value: any): (boolean, string?)
	local t = typeof(value)
	if t == "boolean" or (t == "number" and value == value and math.abs(value) < 100) then
		return true
	end
	return false, "expected a boolean or small number"
end

local function onUpdateSetting(player: Player, key: string, value: any)
	local profile = profiles[player]
	local data = profile and profile.Data
	if profile == nil or profile.Status ~= "Loaded" or data == nil then
		return
	end
	local clean = ProfileSchema.cleanSetting(key, value)
	if clean == nil then
		return
	end
	data.Settings[key] = clean
	sendStatus(profile, "Loaded")
end

---------------------------------------------------------------------------
-- Studio-only debug hook: ServerStorage.CTU_DataDebug:Invoke(command, playerName, arg)
--   "State"            profile status, store, save count
--   "Save"             autosave now
--   "Peek"             the stored record for the player (summary)
--   "Reload" [userId]  simulate leave + rejoin for this player: save and release,
--                      forget them in every service, give them a facility again
--                      (released plot is rebuilt; lowest free plot is assigned) and
--                      load the profile of `userId` (default: their own)
---------------------------------------------------------------------------

local function summary(data: any): string
	if typeof(data) ~= "table" then
		return tostring(data)
	end
	local chambers = {}
	for slot, c in data.Chambers or {} do
		table.insert(chambers, `{slot}={c.AnomalyId}/{c.State}/{c.Stability}`)
	end
	table.sort(chambers)
	local economy = data.Economy or {}
	return `v{data.Version} saves={data.SaveCount} cr={economy.Balance} earned={economy.Earned} owned={table.concat(
		economy.Owned or {},
		","
	)} items={#((data.Inventory or {}).Items or {})} cap={(data.Inventory or {}).Capacity} chambers={table.concat(
		chambers,
		" "
	)} xp={(data.Research or {}).Xp} tutorial={HttpService:JSONEncode(data.Tutorial)} lock={if data.Lock
		then "held"
		else "free"}`
end

local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_DataDebug"
	hook.OnInvoke = function(command: string, name: string, arg: any)
		local player = Players:FindFirstChild(name)
		if player == nil or not player:IsA("Player") then
			if command == "PeekId" and typeof(arg) == "number" and usingMemory then
				return summary((store.Deps.Store :: any):Peek(store:keyOf(arg)))
			end
			return "bad player"
		end
		local profile = profiles[player]
		if command == "State" then
			return if profile
				then `status={profile.Status} key={profile.UserId} store={storeName} facility={ownFacility(player)} {summary(
					profile.Data
				)}`
				else "no profile"
		elseif command == "Save" then
			return if profile then tostring(save(profile, false)) else "no profile"
		elseif command == "Peek" then
			if not usingMemory or profile == nil then
				return "peek needs the in-memory store"
			end
			return summary((store.Deps.Store :: any):Peek(store:keyOf(profile.UserId)))
		elseif command == "Reload" then
			if profile == nil then
				return "no profile"
			end
			local before = ownFacility(player)
			profile.Leaving = true
			DataService:Capture(player)
			releaseProfile(profile)
			profiles[player] = nil
			EconomyService:ForgetPlayer(player)
			ResearchService:ForgetPlayer(player)
			if TutorialService then
				TutorialService:ForgetPlayer(player)
			end
			FacilityService:DebugReassign(player) -- releases (containment cleared) and assigns again
			CaptureService:ForgetPlayer(player)
			onPlayerAdded(player, if typeof(arg) == "number" then arg else nil)
			local deadline = os.clock() + 30
			while profiles[player] and profiles[player].Status == "Loading" and os.clock() < deadline do
				task.wait(0.2)
			end
			if SpawnService then
				SpawnService:Respawn(player)
			else
				player:LoadCharacter()
			end
			local now = profiles[player]
			return `facility {before} -> {ownFacility(player)}; status={if now then now.Status else "none"}`
		end
		return "unknown command"
	end
	hook.Parent = ServerStorage
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function DataService:Init(services: { [string]: any })
	NetService = services.NetService
	FacilityService = services.FacilityService
	EconomyService = services.EconomyService
	ResearchService = services.ResearchService
	CaptureService = services.CaptureService
	ContainmentService = services.ContainmentService
	TutorialService = services.TutorialService
	SpawnService = services.SpawnService
	assert(
		NetService and FacilityService and EconomyService and ResearchService and CaptureService and ContainmentService,
		"DataService needs the Net, Facility, Economy, Research, Capture and Containment services"
	)
	NetService:Connect("ProfileRetry", Validate.NoArgs, onRetry)
	NetService:Connect("UpdateSetting", Validate.Args(Validate.OneOf(SETTING_KEYS), anyValue), onUpdateSetting)
end

function DataService:Start()
	local ds
	ds, storeName, usingMemory = chooseStore()
	store = ProfileStore.new({
		Store = ds,
		Now = os.time,
		Sleep = function(seconds: number)
			task.wait(seconds)
		end,
		Budget = budget,
		Log = function(level: string, message: string)
			if level == "Warn" then
				log:Warn(message)
			else
				log:Info(message)
			end
		end,
		Catalog = ProfileSchema.catalog(),
	})
	log:Info(`Using profile store {storeName}`)
	createDebugHook()

	Players.PlayerAdded:Connect(function(player: Player)
		onPlayerAdded(player)
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- A player who waited at HQ gets a facility: rebuild their chambers there.
	FacilityService:OnLateAssignment(function(player: Player)
		local profile = profiles[player]
		if profile and profile.Status == "Loaded" then
			EconomyService:ApplyEffects(player)
			restoreChambers(profile)
		end
	end)
	game:BindToClose(onClose)
	task.spawn(autosave)
	task.spawn(earlySaves)
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------

-- True once the player's profile is loaded and applied. Until then nothing may be
-- captured, bought or saved for them.
function DataService:IsLoaded(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and profile.Status == "Loaded" and not profile.Leaving
end

-- Takes the leave snapshot. Every service calls this before it forgets the player,
-- so the snapshot always sees complete state, whichever leave handler runs first.
-- `facilityId` is passed by the facility release (the registry has already let go).
function DataService:Capture(player: Player, facilityId: number?)
	local profile = profiles[player]
	if profile == nil or profile.Final then
		return
	end
	profile.Leaving = true
	if profile.Status ~= "Loaded" then
		return
	end
	local ok, result = pcall(snapshot, profile, facilityId)
	if ok then
		profile.Final = result
	else
		log:Error(`{player.Name}: leave snapshot failed: {result}`)
	end
end

-- Phase 7F: asks for an early save of the player's profile after an irreversible
-- action (Transfer to the Archive), a few seconds later and within the DataStore
-- budget (Data/PrioritySave). Returns false when there is nothing to save.
function DataService:RequestSave(player: Player, reason: string): boolean
	local profile = profiles[player]
	if profile == nil or profile.Status ~= "Loaded" or profile.Leaving or closing then
		return false
	end
	early:Request(player, os.clock())
	log:Debug(`{player.Name}: early save requested ({reason})`)
	return true
end

-- The loaded profile's tutorial / settings tables (mutable, saved with the profile).
function DataService:GetSection(player: Player, section: "Tutorial" | "Settings"): { [string]: any }?
	local profile = profiles[player]
	local data = profile and profile.Data
	if profile == nil or profile.Status ~= "Loaded" or data == nil then
		return nil
	end
	return data[section]
end

-- Called with (player, profile) after a profile has been loaded and applied.
function DataService:OnLoaded(listener: (Player, { [string]: any }) -> ())
	table.insert(loadedListeners, listener)
end

return DataService
