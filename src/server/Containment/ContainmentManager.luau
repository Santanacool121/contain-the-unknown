--!strict
-- Containment chambers: who may put what where, stability, maintenance needs and
-- when a chamber breaches. Pure (no engine calls), like CaptureManager: the world
-- is reached only through the `World` functions, so the rules are unit-tested
-- with fakes and used unchanged by ContainmentService.
--
-- A chamber is identified by facility id + slot ("A" / "B"). States:
--   Empty --Store--> Contained --stability 0--> Breached --recapture--> Contained
--   Contained --Retrieve--> Empty           any --facility released--> (removed)
--
-- Guarantees (tested):
--   * one anomaly per chamber; an anomaly Uid is in at most one chamber, and never
--     in a chamber and an inventory at the same time (CaptureInventory Take/Restore)
--   * only the facility owner, standing close enough, can store, retrieve or maintain
--   * a breach fires once per chamber, only at stability 0, only after the chamber
--     has been Critical for MinCriticalTime, only while the owner is home (and past
--     ReturnGrace), and only while the server is below the escaped-anomaly limit
--   * an emergency recapture returns the same Uid to the same chamber

local CaptureInventory = require(script.Parent.Parent.Anomalies.CaptureInventory)
local ContainmentConfig = require(script.Parent.ContainmentConfig)

type Config = typeof(ContainmentConfig)

export type ChamberState = "Empty" | "Contained" | "Breached"

export type Chamber = {
	Key: string, -- "3:A"
	FacilityId: number,
	Slot: string,
	State: ChamberState,
	Uid: string?,
	AnomalyId: string?,
	AnomalyKey: string?, -- definition Key ("Blob"), selects the maintenance requirement
	Item: CaptureInventory.Item?, -- the inventory item, restored on Retrieve
	Stability: number,
	Status: string,
	NeedActive: boolean,
	NeedSince: number?,
	NextNeedAt: number,
	CriticalSince: number?,
	Home: boolean,
	HomeSince: number,
	BreachedAt: number?,
	-- Phase 7C: maintenance steps done for the need that started at StepsFor (the
	-- Colossus integrity check; the Unknown's check and energy recalibration).
	StepsFor: number?,
	StepCount: number?,
}

export type World = {
	-- true when `key` owns facility `facilityId`
	isOwner: (key: any, facilityId: number) -> boolean,
	-- studs from `key`'s character to a device of a chamber (nil: no live character)
	distanceTo: (key: any, facilityId: number, slot: string, device: string) -> number?,
	-- true while the facility's owner is at the facility
	isHome: (facilityId: number) -> boolean,
	-- true while another escaped anomaly is allowed (server-wide limit)
	canBreach: () -> boolean,
	-- definition Key of an anomaly id ("CTU-001" -> "Blob"), or nil if unknown
	keyOf: (anomalyId: string) -> string?,
	-- random number in [min, max]
	random: (min: number, max: number) -> number,
	-- Phase 7D: true when `key` may help maintain facility `facilityId` without owning
	-- it (a Containment Crisis). Maintenance only: never store or retrieve.
	canAssist: ((key: any, facilityId: number) -> boolean)?,
}

-- Phase 7D: a world event's stability pressure (Critical Power Failure). Every
-- contained chamber outside Exempt loses DrainPerSecond (x BackupPowerMultiplier
-- with Backup Power) but is never pushed below Floor by it.
export type Pressure = {
	DrainPerSecond: number,
	Floor: number,
	BackupPowerMultiplier: number,
	Exempt: { [number]: boolean },
}

export type Event = {
	Kind: "NeedStarted" | "StatusChanged" | "Breach",
	Chamber: Chamber,
	Old: string?,
	New: string?,
}

local ContainmentManager = {}
ContainmentManager.__index = ContainmentManager

export type Manager = typeof(setmetatable(
	{} :: {
		Config: Config,
		Inventory: CaptureInventory.Inventory,
		_world: World,
		_chambers: { [string]: Chamber },
		_byUid: { [string]: Chamber },
		_modifiers: { [number]: Modifiers },
		_pressure: Pressure?,
	},
	ContainmentManager
))

-- Facility upgrades (Phase 5). Missing fields mean "no change".
export type Modifiers = {
	DecayMultiplier: number?, -- all drain x this (Reinforced Containment)
	NeedIntervalMultiplier: { [string]: number }?, -- time between needs x this, per anomaly Key
	NeedDecayMultiplier: { [string]: number }?, -- drain x this, per anomaly Key
	Reinforced: boolean?, -- Reinforced Containment owned: cells can hold anomalies that need it
	BackupPower: boolean?, -- Backup Power System owned (Phase 7C): cells can hold anomalies that need it
}

function ContainmentManager.new(world: World, inventory: CaptureInventory.Inventory, config: Config?): Manager
	return setmetatable({
		Config = config or ContainmentConfig,
		Inventory = inventory,
		_world = world,
		_chambers = {},
		_byUid = {},
		_modifiers = {},
		_pressure = nil,
	}, ContainmentManager)
end

function ContainmentManager.keyOf(facilityId: number, slot: string): string
	return `{facilityId}:{slot}`
end

-- Status band for a stability value (see Config.Thresholds).
function ContainmentManager.statusOf(stability: number, config: Config?): string
	local thresholds = (config or ContainmentConfig).Thresholds
	for _, band in thresholds do
		if stability >= band.Min then
			return band.Status
		end
	end
	return thresholds[#thresholds].Status
end

local function reset(chamber: Chamber)
	chamber.State = "Empty"
	chamber.Uid = nil
	chamber.AnomalyId = nil
	chamber.AnomalyKey = nil
	chamber.Item = nil
	chamber.Stability = 0
	chamber.Status = "Empty"
	chamber.NeedActive = false
	chamber.NeedSince = nil
	chamber.NextNeedAt = math.huge
	chamber.CriticalSince = nil
	chamber.BreachedAt = nil
	chamber.StepsFor = nil
	chamber.StepCount = nil
end

function ContainmentManager.AddFacility(self: Manager, facilityId: number, slots: { string })
	for _, slot in slots do
		local key = ContainmentManager.keyOf(facilityId, slot)
		assert(self._chambers[key] == nil, `chamber {key} already exists`)
		local chamber = { Key = key, FacilityId = facilityId, Slot = slot, Home = true, HomeSince = -math.huge } :: any
		reset(chamber)
		self._chambers[key] = chamber
	end
end

-- Upgrade effects for a facility's chambers (replaces any earlier ones).
function ContainmentManager.SetModifiers(self: Manager, facilityId: number, modifiers: Modifiers?)
	self._modifiers[facilityId] = modifiers
end

function ContainmentManager.GetModifiers(self: Manager, facilityId: number): Modifiers?
	return self._modifiers[facilityId]
end

-- Removes an empty chamber (an expansion chamber whose facility was released).
-- Returns false if it holds an anomaly.
function ContainmentManager.RemoveChamber(self: Manager, facilityId: number, slot: string): boolean
	local key = ContainmentManager.keyOf(facilityId, slot)
	local chamber = self._chambers[key]
	if chamber == nil then
		return true
	end
	if chamber.State ~= "Empty" then
		return false
	end
	self._chambers[key] = nil
	return true
end

-- Empties every chamber of a facility (its owner left). Returns the chambers as they
-- were (copies), so the caller can clean up their models and escaped anomalies.
function ContainmentManager.ClearFacility(self: Manager, facilityId: number): { Chamber }
	local cleared = {}
	for _, chamber in self._chambers do
		if chamber.FacilityId == facilityId and chamber.State ~= "Empty" then
			table.insert(cleared, table.clone(chamber))
			if chamber.Uid then
				self._byUid[chamber.Uid] = nil
			end
			reset(chamber)
		end
	end
	self._modifiers[facilityId] = nil
	table.sort(cleared, function(a, b)
		return a.Key < b.Key
	end)
	return cleared
end

function ContainmentManager.Get(self: Manager, facilityId: number, slot: string): Chamber?
	return self._chambers[ContainmentManager.keyOf(facilityId, slot)]
end

function ContainmentManager.GetByUid(self: Manager, uid: string): Chamber?
	return self._byUid[uid]
end

function ContainmentManager.Chambers(self: Manager): { Chamber }
	local list = {}
	for _, chamber in self._chambers do
		table.insert(list, chamber)
	end
	table.sort(list, function(a, b)
		return a.Key < b.Key
	end)
	return list
end

function ContainmentManager.CountBreached(self: Manager): number
	local n = 0
	for _, chamber in self._chambers do
		if chamber.State == "Breached" then
			n += 1
		end
	end
	return n
end

-- Maintenance requirement for a chamber's current anomaly, or nil.
function ContainmentManager.RequirementOf(self: Manager, chamber: Chamber): any
	return if chamber.AnomalyKey then self.Config.Requirements[chamber.AnomalyKey] else nil
end

-- A per-anomaly multiplier from a facility's modifiers (1 when not set).
local function perKey(mods: Modifiers?, field: string, anomalyKey: string?): number
	if mods == nil or anomalyKey == nil then
		return 1
	end
	local map = (mods :: any)[field]
	if map == nil then
		return 1
	end
	-- "*" applies to every species (Phase 7E: Containment Grade III).
	return (map[anomalyKey] or 1) * (map["*"] or 1)
end

local function scheduleNeed(self: Manager, chamber: Chamber, now: number)
	local req = self:RequirementOf(chamber)
	chamber.NeedActive = false
	chamber.NeedSince = nil
	local stretch = perKey(self._modifiers[chamber.FacilityId], "NeedIntervalMultiplier", chamber.AnomalyKey)
	chamber.NextNeedAt = if req then now + self._world.random(req.IntervalMin, req.IntervalMax) * stretch else math.huge
end

-- Shared checks for owner actions. Returns the chamber, or nil and a reason:
-- UnknownChamber, NotOwner, TooFar. `assist`: maintenance, which a non-owner may
-- also do while World.canAssist allows it (Phase 7D crisis).
local function access(
	self: Manager,
	key: any,
	facilityId: any,
	slot: any,
	device: string,
	assist: boolean?
): (Chamber?, string?)
	if typeof(facilityId) ~= "number" or typeof(slot) ~= "string" then
		return nil, "UnknownChamber"
	end
	local chamber = self._chambers[ContainmentManager.keyOf(facilityId, slot)]
	if chamber == nil then
		return nil, "UnknownChamber"
	end
	if not self._world.isOwner(key, facilityId) then
		local canAssist = self._world.canAssist
		if not (assist and canAssist and canAssist(key, facilityId)) then
			return nil, "NotOwner"
		end
	end
	local distance = self._world.distanceTo(key, facilityId, slot, device)
	if distance == nil or distance > self.Config.InteractRange then
		return nil, "TooFar"
	end
	return chamber
end

-- Moves an anomaly from the owner's inventory into an empty chamber.
-- Reasons: UnknownChamber, NotOwner, TooFar, Occupied, Breached, NotInInventory, UnknownAnomaly,
-- NeedsReinforced (the anomaly's requirement says RequiresReinforced and the facility
-- does not have Reinforced Containment), NeedsBackupPower (RequiresBackupPower and no
-- Backup Power System, Phase 7C).
function ContainmentManager.Store(
	self: Manager,
	key: any,
	facilityId: any,
	slot: any,
	uid: any,
	now: number
): (Chamber?, string?)
	local chamber, reason = access(self, key, facilityId, slot, "TransferTerminal")
	if chamber == nil then
		return nil, reason
	end
	if chamber.State == "Breached" then
		return nil, "Breached"
	end
	if chamber.State ~= "Empty" then
		return nil, "Occupied"
	end
	if typeof(uid) ~= "string" or not self.Inventory:Has(key, uid) or self._byUid[uid] then
		return nil, "NotInInventory"
	end
	local held: CaptureInventory.Item? = nil
	for _, item in self.Inventory:Get(key) do
		if item.Uid == uid then
			held = item
		end
	end
	local anomalyKey = if held then self._world.keyOf(held.AnomalyId) else nil
	if held == nil or anomalyKey == nil then
		return nil, "UnknownAnomaly"
	end
	local req = self.Config.Requirements[anomalyKey]
	local mods = self._modifiers[chamber.FacilityId]
	if req and req.RequiresReinforced and not (mods and mods.Reinforced) then
		return nil, "NeedsReinforced"
	end
	if req and req.RequiresBackupPower and not (mods and mods.BackupPower) then
		return nil, "NeedsBackupPower"
	end
	local item = self.Inventory:Take(key, uid)
	if item == nil then
		return nil, "NotInInventory"
	end
	chamber.State = "Contained"
	chamber.Uid = uid
	chamber.AnomalyId = item.AnomalyId
	chamber.AnomalyKey = anomalyKey
	chamber.Item = item
	chamber.Stability = self.Config.InitialStability
	chamber.Status = ContainmentManager.statusOf(chamber.Stability, self.Config)
	chamber.CriticalSince = nil
	chamber.Home = true
	chamber.HomeSince = -math.huge
	scheduleNeed(self, chamber, now)
	self._byUid[uid] = chamber
	return chamber
end

-- Moves a safely contained anomaly back into the owner's inventory.
-- Reasons: UnknownChamber, NotOwner, TooFar, Empty, Breached, Unstable, InventoryFull.
function ContainmentManager.Retrieve(
	self: Manager,
	key: any,
	facilityId: any,
	slot: any
): (CaptureInventory.Item?, string?)
	local chamber, reason = access(self, key, facilityId, slot, "TransferTerminal")
	if chamber == nil then
		return nil, reason
	end
	if chamber.State == "Breached" then
		return nil, "Breached"
	end
	if chamber.State ~= "Contained" or chamber.Item == nil then
		return nil, "Empty"
	end
	if chamber.Stability < self.Config.RetrieveMinStability then
		return nil, "Unstable"
	end
	if self.Inventory:IsFull(key) then
		return nil, "InventoryFull"
	end
	local item = chamber.Item :: CaptureInventory.Item
	local ok, restoreReason = self.Inventory:Restore(key, item)
	if not ok then
		return nil, if restoreReason == "Full" then "InventoryFull" else "Unavailable"
	end
	self._byUid[item.Uid] = nil
	reset(chamber)
	return item
end

-- The maintenance steps that come before the final device, in order (Phase 7C):
-- req.Steps, or the Colossus's single CheckDevice. Each is { Device, Label, Duration }.
function ContainmentManager.stepsOf(req: any): { any }
	if req == nil then
		return {}
	end
	if req.Steps then
		return req.Steps
	end
	if req.CheckDevice then
		return { { Device = req.CheckDevice, Label = req.CheckLabel, Duration = req.CheckDuration } }
	end
	return {}
end

-- Steps done towards the current need (0 when no need is active).
function ContainmentManager.StepsDone(_self: Manager, chamber: Chamber): number
	if chamber.NeedActive and chamber.NeedSince ~= nil and chamber.StepsFor == chamber.NeedSince then
		return chamber.StepCount or 0
	end
	return 0
end

-- Are all steps before the final device done (always true without steps)?
function ContainmentManager.StepsComplete(self: Manager, chamber: Chamber): boolean
	local steps = ContainmentManager.stepsOf(self:RequirementOf(chamber))
	return self:StepsDone(chamber) >= #steps
end

-- Runs one maintenance step at a console. Steps go strictly in order and each counts
-- once per need. Pays nothing by itself. Reasons: UnknownChamber, NotOwner, TooFar,
-- Empty, Breached, WrongDevice (not one of this anomaly's steps), NotNeeded,
-- AlreadyDone (that step is done for this need), OutOfOrder (an earlier step is not).
function ContainmentManager.Step(
	self: Manager,
	key: any,
	facilityId: any,
	slot: any,
	device: any,
	_now: number
): (Chamber?, string?)
	if typeof(device) ~= "string" then
		return nil, "WrongDevice"
	end
	local chamber, reason = access(self, key, facilityId, slot, device, true)
	if chamber == nil then
		return nil, reason
	end
	if chamber.State == "Breached" then
		return nil, "Breached"
	end
	if chamber.State ~= "Contained" then
		return nil, "Empty"
	end
	local steps = ContainmentManager.stepsOf(self:RequirementOf(chamber))
	local index = nil
	for i, step in steps do
		if step.Device == device then
			index = i
		end
	end
	if index == nil then
		return nil, "WrongDevice"
	end
	if not chamber.NeedActive then
		return nil, "NotNeeded"
	end
	local done = self:StepsDone(chamber)
	if index <= done then
		return nil, "AlreadyDone"
	end
	if index > done + 1 then
		return nil, "OutOfOrder"
	end
	chamber.StepsFor = chamber.NeedSince
	chamber.StepCount = index
	return chamber
end

-- Uses a maintenance device. Reasons: UnknownChamber, NotOwner, TooFar, Empty,
-- Breached, WrongDevice (this anomaly does not need that device), NotNeeded,
-- StepsPending (Phase 7C: an anomaly with ordered Steps needs them all done first).
function ContainmentManager.Maintain(
	self: Manager,
	key: any,
	facilityId: any,
	slot: any,
	device: any,
	now: number
): (Chamber?, string?)
	if typeof(device) ~= "string" then
		return nil, "WrongDevice"
	end
	local chamber, reason = access(self, key, facilityId, slot, device, true)
	if chamber == nil then
		return nil, reason
	end
	if chamber.State == "Breached" then
		return nil, "Breached"
	end
	if chamber.State ~= "Contained" then
		return nil, "Empty"
	end
	local req = self:RequirementOf(chamber)
	if req == nil or req.Device ~= device then
		return nil, "WrongDevice"
	end
	if not chamber.NeedActive then
		return nil, "NotNeeded"
	end
	if req.Steps and self:StepsDone(chamber) < #req.Steps then
		return nil, "StepsPending"
	end
	chamber.Stability = math.min(self.Config.MaxStability, chamber.Stability + req.RestoreBonus)
	scheduleNeed(self, chamber, now)
	return chamber
end

-- Advances every contained chamber by dt seconds. Returns events in key order.
function ContainmentManager.Tick(self: Manager, dt: number, now: number): { Event }
	local config = self.Config
	local events: { Event } = {}
	for _, chamber in self:Chambers() do
		if chamber.State ~= "Contained" then
			continue
		end
		local req = self:RequirementOf(chamber)

		local home = self._world.isHome(chamber.FacilityId)
		if home and not chamber.Home then
			chamber.HomeSince = now
		end
		chamber.Home = home

		if req and not chamber.NeedActive and now >= chamber.NextNeedAt then
			chamber.NeedActive = true
			chamber.NeedSince = now
			table.insert(events, { Kind = "NeedStarted", Chamber = chamber } :: Event)
		end

		local stability = chamber.Stability
		if chamber.NeedActive and req then
			local mods = self._modifiers[chamber.FacilityId]
			local decay = req.DecayPerSecond
				* (if mods then mods.DecayMultiplier or 1 else 1)
				* perKey(mods, "NeedDecayMultiplier", chamber.AnomalyKey)
			stability -= decay * dt * (if home then 1 else config.AwayDecayMultiplier)
		else
			stability = math.min(config.MaxStability, stability + config.RecoverPerSecond * dt)
		end
		if not home then
			stability = math.max(stability, config.AwayFloor)
		end
		local pressure = self._pressure
		if pressure and not pressure.Exempt[chamber.FacilityId] and stability > pressure.Floor then
			local mods = self._modifiers[chamber.FacilityId]
			local drain = pressure.DrainPerSecond
				* (if mods and mods.BackupPower then pressure.BackupPowerMultiplier else 1)
			stability = math.max(pressure.Floor, stability - drain * dt)
		end

		local breach = false
		-- Below the lowest non-breach band (Critical, 1) it either breaches or is held there.
		local floor = config.Thresholds[#config.Thresholds - 1].Min
		if stability < floor then
			local critical = chamber.CriticalSince
			breach = home
				and now - chamber.HomeSince >= config.ReturnGrace
				and critical ~= nil
				and now - critical >= config.MinCriticalTime
				and self._world.canBreach()
			stability = if breach then 0 else floor
		end
		chamber.Stability = stability

		local status = ContainmentManager.statusOf(stability, config)
		if status == "Critical" then
			chamber.CriticalSince = chamber.CriticalSince or now
		elseif status ~= "Breach" then
			chamber.CriticalSince = nil
		end
		if status ~= chamber.Status then
			local old = chamber.Status
			chamber.Status = status
			table.insert(events, { Kind = "StatusChanged", Chamber = chamber, Old = old, New = status } :: Event)
		end
		if breach then
			chamber.State = "Breached"
			chamber.BreachedAt = now
			chamber.NeedActive = false
			table.insert(events, { Kind = "Breach", Chamber = chamber } :: Event)
		end
	end
	return events
end

-- The escaped anomaly `uid` was recaptured: back into its own chamber, stabilised.
-- Returns the chamber, or nil if no breached chamber holds that Uid.
function ContainmentManager.CompleteRecapture(self: Manager, uid: string, now: number): Chamber?
	local chamber = self._byUid[uid]
	if chamber == nil or chamber.State ~= "Breached" then
		return nil
	end
	chamber.State = "Contained"
	chamber.Stability = self.Config.RecapturedStability
	chamber.Status = ContainmentManager.statusOf(chamber.Stability, self.Config)
	chamber.CriticalSince = nil
	chamber.BreachedAt = nil
	scheduleNeed(self, chamber, now)
	return chamber
end

-- Puts a saved anomaly back into an empty chamber (owner rejoined, Phase 6). The
-- uid is claimed in the inventory so it exists once. `stability` / `needActive`
-- come from OfflineRules.restore. Timers restart: Critical must last
-- MinCriticalTime again and ReturnGrace applies from `now`.
-- Reasons: UnknownChamber, Occupied, UnknownAnomaly, Duplicate.
function ContainmentManager.RestoreChamber(
	self: Manager,
	facilityId: number,
	slot: string,
	item: CaptureInventory.Item,
	stability: number,
	needActive: boolean,
	now: number
): (Chamber?, string?)
	local chamber = self._chambers[ContainmentManager.keyOf(facilityId, slot)]
	if chamber == nil then
		return nil, "UnknownChamber"
	end
	if chamber.State ~= "Empty" then
		return nil, "Occupied"
	end
	local anomalyKey = self._world.keyOf(item.AnomalyId)
	if anomalyKey == nil then
		return nil, "UnknownAnomaly"
	end
	if self._byUid[item.Uid] or not self.Inventory:Claim(item.Uid) then
		return nil, "Duplicate"
	end
	chamber.State = "Contained"
	chamber.Uid = item.Uid
	chamber.AnomalyId = item.AnomalyId
	chamber.AnomalyKey = anomalyKey
	chamber.Item = table.clone(item)
	chamber.Stability = math.clamp(stability, 0, self.Config.MaxStability)
	chamber.Status = ContainmentManager.statusOf(chamber.Stability, self.Config)
	chamber.CriticalSince = nil
	chamber.Home = true
	chamber.HomeSince = now
	scheduleNeed(self, chamber, now)
	if needActive and self:RequirementOf(chamber) then
		chamber.NeedActive = true
		chamber.NeedSince = now
	end
	self._byUid[item.Uid] = chamber
	return chamber
end

-- Brings a contained chamber's next maintenance need forward to at most `delay`
-- seconds from now (tutorial: the first maintenance comes quickly). Only ever
-- makes a need come sooner. Returns true if a chamber was changed.
function ContainmentManager.RequestNeedSoon(self: Manager, facilityId: number, delay: number, now: number): boolean
	for _, chamber in self:Chambers() do
		if chamber.FacilityId == facilityId and chamber.State == "Contained" and self:RequirementOf(chamber) then
			if chamber.NeedActive then
				return true
			end
			chamber.NextNeedAt = math.min(chamber.NextNeedAt, now + delay)
			return true
		end
	end
	return false
end

-- Phase 7D: sets (or clears, nil) a world event's stability pressure. See Pressure.
function ContainmentManager.SetPressure(self: Manager, pressure: Pressure?)
	self._pressure = pressure
end

function ContainmentManager.GetPressure(self: Manager): Pressure?
	return self._pressure
end

-- Phase 7D (Containment Crisis): every contained chamber of the facility that has a
-- maintenance requirement gets its next need within `within` seconds (a random
-- moment, so they do not all start together). Only ever brings needs forward; never
-- touches breached or empty chambers. Returns how many chambers changed.
function ContainmentManager.BringNeedsForward(self: Manager, facilityId: number, within: number, now: number): number
	local changed = 0
	for _, chamber in self:Chambers() do
		if
			chamber.FacilityId == facilityId
			and chamber.State == "Contained"
			and not chamber.NeedActive
			and self:RequirementOf(chamber)
		then
			local at = now + self._world.random(0, within)
			if at < chamber.NextNeedAt then
				chamber.NextNeedAt = at
				changed += 1
			end
		end
	end
	return changed
end

-- Testing aid (Studio debug hook only): sets a contained chamber's stability and,
-- optionally, starts its maintenance need now.
function ContainmentManager.DebugSet(
	self: Manager,
	facilityId: number,
	slot: string,
	stability: number,
	need: boolean?,
	now: number,
	agedCritical: boolean?
)
	local chamber = self:Get(facilityId, slot)
	if chamber == nil or chamber.State ~= "Contained" then
		return
	end
	chamber.Stability = math.clamp(stability, 0, self.Config.MaxStability)
	if need then
		chamber.NextNeedAt = now
	end
	if agedCritical then
		-- as if the Critical warning had already been shown for MinCriticalTime
		chamber.CriticalSince = now - self.Config.MinCriticalTime
		chamber.Status = "Critical"
	end
end

return ContainmentManager
