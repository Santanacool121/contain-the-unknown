--!strict
-- Capture attempts: the rules of who may capture what, and when an attempt
-- succeeds or fails. Pure (no engine calls): everything it needs about the world
-- comes through the `World` functions, so it is unit-tested with fakes and used
-- unchanged by CaptureService in the game.
--
-- An attempt ("session") is started by a player and then re-checked on every Tick:
--   * the player is alive, holding the scanner, not disrupted
--   * the anomaly still exists and can be captured
--   * distance <= MaxRange (+ tolerance)
--   * line of sight / observation, if the anomaly needs them (short grace period)
-- When the channel time has passed with every check holding, the anomaly is
-- claimed exactly once and added to the player's inventory.
--
-- Guarantees (tested):
--   * one session per player, one capturer per anomaly (first valid request wins)
--   * an anomaly is rewarded at most once (claimed set + inventory Uid check)
--   * cooldowns after success, failure and release
--   * a player leaving ends their session and frees the anomaly
--
-- Emergency recapture (an escaped anomaly, AnomalyInfo.Recapture = true) differs:
--   * several players may beam at it together; they share one progress bar that
--     fills faster per extra helper (Recapture.HelperBonus)
--   * nothing goes into anyone's inventory: on success every helper gets a Success
--     event with Recapture = true and the service returns it to its owner's chamber
--   * progress is kept for ProgressResetAfter seconds after everyone lets go

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Equipment = require(Shared.Equipment)
local CaptureInventory = require(script.Parent.CaptureInventory)

type ScannerConfig = typeof(Equipment.Scanner)

export type PlayerInfo = {
	Position: Vector3,
	Alive: boolean,
	HasScanner: boolean,
	ScannerTier: number?, -- 0 standard, 1 Improved, 2 Advanced (default 0)
}

export type AnomalyInfo = {
	Uid: string,
	AnomalyId: string,
	Position: Vector3,
	Capturable: boolean, -- false once captured or while being removed
	Recapture: boolean?, -- an escaped contained anomaly (see the header)
	Concealed: boolean?, -- a disguised Mimic: must be revealed first
	FalseSignal: boolean?, -- an Echo decoy: never capturable (it is not really there)
	Capture: {
		ChannelTime: number,
		MaxRange: number,
		RequiresLineOfSight: boolean,
		RequiresObservation: boolean,
		ScannerTier: number?, -- minimum scanner level (wild captures only)
	},
}

export type World = {
	getPlayer: (key: any) -> PlayerInfo?,
	getAnomaly: (uid: string) -> AnomalyInfo?,
	hasLineOfSight: (key: any, uid: string) -> boolean,
	isObserving: (key: any, uid: string) -> boolean,
}

export type Session = {
	Key: any,
	Uid: string,
	AnomalyId: string,
	StartedAt: number,
	Duration: number,
	SightLostAt: number?,
	ObservationLostAt: number?,
	Recapture: boolean,
}

export type RecaptureConfig = {
	HelperBonus: number,
	ProgressResetAfter: number,
}

type Pool = { Progress: number, LastTick: number, Duration: number }

-- Results of Start/Tick, for the service to turn into feedback and side effects.
export type Event = {
	Kind: "Started" | "Interrupted" | "Success",
	Key: any,
	Uid: string,
	AnomalyId: string,
	Reason: string?,
	Duration: number?,
	Progress: number?, -- seconds of shared progress already made (recapture)
	Recapture: boolean?,
	Helpers: number?, -- players beaming at the moment of success (recapture)
}

local CaptureManager = {}
CaptureManager.__index = CaptureManager

export type Manager = typeof(setmetatable(
	{} :: {
		Scanner: ScannerConfig,
		Inventory: CaptureInventory.Inventory,
		Recapture: RecaptureConfig,
		_world: World,
		_pools: { [string]: Pool },
		_sessions: { [any]: Session },
		_capturer: { [string]: any },
		_claimed: { [string]: boolean },
		_cooldownUntil: { [any]: number },
		_disruptedUntil: { [any]: number },
		_channelMultiplier: { [any]: number },
		_rangeBonus: { [any]: { Multiplier: number, Rarities: { [string]: boolean } } },
	},
	CaptureManager
))

function CaptureManager.new(
	world: World,
	inventory: CaptureInventory.Inventory,
	scanner: ScannerConfig?,
	recapture: RecaptureConfig?
): Manager
	return setmetatable({
		Scanner = scanner or Equipment.Scanner,
		Inventory = inventory,
		Recapture = recapture or { HelperBonus = 0.5, ProgressResetAfter = 3 },
		_world = world,
		_pools = {},
		_sessions = {},
		_capturer = {},
		_claimed = {},
		_cooldownUntil = {},
		_disruptedUntil = {},
		_channelMultiplier = {},
		_rangeBonus = {},
	}, CaptureManager)
end

local function inRange(self: Manager, key: any, player: PlayerInfo, anomaly: AnomalyInfo): boolean
	local range = anomaly.Capture.MaxRange
	-- Phase 7E (Quantum Scanner): a longer reach for some rarities, own scanner only.
	local bonus = self._rangeBonus[key]
	if bonus and not anomaly.Recapture then
		local def = AnomalyDefinitions.get(anomaly.AnomalyId)
		if def and bonus.Rarities[def.Rarity] then
			range *= bonus.Multiplier
		end
	end
	return (player.Position - anomaly.Position).Magnitude <= range + self.Scanner.RangeTolerance
end

-- Phase 7E: capture range x `multiplier` for anomalies of `rarities` (Quantum
-- Scanner). Multiplier 1 (or no rarities) clears it.
function CaptureManager.SetRangeMultiplier(self: Manager, key: any, multiplier: number, rarities: { string })
	assert(multiplier >= 1 and multiplier <= 2, "range multiplier must be in [1, 2]")
	if multiplier == 1 or #rarities == 0 then
		self._rangeBonus[key] = nil
		return
	end
	local set = {}
	for _, r in rarities do
		set[r] = true
	end
	self._rangeBonus[key] = { Multiplier = multiplier, Rarities = set }
end

-- Capture time multiplier for one player (scanner upgrades, 0 < m <= 1).
function CaptureManager.SetChannelMultiplier(self: Manager, key: any, multiplier: number)
	assert(multiplier > 0 and multiplier <= 1, "channel multiplier must be in (0, 1]")
	self._channelMultiplier[key] = if multiplier == 1 then nil else multiplier
end

function CaptureManager.ChannelMultiplier(self: Manager, key: any): number
	return self._channelMultiplier[key] or 1
end

function CaptureManager.IsDisrupted(self: Manager, key: any, now: number): boolean
	return now < (self._disruptedUntil[key] or -math.huge)
end

function CaptureManager.CooldownRemaining(self: Manager, key: any, now: number): number
	return math.max(0, (self._cooldownUntil[key] or -math.huge) - now)
end

function CaptureManager.GetSession(self: Manager, key: any): Session?
	return self._sessions[key]
end

function CaptureManager.GetCapturer(self: Manager, uid: string): any
	return self._capturer[uid]
end

function CaptureManager.IsClaimed(self: Manager, uid: string): boolean
	return self._claimed[uid] == true
end

-- Every player currently capturing `uid` (several only during a recapture), oldest first.
function CaptureManager.CapturersOf(self: Manager, uid: string): { any }
	local list = {}
	for _, session in self._sessions do
		if session.Uid == uid then
			table.insert(list, session)
		end
	end
	table.sort(list, function(a, b)
		return a.StartedAt < b.StartedAt
	end)
	local keys = {}
	for i, session in list do
		keys[i] = session.Key
	end
	return keys
end

-- An anomaly that was captured (claimed) is back in the world as an escaped
-- anomaly: allow exactly one more successful capture of it, as a recapture.
function CaptureManager.Reopen(self: Manager, uid: string)
	self._claimed[uid] = nil
	self._pools[uid] = nil
end

-- Checks whether `key` may start capturing `uid` now. Returns ok, or false and a reason code:
-- NoPlayer, Dead, NoScanner, Disrupted, Cooldown, AlreadyCapturing, Unavailable,
-- Busy (someone else is capturing it), InventoryFull, OutOfRange, NoLineOfSight, NotObserving,
-- Unidentified (a disguised Mimic), ScannerTooWeak (needs a better scanner; wild captures only:
-- anyone may help recapture an escaped anomaly).
function CaptureManager.CanStart(self: Manager, key: any, uid: string, now: number): (boolean, string?)
	local player = self._world.getPlayer(key)
	if player == nil then
		return false, "NoPlayer"
	end
	if not player.Alive then
		return false, "Dead"
	end
	if not player.HasScanner then
		return false, "NoScanner"
	end
	if self:IsDisrupted(key, now) then
		return false, "Disrupted"
	end
	if self:CooldownRemaining(key, now) > 0 then
		return false, "Cooldown"
	end
	if self._sessions[key] ~= nil then
		return false, "AlreadyCapturing"
	end
	local anomaly = self._world.getAnomaly(uid)
	if anomaly and anomaly.FalseSignal then
		return false, "FalseSignal"
	end
	if anomaly == nil or not anomaly.Capturable or self._claimed[uid] then
		return false, "Unavailable"
	end
	if anomaly.Concealed then
		return false, "Unidentified"
	end
	if not anomaly.Recapture and (player.ScannerTier or 0) < (anomaly.Capture.ScannerTier or 0) then
		return false, "ScannerTooWeak"
	end
	if not anomaly.Recapture then
		if self._capturer[uid] ~= nil then
			return false, "Busy"
		end
		if self.Inventory:IsFull(key) then
			return false, "InventoryFull"
		end
	end
	if not inRange(self, key, player, anomaly) then
		return false, "OutOfRange"
	end
	if anomaly.Capture.RequiresLineOfSight and not self._world.hasLineOfSight(key, uid) then
		return false, "NoLineOfSight"
	end
	if anomaly.Capture.RequiresObservation and not self._world.isObserving(key, uid) then
		return false, "NotObserving"
	end
	return true
end

-- Starts an attempt. Returns the Started event, or nil and a reason code.
function CaptureManager.Start(self: Manager, key: any, uid: string, now: number): (Event?, string?)
	local ok, reason = self:CanStart(key, uid, now)
	if not ok then
		return nil, reason
	end
	local anomaly = self._world.getAnomaly(uid) :: AnomalyInfo
	local recapture = anomaly.Recapture == true
	local session: Session = {
		Key = key,
		Uid = uid,
		AnomalyId = anomaly.AnomalyId,
		StartedAt = now,
		-- Scanner upgrades shorten wild captures; emergency recaptures keep their shared time.
		Duration = if recapture
			then anomaly.Capture.ChannelTime
			else anomaly.Capture.ChannelTime * (self._channelMultiplier[key] or 1),
		Recapture = recapture,
	}
	local progress = 0
	if recapture then
		local pool = self._pools[uid]
		local others = #self:CapturersOf(uid)
		if pool == nil or (others == 0 and now - pool.LastTick > self.Recapture.ProgressResetAfter) then
			pool = { Progress = 0, LastTick = now, Duration = session.Duration }
			self._pools[uid] = pool
		elseif others == 0 then
			pool.LastTick = now -- resume: the time nobody was beaming does not count
		end
		progress = (pool :: Pool).Progress
	else
		self._capturer[uid] = key
	end
	self._sessions[key] = session
	return {
		Kind = "Started",
		Key = key,
		Uid = uid,
		AnomalyId = anomaly.AnomalyId,
		Duration = session.Duration,
		Progress = progress,
		Recapture = recapture or nil,
	}
end

local function endSession(self: Manager, session: Session)
	self._sessions[session.Key] = nil
	if self._capturer[session.Uid] == session.Key then
		self._capturer[session.Uid] = nil
	end
end

local function interrupt(self: Manager, session: Session, reason: string, now: number): Event
	endSession(self, session)
	local cooldown = if reason == "Released"
		then self.Scanner.CooldownAfterRelease
		else self.Scanner.CooldownAfterInterrupt
	self._cooldownUntil[session.Key] = math.max(self._cooldownUntil[session.Key] or 0, now + cooldown)
	return { Kind = "Interrupted", Key = session.Key, Uid = session.Uid, AnomalyId = session.AnomalyId, Reason = reason }
end

-- Player let go of the button. Returns the Interrupted event, or nil if no attempt was running.
function CaptureManager.Stop(self: Manager, key: any, now: number, reason: string?): Event?
	local session = self._sessions[key]
	if session == nil then
		return nil
	end
	return interrupt(self, session, reason or "Released", now)
end

-- Equipment disruption (e.g. the Void's pulse): ends any attempt and blocks new ones.
function CaptureManager.Disrupt(self: Manager, key: any, now: number, duration: number): Event?
	self._disruptedUntil[key] = math.max(self._disruptedUntil[key] or 0, now + duration)
	local session = self._sessions[key]
	if session then
		return interrupt(self, session, "Disrupted", now)
	end
	return nil
end

-- Why a running session must stop now, or nil if it may continue.
local function failureReason(self: Manager, session: Session, now: number): string?
	local player = self._world.getPlayer(session.Key)
	if player == nil then
		return "NoPlayer"
	end
	if not player.Alive then
		return "Dead"
	end
	if not player.HasScanner then
		return "NoScanner"
	end
	if self:IsDisrupted(session.Key, now) then
		return "Disrupted"
	end
	local anomaly = self._world.getAnomaly(session.Uid)
	if anomaly == nil or not anomaly.Capturable or self._claimed[session.Uid] then
		return "Unavailable"
	end
	if not inRange(self, session.Key, player, anomaly) then
		return "OutOfRange"
	end
	local grace = self.Scanner.SightGrace
	if anomaly.Capture.RequiresLineOfSight then
		if self._world.hasLineOfSight(session.Key, session.Uid) then
			session.SightLostAt = nil
		else
			session.SightLostAt = session.SightLostAt or now
			if now - (session.SightLostAt :: number) > grace then
				return "NoLineOfSight"
			end
		end
	end
	if anomaly.Capture.RequiresObservation then
		if self._world.isObserving(session.Key, session.Uid) then
			session.ObservationLostAt = nil
		else
			session.ObservationLostAt = session.ObservationLostAt or now
			if now - (session.ObservationLostAt :: number) > grace then
				return "NotObserving"
			end
		end
	end
	return nil
end

-- Re-checks every running attempt. Returns Interrupted/Success events in a stable order.
function CaptureManager.Tick(self: Manager, now: number): { Event }
	local events: { Event } = {}
	local recapturing: { [string]: { Session } } = {}
	local running: { Session } = {}
	for _, session in self._sessions do
		table.insert(running, session)
	end
	table.sort(running, function(a, b)
		if a.StartedAt ~= b.StartedAt then
			return a.StartedAt < b.StartedAt
		end
		return a.Uid < b.Uid
	end)

	for _, session in running do
		if self._sessions[session.Key] ~= session then
			continue -- ended earlier in this tick
		end
		local reason = failureReason(self, session, now)
		if reason then
			table.insert(events, interrupt(self, session, reason, now))
		elseif session.Recapture then
			local group = recapturing[session.Uid]
			if group == nil then
				group = {}
				recapturing[session.Uid] = group
			end
			table.insert(group, session)
		elseif now - session.StartedAt >= session.Duration then
			local added, addReason = self.Inventory:Add(session.Key, {
				Uid = session.Uid,
				AnomalyId = session.AnomalyId,
				CapturedAt = now,
			})
			if not added then
				table.insert(
					events,
					interrupt(self, session, if addReason == "Full" then "InventoryFull" else "Unavailable", now)
				)
			else
				self._claimed[session.Uid] = true
				endSession(self, session)
				self._cooldownUntil[session.Key] = now + self.Scanner.CooldownAfterCapture
				table.insert(events, {
					Kind = "Success",
					Key = session.Key,
					Uid = session.Uid,
					AnomalyId = session.AnomalyId,
				})
			end
		end
	end

	-- Shared recapture progress, one pool per escaped anomaly.
	local uids = {}
	for uid in recapturing do
		table.insert(uids, uid)
	end
	table.sort(uids)
	for _, uid in uids do
		local group = recapturing[uid]
		local pool = self._pools[uid]
		if pool == nil then
			pool = { Progress = 0, LastTick = now, Duration = group[1].Duration }
			self._pools[uid] = pool
		end
		local p = pool :: Pool
		local rate = 1 + self.Recapture.HelperBonus * (#group - 1)
		p.Progress += math.max(0, now - p.LastTick) * rate
		p.LastTick = now
		if p.Progress >= p.Duration then
			self._claimed[uid] = true
			self._pools[uid] = nil
			for _, session in group do
				endSession(self, session)
				self._cooldownUntil[session.Key] = now + self.Scanner.CooldownAfterCapture
				table.insert(events, {
					Kind = "Success",
					Key = session.Key,
					Uid = uid,
					AnomalyId = session.AnomalyId,
					Recapture = true,
					Helpers = #group,
				})
			end
		end
	end
	return events
end

-- Shared recapture progress for `uid` in seconds (0 when none).
function CaptureManager.RecaptureProgress(self: Manager, uid: string): number
	local pool = self._pools[uid]
	return if pool then pool.Progress else 0
end

-- The anomaly left the world (despawned or destroyed): end any attempt on it.
-- Returns the first Interrupted event (nil if nobody was capturing it); use
-- AnomalyRemovedAll to get one per capturer during a recapture.
function CaptureManager.AnomalyRemoved(self: Manager, uid: string, now: number): Event?
	return self:AnomalyRemovedAll(uid, now)[1]
end

function CaptureManager.AnomalyRemovedAll(self: Manager, uid: string, now: number): { Event }
	local events = {}
	for _, key in self:CapturersOf(uid) do
		table.insert(events, interrupt(self, self._sessions[key], "Unavailable", now))
	end
	self._pools[uid] = nil
	return events
end

-- Player left the game: drop their attempt (freeing the anomaly), cooldowns and items.
function CaptureManager.RemovePlayer(self: Manager, key: any)
	local session = self._sessions[key]
	if session then
		endSession(self, session)
	end
	self._cooldownUntil[key] = nil
	self._disruptedUntil[key] = nil
	self._channelMultiplier[key] = nil
	self._rangeBonus[key] = nil
	self.Inventory:Clear(key)
end

return CaptureManager
