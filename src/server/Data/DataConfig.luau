--!strict
-- Persistent player data settings (Phase 6). Server only.
--
-- Namespaces (Data/StoreChoice): Studio always uses the development store. A live
-- server uses the production store only when its PlaceId is listed in
-- ProductionPlaceIds; every other live server (the private alpha, Phase 7E) uses the
-- alpha store. Test places and Studio can never read or write real player data, and
-- alpha testers never share profiles with Studio sessions.

return table.freeze({
	-- DataStore names. Bump the suffix only for a deliberate, documented data reset.
	StoreNames = table.freeze({
		Development = "CTU_Players_DEV_v1",
		Alpha = "CTU_Players_ALPHA_v1",
		Production = "CTU_Players_PROD_v1",
	}),
	-- Places allowed to use the production store (fill in when the game is published).
	ProductionPlaceIds = table.freeze({} :: { number }),
	KeyPrefix = "Player_",

	-- Saving
	AutosaveInterval = 120, -- seconds between saves of each player's profile
	AutosaveSpread = 4, -- seconds between consecutive players in one autosave round
	-- Phase 7F: early saves after irreversible actions (Transfer to the Archive).
	-- See Data/PrioritySave for the budget reasoning.
	PrioritySave = table.freeze({ Delay = 5, MinInterval = 30, MinBudget = 20 }),

	-- Session lock: a profile is owned by one server session at a time. A lock that
	-- has not been refreshed for LockTimeout seconds is stale (that server crashed).
	LockTimeout = 600,
	LockRetries = 4, -- extra load attempts while another session holds the lock
	LockRetryDelay = 5, -- seconds between them (a leaving server is usually saving)

	-- Retries for failed DataStore requests: BackoffBase * 2^(attempt-1), capped.
	MaxAttempts = 5,
	BackoffBase = 1,
	BackoffMax = 16,

	-- Request budget: wait up to BudgetWait seconds for budget before a request.
	BudgetWait = 10,

	-- Graceful shutdown: how long BindToClose waits for the last saves.
	ShutdownTimeout = 25,

	-- Validation limits
	MaxBalance = 1e12,
	MaxXp = 1e9,
	MaxHelped = 50, -- recaptures helped remembered (uids) for the XP rule
	MaxItems = 16, -- captured anomalies kept in a profile (more than any capacity)
})
