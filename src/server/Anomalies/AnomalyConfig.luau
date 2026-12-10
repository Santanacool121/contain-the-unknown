--!strict
-- Server-side tuning for anomaly spawning and the AI scheduler.
-- Per-anomaly numbers live in Shared/Anomalies/AnomalyDefinitions.

local AnomalyConfig = {
	-- AI scheduler: the loop runs every TickInterval; each anomaly decides only every
	-- Definition.ThinkInterval (near players) or DormantThinkInterval (nobody near).
	-- Movement between decisions is done by physics constraints, not per-frame code.
	TickInterval = 0.2,
	DormantThinkInterval = 1.0,
	ActivationRange = 150, -- studs: anomalies farther than this from every player are dormant

	-- Obstacle avoidance (Anomalies/Steering): a sphere this size is cast ahead of
	-- the anomaly at least this high above the ground, once per decision.
	SteerRadius = 1.4,
	SteerHeight = 2.2,

	-- Spawning (per zone).
	SpawnInterval = 3, -- seconds between spawn checks (one spawn per check at most)
	MaxActive = 6, -- hard cap on anomalies alive in the zone
	-- Per-zone overrides of MaxActive (Phase 7B). Echo decoys never count.
	ZoneMaxActive = { HollowMines = 5, SiteZero = 5 } :: { [string]: number },
	-- Chance of each rarity tier per spawn, shared out among the eligible species of
	-- that tier (so adding a species to a tier never makes the tier more common).
	-- Epic: the Echo and the Colossus (Hollow Mines). Legendary: the Eclipse and Mythic:
	-- the Unknown (Site Zero only, Phase 7C); the Unknown is rarer still through its
	-- own Spawn.Conditions (Chance, MinZonePlayers, MinDepth).
	RarityWeights = { Common = 70, Uncommon = 22, Rare = 8, Epic = 3, Legendary = 1, Mythic = 0.3 },
	PointCooldown = 30, -- seconds a spawn point rests after use

	-- Phase 7E (approved R3/R4, docs/BALANCE_REPORT.md): Legendary and Mythic respawn
	-- cooldowns count only eligible exploration time (ZonePresence below), run faster
	-- with more eligible players in the zone, and start part-way on a new server.
	ActiveCooldown = table.freeze({
		Tiers = table.freeze({ Legendary = true, Mythic = true }),
		PerExtraPlayer = 1,
		MaxScale = 8,
		Jitter = 0.2,
		InitialMin = 0.5,
		InitialMax = 1.0,
		MaxStep = 10,
	}),
	-- Who counts as an eligible explorer (Anomalies/ZonePresence).
	Presence = table.freeze({
		MinDwell = 30,
		ActivityWindow = 120,
		MinTravel = 24,
		SampleEvery = 5,
	}),

	-- Cleanup.
	IdleDespawnAfter = 120, -- dormant this long -> removed (frees the slot for a fresh spawn)
	EmptyZoneDespawnAfter = 60, -- zone empty of players this long -> every anomaly removed
	CapturedRemoveDelay = 0.8, -- seconds a captured anomaly stays for the client effect
}

return table.freeze(AnomalyConfig)
