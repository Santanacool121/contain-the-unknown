--!strict
-- Phase 7D: world events. Every number the event system uses is here, so balancing
-- never needs a code change. Shared so the client can show names and descriptions;
-- the server alone decides when an event runs, its progress and its rewards.
--
-- Rules (EventScheduler / EventRun / EventService, see docs/ARCHITECTURE.md):
--   * at most one major event at a time, never stacked
--   * a random gap of Schedule.IntervalMin-IntervalMax seconds between events
--   * each event also has its own Cooldown after it ends
--   * every event is announced WarningTime seconds before it starts
--   * rewards only for meaningful participation (Score >= Reward.MinScore), paid once
--   * beginners (below Protection.MinRank, or still in the tutorial) are never put
--     under pressure by an event

export type Scaled = {
	Base: number, -- solo
	PerExtraPlayer: number, -- added for each further player
	Max: number,
}

export type Reward = {
	Credits: number, -- paid on success to everyone with Score >= MinScore
	Xp: number,
	PerContribution: number, -- credits per point of Score, up to MaxContributions
	MaxContributions: number,
	MinScore: number, -- meaningful participation
	FailureShare: number, -- share of Credits and Xp still paid when the event fails
}

export type Definition = {
	Id: string,
	Name: string,
	Description: string,
	Warning: string, -- announced WarningTime seconds before the start
	Weight: number, -- relative chance among eligible events
	Cooldown: number, -- seconds after this event ends before it can run again
	Duration: number, -- seconds
	MinPlayers: number,
	Color: string, -- Theme colour name for the client banner
	Reward: Reward,
	Tuning: { [string]: any },
}

local EventDefinitions = {}

EventDefinitions.Schedule = table.freeze({
	-- Gap between the end of one major event and the warning of the next.
	IntervalMin = 20 * 60,
	IntervalMax = 35 * 60,
	-- The first event after a server starts.
	FirstMin = 10 * 60,
	FirstMax = 20 * 60,
	WarningTime = 30, -- seconds of advance warning
	ResultTime = 10, -- seconds the result stays on screen
	RetryDelay = 60, -- nothing eligible: look again after this
	UpdateInterval = 1, -- seconds between event ticks and client updates
})

EventDefinitions.Protection = table.freeze({
	-- Players below this rank, or still in the tutorial, are beginners: their
	-- facility is never drained by a power failure and a crisis never brings their
	-- maintenance forward. They can still join in and earn rewards.
	MinRank = 2,
})

local function freezeDef(def: Definition): Definition
	table.freeze(def.Reward)
	table.freeze(def.Tuning)
	return table.freeze(def)
end

EventDefinitions.List = table.freeze({
	freezeDef({
		Id = "PowerFailure",
		Name = "Critical Power Failure",
		Description = "Main power is down. Restore the emergency generators in the hub before containment slips.",
		Warning = "Grid instability detected. Main power fails in {seconds} seconds.",
		Weight = 35,
		Cooldown = 45 * 60,
		Duration = 180,
		MinPlayers = 1,
		Color = "Amber",
		Reward = {
			Credits = 400,
			Xp = 50,
			PerContribution = 100,
			MaxContributions = 3,
			MinScore = 1,
			FailureShare = 0,
		},
		Tuning = {
			Generators = { Base = 3, PerExtraPlayer = 1, Max = 6 } :: Scaled,
			HoldDuration = 4, -- seconds to restore one generator
			-- Stability pressure on every contained chamber of a non-beginner facility,
			-- on top of its normal rules. It never pushes a chamber below Floor
			-- (Warning band), so a power failure alone can never cause a breach.
			DrainPerSecond = 0.8,
			Floor = 30,
			BackupPowerMultiplier = 0.35, -- Backup Power System: 65% less pressure
		},
	}),
	freezeDef({
		Id = "ContainmentCrisis",
		Name = "Containment Crisis",
		Description = "Every chamber needs attention at once. Help any facility with maintenance and recaptures.",
		Warning = "Containment telemetry is failing across the site. Crisis in {seconds} seconds.",
		Weight = 30,
		Cooldown = 40 * 60,
		Duration = 300,
		MinPlayers = 1,
		Color = "Danger",
		Reward = {
			Credits = 500,
			Xp = 70,
			PerContribution = 60,
			MaxContributions = 5,
			MinScore = 2,
			FailureShare = 0.25,
		},
		Tuning = {
			-- Maintenance actions and recaptures needed (one point each; a recapture
			-- helper earns RecapturePoints).
			Target = { Base = 3, PerExtraPlayer = 2, Max = 12 } :: Scaled,
			RecapturePoints = 2,
			-- Needs of contained chambers (non-beginner facilities) are brought forward
			-- to start within this many seconds of the crisis.
			NeedWithin = 45,
			-- During the crisis anyone may maintain another player's chamber while
			-- its owner is in the server (never store, retrieve or anything else).
			AssistOthers = true,
		},
	}),
	freezeDef({
		Id = "AnomalousSurge",
		Name = "Anomalous Surge",
		Description = "Readings spike in one exploration zone: rarer anomalies appear more often there.",
		Warning = "Anomalous readings rising in {zone}. Surge in {seconds} seconds.",
		Weight = 35,
		Cooldown = 30 * 60,
		Duration = 300,
		MinPlayers = 1,
		Color = "Info",
		Reward = {
			Credits = 300,
			Xp = 50,
			PerContribution = 80,
			MaxContributions = 4,
			MinScore = 1,
			FailureShare = 0.25,
		},
		Tuning = {
			-- Zone chosen by weight among zones at least one player in the server may enter.
			Zones = { Blackwood = 50, HollowMines = 30, SiteZero = 20 },
			-- Rarity tier weight multipliers in the surge zone. Common, Uncommon and
			-- Mythic are unchanged; zone, scanner and population limits are unchanged.
			WeightMultipliers = { Rare = 2, Epic = 2, Legendary = 1.5 },
			-- Captures needed in the surge zone.
			Target = { Base = 3, PerExtraPlayer = 1, Max = 8 } :: Scaled,
		},
	}),
	freezeDef({
		Id = "RealityCollapse",
		Name = "Reality Collapse",
		Description = "Site Zero is tearing open. Seal the tears and stabilise the field pylons.",
		Warning = "Spatial integrity failing at Site Zero. Collapse in {seconds} seconds.",
		Weight = 10,
		Cooldown = 90 * 60,
		Duration = 480,
		MinPlayers = 1,
		Color = "Danger",
		Reward = {
			Credits = 1500,
			Xp = 200,
			PerContribution = 150,
			MaxContributions = 6,
			MinScore = 2,
			FailureShare = 0.25,
		},
		Tuning = {
			-- Scaled by the number of players who may enter Site Zero.
			Tears = { Base = 3, PerExtraPlayer = 2, Max = 9 } :: Scaled,
			Pylons = { Base = 2, PerExtraPlayer = 1, Max = 5 } :: Scaled,
			TearHold = 3,
			PylonHold = 5,
			-- Collapse strikes: a ring appears under a player in Site Zero, then lands.
			StrikeInterval = 9, -- seconds between waves
			StrikeWarning = 2.5, -- seconds the ring shows before it lands
			StrikeRadius = 9,
			StrikeDamage = 20,
			StrikeTargetsMax = 3, -- at most this many rings per wave (one per player)
		},
	}),
})

local byId: { [string]: Definition } = {}
for _, def in EventDefinitions.List do
	byId[def.Id] = def
end

function EventDefinitions.get(id: string): Definition?
	return byId[id]
end

-- Value of a Scaled spec for `players` players (at least 1).
function EventDefinitions.scaled(spec: Scaled, players: number): number
	local extra = math.max(0, math.floor(players) - 1)
	return math.min(spec.Max, spec.Base + spec.PerExtraPlayer * extra)
end

-- Fills {seconds} and {zone} in a warning text.
function EventDefinitions.format(text: string, values: { [string]: any }): string
	return (
		string.gsub(text, "{(%w+)}", function(name: string)
			local value = values[name]
			return if value ~= nil then tostring(value) else "{" .. name .. "}"
		end)
	)
end

return table.freeze(EventDefinitions)
