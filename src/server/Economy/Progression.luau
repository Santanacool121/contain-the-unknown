--!strict
-- Research progression: discoveries (encyclopedia), research contracts, experience
-- and ranks. Pure, unit-tested. ResearchService feeds it server-verified gameplay
-- events; it pays contract rewards through the Ledger.
--
-- Anti-farming rules (tested):
--   * a contract is completed and paid once per player (Ledger `once` id as well)
--   * Unique contracts count each anomaly uid once, so storing the same anomaly
--     again, or letting it breach and recapturing it again, adds nothing
--   * capture XP is paid once per anomaly uid for the whole server
--   * discovery and first-containment XP once per species per player
--   * recapture XP only for helping with someone else's anomaly, once per uid
--   * no time-based resets; progress, completed contracts and counted uids are
--     saved with the profile (Export / Open with saved data)
--   * Phase 7B filters: a contract may need a zone (Zone, for EnteredZone) or a
--     rarity (Rarity, matched through the rarity map given to Progression.new);
--     without the map a rarity contract never advances

local Ledger = require(script.Parent.Ledger)

export type Contract = {
	Id: string,
	Event: string,
	AnomalyKey: string?,
	Rarity: string?, -- only anomalies of this rarity (Phase 7B)
	Zone: string?, -- EnteredZone: only this zone (Phase 7B)
	Target: number,
	Unique: boolean,
	Reward: number,
	Xp: number,
}

export type Config = {
	Contracts: { any },
	Ranks: { any },
	Experience: any,
	SecureAbove: number,
}

export type Result = {
	Kind: "ContractProgress" | "ContractComplete" | "RankUp" | "Discovered" | "Xp",
	Id: string?,
	Progress: number?,
	Target: number?,
	Reward: number?,
	Xp: number?,
	Rank: number?,
	Name: string?,
}

type ContractState = { Progress: number, Done: boolean, Counted: { [string]: boolean } }

type Profile = {
	Xp: number,
	Rank: number,
	Discovered: { [string]: boolean }, -- anomaly id -> true
	Contained: { [string]: boolean }, -- anomaly key -> first containment rewarded
	Contracts: { [string]: ContractState },
	Secure: { [string]: number }, -- chamber key -> current streak (seconds)
	ResearchCarry: number, -- income credits not yet turned into XP
	Helped: { [string]: boolean },
	Stats: { [string]: Stat }, -- anomaly id -> archive statistics (Phase 7A)
	Encountered: { [string]: boolean }, -- uids already counted this session
}

-- Archive statistics per species. Counters only: they never pay anything, so
-- they need no anti-farming beyond counting each encountered anomaly once.
export type Stat = {
	Encounters: number, -- different individuals scanned
	Captures: number, -- wild captures
	Contained: number, -- times stored in a chamber
	Archived: number?, -- Phase 7E: specimens transferred to the archive
	FirstSeen: number, -- os.time() of the first discovery (0 = unknown)
}

local Progression = {}
Progression.__index = Progression
Progression.StatFields = table.freeze({ "Encounters", "Captures", "Contained", "Archived" })
Progression.MaxStat = 1e6

export type Progression = typeof(setmetatable(
	{} :: {
		Config: Config,
		Ledger: Ledger.Ledger,
		_profiles: { [any]: Profile },
		_captureXpPaid: { [string]: boolean },
		_rarityOf: { [string]: string }, -- anomaly Key -> rarity name
	},
	Progression
))

-- `rarityOf` (anomaly Key -> rarity) lets contracts filter by rarity.
function Progression.new(config: Config, ledger: Ledger.Ledger, rarityOf: { [string]: string }?): Progression
	return setmetatable({
		Config = config,
		Ledger = ledger,
		_profiles = {},
		_captureXpPaid = {},
		_rarityOf = rarityOf or {},
	}, Progression)
end

-- Rank index (1-based) for an XP amount, and the XP the next rank needs (nil at max).
function Progression.rankOf(xp: number, ranks: { any }): (number, number?)
	local index = 1
	for i, rank in ranks do
		if xp >= rank.Xp then
			index = i
		end
	end
	local nextRank = ranks[index + 1]
	return index, if nextRank then nextRank.Xp else nil
end

export type Saved = {
	Xp: number,
	Discovered: { string },
	Contained: { string },
	Contracts: { [string]: { Progress: number, Done: boolean, Counted: { string } } },
	ResearchCarry: number,
	Helped: { string },
	Stats: { [string]: Stat }?,
}

local function toSet(list: { string }?): { [string]: boolean }
	local set = {}
	for _, s in list or {} do
		set[s] = true
	end
	return set
end

local function toList(set: { [string]: boolean }, limit: number?): { string }
	local list = {}
	for s in set do
		table.insert(list, s)
	end
	table.sort(list)
	if limit then
		while #list > limit do
			table.remove(list, 1)
		end
	end
	return list
end

-- Opens a player's progression, from `saved` (validated profile) or fresh.
function Progression.Open(self: Progression, key: any, saved: Saved?)
	if self._profiles[key] then
		return
	end
	local contracts = {}
	for _, contract in self.Config.Contracts do
		local s = if saved then saved.Contracts[contract.Id] else nil
		contracts[contract.Id] = {
			Progress = if s then s.Progress else 0,
			Done = if s then s.Done else false,
			Counted = toSet(if s then s.Counted else nil),
		}
	end
	local xp = if saved then saved.Xp else 0
	self._profiles[key] = {
		Xp = xp,
		Rank = (Progression.rankOf(xp, self.Config.Ranks)),
		Discovered = toSet(if saved then saved.Discovered else nil),
		Contained = toSet(if saved then saved.Contained else nil),
		Contracts = contracts,
		Secure = {},
		ResearchCarry = if saved then saved.ResearchCarry else 0,
		Helped = toSet(if saved then saved.Helped else nil),
		Stats = if saved and saved.Stats then table.clone(saved.Stats) else {},
		Encountered = {},
	}
	for id, stat in self._profiles[key].Stats do
		self._profiles[key].Stats[id] = table.clone(stat)
	end
end

-- The saved form of a player's progression, or nil. Secure streaks are not saved:
-- the contract needs one continuous stretch.
function Progression.Export(self: Progression, key: any, helpedLimit: number?): Saved?
	local profile = self._profiles[key]
	if profile == nil then
		return nil
	end
	local contracts = {}
	for id, state in profile.Contracts do
		if state.Progress > 0 or state.Done or next(state.Counted) then
			contracts[id] =
				{ Progress = math.floor(state.Progress), Done = state.Done, Counted = toList(state.Counted) }
		end
	end
	return {
		Xp = profile.Xp,
		Discovered = toList(profile.Discovered),
		Contained = toList(profile.Contained),
		Contracts = contracts,
		ResearchCarry = profile.ResearchCarry,
		Helped = toList(profile.Helped, helpedLimit),
		Stats = (function()
			local out = {}
			for id, stat in profile.Stats do
				out[id] = table.clone(stat)
			end
			return out
		end)(),
	}
end

local function statOf(profile: Profile, anomalyId: string): Stat
	local stat = profile.Stats[anomalyId]
	if stat == nil then
		stat = { Encounters = 0, Captures = 0, Contained = 0, Archived = 0, FirstSeen = 0 }
		profile.Stats[anomalyId] = stat
	end
	return stat
end

-- Counts an archive statistic. `uid` (for Encounters) makes each individual count
-- once per session. `wallTime` (os.time) records the first sighting.
function Progression.RecordStat(
	self: Progression,
	key: any,
	anomalyId: string,
	field: string,
	uid: string?,
	wallTime: number?
): boolean
	local profile = self._profiles[key]
	if profile == nil or not table.find(Progression.StatFields, field) then
		return false
	end
	if uid then
		local seenKey = field .. ":" .. uid
		if profile.Encountered[seenKey] then
			return false
		end
		profile.Encountered[seenKey] = true
	end
	local stat = statOf(profile, anomalyId)
	local current: number = (stat :: any)[field] or 0
	(stat :: any)[field] = math.min(current + 1, Progression.MaxStat)
	if stat.FirstSeen == 0 and wallTime then
		stat.FirstSeen = math.floor(wallTime)
	end
	return true
end

function Progression.Stats(self: Progression, key: any): { [string]: Stat }
	local profile = self._profiles[key]
	local out = {}
	if profile then
		for id, stat in profile.Stats do
			out[id] = table.clone(stat)
		end
	end
	return out
end

function Progression.Close(self: Progression, key: any)
	self._profiles[key] = nil
end

function Progression.AddXp(self: Progression, key: any, amount: number, out: { Result }?): { Result }
	local results = out or {}
	local profile = self._profiles[key]
	if profile == nil or amount <= 0 then
		return results
	end
	profile.Xp += amount
	table.insert(results, { Kind = "Xp", Xp = amount } :: Result)
	local rank = Progression.rankOf(profile.Xp, self.Config.Ranks)
	if rank > profile.Rank then
		profile.Rank = rank
		table.insert(results, { Kind = "RankUp", Rank = rank, Name = self.Config.Ranks[rank].Name } :: Result)
	end
	return results
end

local function advance(
	self: Progression,
	key: any,
	profile: Profile,
	event: string,
	anomalyKey: string?,
	uid: string?,
	amount: number,
	now: number,
	results: { Result },
	zone: string?
)
	for _, contract in self.Config.Contracts do
		if contract.Event ~= event then
			continue
		end
		if contract.AnomalyKey and contract.AnomalyKey ~= anomalyKey then
			continue
		end
		if contract.Rarity and (anomalyKey == nil or self._rarityOf[anomalyKey] ~= contract.Rarity) then
			continue
		end
		if contract.Zone and contract.Zone ~= zone then
			continue
		end
		local state = profile.Contracts[contract.Id]
		if state == nil or state.Done then
			continue
		end
		if contract.Unique then
			if uid == nil or state.Counted[uid] then
				continue
			end
			state.Counted[uid] = true
		end
		if contract.Event == "SecureSeconds" then
			state.Progress = math.min(contract.Target, math.max(state.Progress, amount))
		else
			state.Progress = math.min(contract.Target, state.Progress + amount)
		end
		if state.Progress >= contract.Target then
			state.Done = true
			local paid =
				self.Ledger:Credit(key, contract.Reward, "Contract:" .. contract.Id, now, "Contract:" .. contract.Id)
			table.insert(
				results,
				{
					Kind = "ContractComplete",
					Id = contract.Id,
					Progress = state.Progress,
					Target = contract.Target,
					Reward = if paid then contract.Reward else 0,
				} :: Result
			)
			self:AddXp(key, contract.Xp, results)
		else
			table.insert(
				results,
				{
					Kind = "ContractProgress",
					Id = contract.Id,
					Progress = state.Progress,
					Target = contract.Target,
				} :: Result
			)
		end
	end
end

-- A wild anomaly was captured by `key`.
function Progression.Captured(self: Progression, key: any, anomalyKey: string, uid: string, now: number): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil then
		return results
	end
	if not self._captureXpPaid[uid] then
		self._captureXpPaid[uid] = true
		self:AddXp(key, self.Config.Experience.Capture[anomalyKey] or 0, results)
	end
	advance(self, key, profile, "Captured", anomalyKey, uid, 1, now, results)
	return results
end

-- `key` scanned an anomaly of this species (server-verified). First time only.
function Progression.Discovered(
	self: Progression,
	key: any,
	anomalyId: string,
	anomalyKey: string,
	now: number
): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil or profile.Discovered[anomalyId] then
		return results
	end
	profile.Discovered[anomalyId] = true
	table.insert(results, { Kind = "Discovered", Id = anomalyId } :: Result)
	self:AddXp(key, self.Config.Experience.Discovery, results)
	advance(self, key, profile, "Discovered", anomalyKey, anomalyId, 1, now, results)
	return results
end

-- `key` stored an anomaly in one of their chambers.
function Progression.Contained(self: Progression, key: any, anomalyKey: string, uid: string, now: number): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil then
		return results
	end
	if not profile.Contained[anomalyKey] then
		profile.Contained[anomalyKey] = true
		self:AddXp(key, self.Config.Experience.FirstContainment, results)
	end
	advance(self, key, profile, "Contained", anomalyKey, uid, 1, now, results)
	return results
end

-- `key` completed a maintenance interaction (only possible while a need is active).
function Progression.Maintained(self: Progression, key: any, anomalyKey: string, now: number): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile then
		advance(self, key, profile, "Maintained", anomalyKey, nil, 1, now, results)
	end
	return results
end

-- `key` arrived in exploration zone `zone` (server-checked lift travel). Each zone
-- counts once per contract (its name is the unique id).
function Progression.EnteredZone(self: Progression, key: any, zone: string, now: number): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile then
		advance(self, key, profile, "EnteredZone", nil, zone, 1, now, results, zone)
	end
	return results
end

-- `key` helped recapture escaped anomaly `uid`; ownAnomaly = it came from their own chamber.
function Progression.Recaptured(
	self: Progression,
	key: any,
	anomalyKey: string,
	uid: string,
	ownAnomaly: boolean,
	now: number
): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil then
		return results
	end
	if not ownAnomaly and not profile.Helped[uid] then
		profile.Helped[uid] = true
		self:AddXp(key, self.Config.Experience.HelpRecapture, results)
	end
	advance(self, key, profile, "Recaptured", anomalyKey, uid, 1, now, results)
	return results
end

-- Called every tick for each of `key`'s chambers: extends or resets its secure streak.
function Progression.SecureTick(
	self: Progression,
	key: any,
	chamberKey: string,
	stability: number,
	contained: boolean,
	dt: number,
	now: number
): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil then
		return results
	end
	if contained and stability > self.Config.SecureAbove then
		profile.Secure[chamberKey] = (profile.Secure[chamberKey] or 0) + dt
	else
		profile.Secure[chamberKey] = 0
		return results
	end
	advance(self, key, profile, "SecureSeconds", nil, nil, math.floor(profile.Secure[chamberKey]), now, results)
	-- Progress updates every second are noise; keep only completion and whole minutes.
	local filtered = {}
	for _, r in results do
		if r.Kind ~= "ContractProgress" or (r.Progress or 0) % 60 == 0 then
			table.insert(filtered, r)
		end
	end
	return filtered
end

-- Research income was paid to `key`: turns it into XP (ResearchPerXp credits = 1 XP).
function Progression.Researched(self: Progression, key: any, credits: number): { Result }
	local results = {}
	local profile = self._profiles[key]
	if profile == nil or credits <= 0 then
		return results
	end
	local per = self.Config.Experience.ResearchPerXp
	profile.ResearchCarry += credits
	local xp = math.floor(profile.ResearchCarry / per)
	profile.ResearchCarry -= xp * per
	self:AddXp(key, xp, results)
	return results
end

export type Snapshot = {
	Xp: number,
	Rank: number,
	RankName: string,
	RankXp: number,
	NextXp: number?,
	Discovered: { string },
	Contracts: { { Id: string, Progress: number, Target: number, Done: boolean } },
}

function Progression.Snapshot(self: Progression, key: any): Snapshot?
	local profile = self._profiles[key]
	if profile == nil then
		return nil
	end
	local ranks = self.Config.Ranks
	local rank, nextXp = Progression.rankOf(profile.Xp, ranks)
	local discovered = {}
	for id in profile.Discovered do
		table.insert(discovered, id)
	end
	table.sort(discovered)
	local contracts = {}
	for _, contract in self.Config.Contracts do
		local state = profile.Contracts[contract.Id]
		table.insert(contracts, {
			Id = contract.Id,
			Progress = math.floor(state.Progress),
			Target = contract.Target,
			Done = state.Done,
		})
	end
	return {
		Xp = profile.Xp,
		Rank = rank,
		RankName = ranks[rank].Name,
		RankXp = ranks[rank].Xp,
		NextXp = nextXp,
		Discovered = discovered,
		Contracts = contracts,
	}
end

function Progression.HasDiscovered(self: Progression, key: any, anomalyId: string): boolean
	local profile = self._profiles[key]
	return profile ~= nil and profile.Discovered[anomalyId] == true
end

return Progression
