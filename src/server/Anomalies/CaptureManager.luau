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

local Equipment = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Equipment)
local CaptureInventory = require(script.Parent.CaptureInventory)

type ScannerConfig = typeof(Equipment.Scanner)

export type PlayerInfo = {
	Position: Vector3,
	Alive: boolean,
	HasScanner: boolean,
}

export type AnomalyInfo = {
	Uid: string,
	AnomalyId: string,
	Position: Vector3,
	Capturable: boolean, -- false once captured or while being removed
	Capture: {
		ChannelTime: number,
		MaxRange: number,
		RequiresLineOfSight: boolean,
		RequiresObservation: boolean,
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
}

-- Results of Start/Tick, for the service to turn into feedback and side effects.
export type Event = {
	Kind: "Started" | "Interrupted" | "Success",
	Key: any,
	Uid: string,
	AnomalyId: string,
	Reason: string?,
	Duration: number?,
}

local CaptureManager = {}
CaptureManager.__index = CaptureManager

export type Manager = typeof(setmetatable(
	{} :: {
		Scanner: ScannerConfig,
		Inventory: CaptureInventory.Inventory,
		_world: World,
		_sessions: { [any]: Session },
		_capturer: { [string]: any },
		_claimed: { [string]: boolean },
		_cooldownUntil: { [any]: number },
		_disruptedUntil: { [any]: number },
	},
	CaptureManager
))

function CaptureManager.new(world: World, inventory: CaptureInventory.Inventory, scanner: ScannerConfig?): Manager
	return setmetatable({
		Scanner = scanner or Equipment.Scanner,
		Inventory = inventory,
		_world = world,
		_sessions = {},
		_capturer = {},
		_claimed = {},
		_cooldownUntil = {},
		_disruptedUntil = {},
	}, CaptureManager)
end

local function inRange(self: Manager, player: PlayerInfo, anomaly: AnomalyInfo): boolean
	return (player.Position - anomaly.Position).Magnitude <= anomaly.Capture.MaxRange + self.Scanner.RangeTolerance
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

-- Checks whether `key` may start capturing `uid` now. Returns ok, or false and a reason code:
-- NoPlayer, Dead, NoScanner, Disrupted, Cooldown, AlreadyCapturing, Unavailable,
-- Busy (someone else is capturing it), InventoryFull, OutOfRange, NoLineOfSight, NotObserving.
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
	if anomaly == nil or not anomaly.Capturable or self._claimed[uid] then
		return false, "Unavailable"
	end
	if self._capturer[uid] ~= nil then
		return false, "Busy"
	end
	if self.Inventory:IsFull(key) then
		return false, "InventoryFull"
	end
	if not inRange(self, player, anomaly) then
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
	local session: Session = {
		Key = key,
		Uid = uid,
		AnomalyId = anomaly.AnomalyId,
		StartedAt = now,
		Duration = anomaly.Capture.ChannelTime,
	}
	self._sessions[key] = session
	self._capturer[uid] = key
	return {
		Kind = "Started",
		Key = key,
		Uid = uid,
		AnomalyId = anomaly.AnomalyId,
		Duration = session.Duration,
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
	if not inRange(self, player, anomaly) then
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
	return events
end

-- The anomaly left the world (despawned or destroyed): end any attempt on it.
function CaptureManager.AnomalyRemoved(self: Manager, uid: string, now: number): Event?
	local key = self._capturer[uid]
	local session = if key ~= nil then self._sessions[key] else nil
	if session then
		return interrupt(self, session, "Unavailable", now)
	end
	return nil
end

-- Player left the game: drop their attempt (freeing the anomaly), cooldowns and items.
function CaptureManager.RemovePlayer(self: Manager, key: any)
	local session = self._sessions[key]
	if session then
		endSession(self, session)
	end
	self._cooldownUntil[key] = nil
	self._disruptedUntil[key] = nil
	self.Inventory:Clear(key)
end

return CaptureManager
