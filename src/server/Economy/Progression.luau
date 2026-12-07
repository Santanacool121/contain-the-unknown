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
--   * no time-based resets (no daily contracts until saving exists)

local Ledger = require(script.Parent.Ledger)

export type Contract = {
	Id: string,
	Event: string,
	AnomalyKey: string?,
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
}

local Progression = {}
Progression.__index = Progression

export type Progression = typeof(setmetatable(
	{} :: {
		Config: Config,
		Ledger: Ledger.Ledger,
		_profiles: { [any]: Profile },
		_captureXpPaid: { [string]: boolean },
	},
	Progression
))

function Progression.new(config: Config, ledger: Ledger.Ledger): Progression
	return setmetatable({ Config = config, Ledger = ledger, _profiles = {}, _captureXpPaid = {} }, Progression)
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

function Progression.Open(self: Progression, key: any)
	if self._profiles[key] then
		return
	end
	local contracts = {}
	for _, contract in self.Config.Contracts do
		contracts[contract.Id] = { Progress = 0, Done = false, Counted = {} }
	end
	self._profiles[key] = {
		Xp = 0,
		Rank = 1,
		Discovered = {},
		Contained = {},
		Contracts = contracts,
		Secure = {},
		ResearchCarry = 0,
		Helped = {},
	}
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
	results: { Result }
)
	for _, contract in self.Config.Contracts do
		if contract.Event ~= event then
			continue
		end
		if contract.AnomalyKey and contract.AnomalyKey ~= anomalyKey then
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
