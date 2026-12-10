--!strict
-- The saved player profile: version, defaults, migrations and reconciliation.
-- Pure (no engine calls), unit-tested.
--
-- Profile (Version 1):
--   Version     schema version (number)
--   Lock        { Session, Time } while a server session owns it (ProfileStore)
--   SavedAt     os.time() of the last save;  SaveCount  number of saves
--   Economy     { Balance, Earned (lifetime), Spent, Once = { reward ids }, Owned = { upgrade ids } }
--   Research    { Xp, Discovered = { anomaly ids }, Contained = { anomaly keys },
--                 Contracts = { [id] = { Progress, Done, Counted = { uids } } },
--                 ResearchCarry, Helped = { uids },
--                 Stats = { [anomaly id] = { Encounters, Captures, Contained, Archived, FirstSeen } } }
--               Archived (Phase 7E) is optional too: missing means 0.
--               Stats was added in Phase 7A as an optional field: older Version 1
--               profiles simply have none (reconcile fills it in), so no version bump
--               or migration is needed and saved anomaly ids are unchanged.
--   Inventory   { Capacity, Items = { { Uid, AnomalyId, CapturedAt } } }
--   Chambers    { [slot] = { Uid, AnomalyId, State = "Contained" | "Breached", Stability, NeedActive } }
--   Tutorial    { Done, Skipped, Step }
--   Settings    { ReduceMotion, ShowHints, HudScale }
--
-- No plot or facility id is stored: a returning player gets any free plot and their
-- facility is rebuilt from Economy.Owned and Chambers.
--
-- reconcile() is defensive: wrong types become defaults, unknown ids are dropped,
-- numbers are clamped, duplicate anomaly uids are removed (a uid may exist once in
-- the whole profile), and completed contracts always carry their reward id so they
-- can never pay twice.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Equipment = require(Shared.Equipment)
local DataConfig = require(script.Parent.DataConfig)

local ProfileSchema = {}

ProfileSchema.Version = 1
ProfileSchema.Slots = table.freeze({ "A", "B", "C", "D", "E", "F" }) -- E, F: Phase 7E

ProfileSchema.SettingsSpec = table.freeze({
	ReduceMotion = { Type = "boolean", Default = false },
	ShowHints = { Type = "boolean", Default = true },
	HudScale = { Type = "number", Default = 1, Min = 0.8, Max = 1.3 },
})

ProfileSchema.TutorialSteps = 10

export type Catalog = {
	AnomalyIds: { [string]: string }, -- id -> Key
	AnomalyKeys: { [string]: boolean },
	UpgradeIds: { [string]: any },
	Contracts: { [string]: any },
	DefaultCapacity: number,
	MaxCapacity: number,
}

-- Valid ids and limits, from the shared game data.
function ProfileSchema.catalog(): Catalog
	local anomalyIds, anomalyKeys = {}, {}
	for _, def in AnomalyDefinitions.List do
		anomalyIds[def.Id] = def.Key
		anomalyKeys[def.Key] = true
	end
	local upgrades, maxCapacity = {}, Equipment.Inventory.Capacity
	for _, upgrade in EconomyConfig.Upgrades do
		upgrades[upgrade.Id] = upgrade
		if upgrade.Capacity then
			maxCapacity = math.max(maxCapacity, upgrade.Capacity)
		end
	end
	local contracts = {}
	for _, contract in EconomyConfig.Contracts do
		contracts[contract.Id] = contract
	end
	return {
		AnomalyIds = anomalyIds,
		AnomalyKeys = anomalyKeys,
		UpgradeIds = upgrades,
		Contracts = contracts,
		DefaultCapacity = Equipment.Inventory.Capacity,
		MaxCapacity = maxCapacity,
	}
end

function ProfileSchema.default(): { [string]: any }
	local settings = {}
	for key, spec in ProfileSchema.SettingsSpec do
		settings[key] = spec.Default
	end
	return {
		Version = ProfileSchema.Version,
		SavedAt = 0,
		SaveCount = 0,
		Economy = {
			Balance = EconomyConfig.StartingBalance,
			Earned = 0,
			Spent = 0,
			Once = {},
			Owned = {},
		},
		Research = {
			Xp = 0,
			Discovered = {},
			Contained = {},
			Contracts = {},
			ResearchCarry = 0,
			Helped = {},
			Stats = {},
		},
		Inventory = { Capacity = Equipment.Inventory.Capacity, Items = {} },
		Chambers = {},
		Tutorial = { Done = false, Skipped = false, Step = 1 },
		Settings = settings,
	}
end

---------------------------------------------------------------------------
-- Migrations: Migrations[n] turns a version n-1 profile into version n.
-- Version 0 is a profile without a Version field (pre-release test data that
-- stored the balance at the top level).
---------------------------------------------------------------------------

ProfileSchema.Migrations = {
	[1] = function(old: { [string]: any }): { [string]: any }
		local data = ProfileSchema.default()
		if typeof(old.Balance) == "number" then
			data.Economy.Balance = old.Balance
		end
		if typeof(old.Owned) == "table" then
			data.Economy.Owned = old.Owned
		end
		data.Version = 1
		return data
	end,
}

-- Brings `data` up to `target` (default: the current version).
-- Returns (data, nil) or (nil, reason): "Corrupt", "NewerVersion", "MissingMigration".
function ProfileSchema.migrate(
	data: any,
	migrations: { [number]: (any) -> any }?,
	target: number?
): ({ [string]: any }?, string?)
	if typeof(data) ~= "table" then
		return nil, "Corrupt"
	end
	local steps = migrations or ProfileSchema.Migrations
	local goal = target or ProfileSchema.Version
	local version = data.Version
	if version == nil then
		version = 0
	end
	if typeof(version) ~= "number" or version % 1 ~= 0 or version < 0 then
		return nil, "Corrupt"
	end
	if version > goal then
		return nil, "NewerVersion" -- written by a newer server; never downgrade it
	end
	local current = data
	while version < goal do
		local step = steps[version + 1]
		if step == nil then
			return nil, "MissingMigration"
		end
		local ok, result = pcall(step, current)
		if not ok or typeof(result) ~= "table" then
			return nil, "Corrupt"
		end
		current = result
		version += 1
		current.Version = version
	end
	return current
end

---------------------------------------------------------------------------
-- Reconciliation
---------------------------------------------------------------------------

local function int(value: any, default: number, min: number, max: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return default
	end
	return math.clamp(math.floor(value), min, max)
end

local function num(value: any, default: number, min: number, max: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return default
	end
	return math.clamp(value, min, max)
end

local function bool(value: any, default: boolean): boolean
	if typeof(value) == "boolean" then
		return value
	end
	return default
end

local function list(value: any): { any }
	return if typeof(value) == "table" then value else {}
end

-- Unique strings from `value` (an array), optionally only those `allowed` accepts.
local function stringSet(value: any, allowed: ((string) -> boolean)?, limit: number?): { string }
	local out, seen = {}, {}
	for _, s in list(value) do
		if typeof(s) == "string" and #s <= 64 and not seen[s] and (allowed == nil or allowed(s)) then
			seen[s] = true
			table.insert(out, s)
			if limit and #out >= limit then
				break
			end
		end
	end
	table.sort(out)
	return out
end

local function validUid(uid: any): boolean
	return typeof(uid) == "string" and #uid >= 1 and #uid <= 32
end

export type Report = { string } -- what reconcile() changed (for the server log)

-- Returns a clean profile built from `data` (already migrated) and a list of fixes.
function ProfileSchema.reconcile(data: { [string]: any }, catalog: Catalog): ({ [string]: any }, Report)
	local fixes: Report = {}
	local out = ProfileSchema.default()
	out.SavedAt = int(data.SavedAt, 0, 0, 2 ^ 40)
	out.SaveCount = int(data.SaveCount, 0, 0, 2 ^ 40)
	if
		typeof(data.Lock) == "table"
		and typeof(data.Lock.Session) == "string"
		and typeof(data.Lock.Time) == "number"
	then
		out.Lock = { Session = data.Lock.Session, Time = data.Lock.Time }
	end

	-- Economy
	local economy = if typeof(data.Economy) == "table" then data.Economy else {}
	if typeof(data.Economy) ~= "table" then
		table.insert(fixes, "Economy missing")
	end
	out.Economy.Balance = int(economy.Balance, out.Economy.Balance, 0, DataConfig.MaxBalance)
	if economy.Balance ~= nil and out.Economy.Balance ~= economy.Balance then
		table.insert(fixes, "Balance clamped")
	end
	out.Economy.Earned = int(economy.Earned, 0, 0, DataConfig.MaxBalance)
	out.Economy.Spent = int(economy.Spent, 0, 0, DataConfig.MaxBalance)
	out.Economy.Once = stringSet(economy.Once)
	out.Economy.Owned = stringSet(economy.Owned, function(id)
		return catalog.UpgradeIds[id] ~= nil
	end)
	-- An upgrade whose prerequisite is missing is kept (it was paid for) but logged.
	for _, id in out.Economy.Owned do
		local req = catalog.UpgradeIds[id].Requires
		if req and not table.find(out.Economy.Owned, req) then
			table.insert(fixes, `{id} owned without {req}`)
		end
	end

	-- Research
	local research = if typeof(data.Research) == "table" then data.Research else {}
	out.Research.Xp = int(research.Xp, 0, 0, DataConfig.MaxXp)
	out.Research.ResearchCarry = num(research.ResearchCarry, 0, 0, 1e6)
	out.Research.Discovered = stringSet(research.Discovered, function(id)
		return catalog.AnomalyIds[id] ~= nil
	end)
	out.Research.Contained = stringSet(research.Contained, function(key)
		return catalog.AnomalyKeys[key] == true
	end)
	out.Research.Helped = stringSet(research.Helped, validUid, DataConfig.MaxHelped)
	local stats = if typeof(research.Stats) == "table" then research.Stats else {}
	for id, stat in stats do
		if typeof(id) ~= "string" or catalog.AnomalyIds[id] == nil or typeof(stat) ~= "table" then
			table.insert(fixes, "stats: unknown species dropped")
			continue
		end
		out.Research.Stats[id] = {
			Encounters = int(stat.Encounters, 0, 0, 1e6),
			Captures = int(stat.Captures, 0, 0, 1e6),
			Contained = int(stat.Contained, 0, 0, 1e6),
			Archived = int(stat.Archived, 0, 0, 1e6), -- Phase 7E (optional, defaults to 0)
			FirstSeen = int(stat.FirstSeen, 0, 0, 2 ^ 40),
		}
	end
	local contracts = if typeof(research.Contracts) == "table" then research.Contracts else {}
	for id, contract in catalog.Contracts do
		local saved = contracts[id]
		if typeof(saved) ~= "table" then
			continue
		end
		local state = {
			Progress = int(saved.Progress, 0, 0, contract.Target),
			Done = bool(saved.Done, false),
			Counted = stringSet(saved.Counted, validUid, 64),
		}
		if state.Progress >= contract.Target then
			state.Done = true
		end
		if state.Done then
			state.Progress = contract.Target
			-- A completed contract has been paid: keep its reward id so it never pays again.
			local once = "Contract:" .. id
			if not table.find(out.Economy.Once, once) then
				table.insert(out.Economy.Once, once)
				table.sort(out.Economy.Once)
				table.insert(fixes, `restored reward id {once}`)
			end
		end
		out.Research.Contracts[id] = state
	end

	-- Anomalies: chambers first, then the inventory; a uid exists only once.
	local seen: { [string]: boolean } = {}
	local chambers = if typeof(data.Chambers) == "table" then data.Chambers else {}
	for _, slot in ProfileSchema.Slots do
		local c = chambers[slot]
		if typeof(c) ~= "table" then
			continue
		end
		if not validUid(c.Uid) or catalog.AnomalyIds[c.AnomalyId] == nil then
			table.insert(fixes, `chamber {slot}: invalid anomaly dropped`)
			continue
		end
		if seen[c.Uid] then
			table.insert(fixes, `chamber {slot}: duplicate {c.Uid} dropped`)
			continue
		end
		seen[c.Uid] = true
		out.Chambers[slot] = {
			Uid = c.Uid,
			AnomalyId = c.AnomalyId,
			State = if c.State == "Breached" then "Breached" else "Contained",
			Stability = num(c.Stability, 50, 0, 100),
			NeedActive = bool(c.NeedActive, false),
		}
	end

	local inventory = if typeof(data.Inventory) == "table" then data.Inventory else {}
	for _, item in list(inventory.Items) do
		if typeof(item) ~= "table" or not validUid(item.Uid) or catalog.AnomalyIds[item.AnomalyId] == nil then
			table.insert(fixes, "inventory: invalid item dropped")
			continue
		end
		if seen[item.Uid] then
			table.insert(fixes, `inventory: duplicate {item.Uid} dropped`)
			continue
		end
		if #out.Inventory.Items >= DataConfig.MaxItems then
			table.insert(fixes, "inventory: too many items")
			break
		end
		seen[item.Uid] = true
		table.insert(out.Inventory.Items, {
			Uid = item.Uid,
			AnomalyId = item.AnomalyId,
			CapturedAt = int(item.CapturedAt, 0, 0, 2 ^ 40),
		})
	end
	out.Inventory.Capacity =
		int(inventory.Capacity, catalog.DefaultCapacity, catalog.DefaultCapacity, catalog.MaxCapacity)

	-- Tutorial and settings
	local tutorial = if typeof(data.Tutorial) == "table" then data.Tutorial else {}
	out.Tutorial.Done = bool(tutorial.Done, false)
	out.Tutorial.Skipped = bool(tutorial.Skipped, false)
	out.Tutorial.Step = int(tutorial.Step, 1, 1, ProfileSchema.TutorialSteps + 1)
	local settings = if typeof(data.Settings) == "table" then data.Settings else {}
	for key, spec in ProfileSchema.SettingsSpec do
		local value = settings[key]
		if spec.Type == "boolean" then
			out.Settings[key] = bool(value, spec.Default)
		else
			out.Settings[key] = num(value, spec.Default, spec.Min, spec.Max)
		end
	end
	return out, fixes
end

-- Checks one setting change from a client. Returns the clean value or nil.
function ProfileSchema.cleanSetting(key: any, value: any): any
	local spec = if typeof(key) == "string" then (ProfileSchema.SettingsSpec :: any)[key] else nil
	if spec == nil or typeof(value) ~= spec.Type then
		return nil
	end
	if spec.Type == "number" then
		if value ~= value then
			return nil
		end
		return math.clamp(math.floor(value * 20 + 0.5) / 20, spec.Min, spec.Max)
	end
	return value
end

return ProfileSchema
