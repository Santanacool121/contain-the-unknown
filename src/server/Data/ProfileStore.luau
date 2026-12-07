--!strict
-- Loading and saving profiles with a session lock. Engine-free: the DataStore, the
-- clock, waiting and the request budget are injected, so every rule is unit-tested
-- against MemoryStore (including failures and two servers racing).
--
-- Every read-modify-write is one UpdateAsync, so it is atomic per key:
--
--   Load(userId, session)
--     missing key        -> a new profile, locked to `session`           ("New")
--     not a table / bad  -> nothing written                               ("Corrupt")
--     newer schema       -> nothing written                               ("NewerVersion")
--     locked by another session and the lock is fresh -> wait and retry, then ("Locked")
--     otherwise          -> migrated + reconciled, lock taken             ("Loaded")
--   Save(userId, session, data, release)
--     only if the stored lock still belongs to `session`; otherwise nothing is
--     written ("LockLost"), so a stale server can never overwrite newer progress.
--     `release` clears the lock (player left / server closing).
--
-- Request errors are retried with exponential backoff; before each request the
-- store waits (bounded) for DataStore request budget. A load that keeps failing
-- returns "Failed" and never creates a fresh profile over existing data.

local DataConfig = require(script.Parent.DataConfig)
local ProfileSchema = require(script.Parent.ProfileSchema)

export type Store = {
	UpdateAsync: (self: any, key: string, transform: (any, any) -> any) -> any,
}

export type Deps = {
	Store: Store,
	Now: () -> number, -- os.time()
	Sleep: (seconds: number) -> (),
	Budget: (() -> number)?, -- UpdateAsync requests available right now
	Log: ((level: string, message: string) -> ())?,
	Catalog: ProfileSchema.Catalog,
	Config: typeof(DataConfig)?,
}

export type LoadStatus = "New" | "Loaded" | "Locked" | "Corrupt" | "NewerVersion" | "Failed"
export type SaveStatus = "Saved" | "LockLost" | "Failed"

local ProfileStore = {}
ProfileStore.__index = ProfileStore

export type ProfileStore = typeof(setmetatable({} :: { Deps: Deps, Config: typeof(DataConfig) }, ProfileStore))

function ProfileStore.new(deps: Deps): ProfileStore
	return setmetatable({ Deps = deps, Config = deps.Config or DataConfig }, ProfileStore)
end

function ProfileStore.keyOf(self: ProfileStore, userId: number): string
	return self.Config.KeyPrefix .. tostring(userId)
end

local function log(self: ProfileStore, level: string, message: string)
	local fn = self.Deps.Log
	if fn then
		fn(level, message)
	end
end

-- Waits (bounded) until the DataStore budget allows one more request.
local function awaitBudget(self: ProfileStore)
	local budget = self.Deps.Budget
	if budget == nil then
		return
	end
	local waited = 0
	while budget() < 1 and waited < self.Config.BudgetWait do
		self.Deps.Sleep(1)
		waited += 1
	end
end

-- Runs one UpdateAsync with retries. `transform` may be called several times by the
-- engine; it reports its outcome through the returned table. Returns ok, error.
local function update(self: ProfileStore, key: string, transform: (any) -> any): (boolean, string?)
	local config = self.Config
	local lastError: string? = nil
	for attempt = 1, config.MaxAttempts do
		awaitBudget(self)
		local ok, err = pcall(function()
			self.Deps.Store:UpdateAsync(key, function(old: any)
				return transform(old)
			end)
		end)
		if ok then
			return true
		end
		lastError = tostring(err)
		log(self, "Warn", `DataStore request for {key} failed (attempt {attempt}/{config.MaxAttempts}): {lastError}`)
		if attempt < config.MaxAttempts then
			self.Deps.Sleep(math.min(config.BackoffMax, config.BackoffBase * 2 ^ (attempt - 1)))
		end
	end
	return false, lastError
end

local function lockIsFresh(self: ProfileStore, lock: any, session: string, now: number): boolean
	return typeof(lock) == "table"
		and lock.Session ~= session
		and typeof(lock.Time) == "number"
		and now - lock.Time < self.Config.LockTimeout
end

-- Loads and locks a profile. Returns (profile, status, fixes).
function ProfileStore.Load(
	self: ProfileStore,
	userId: number,
	session: string
): ({ [string]: any }?, LoadStatus, ProfileSchema.Report?)
	local key = self:keyOf(userId)
	local catalog = self.Deps.Catalog
	for lockAttempt = 0, self.Config.LockRetries do
		local result: { Status: LoadStatus?, Data: any, Fixes: any } = {}
		local ok = update(self, key, function(old: any)
			local now = self.Deps.Now()
			result.Status, result.Data, result.Fixes = nil, nil, nil
			if old == nil then
				local fresh = ProfileSchema.default()
				fresh.Lock = { Session = session, Time = now }
				result.Status, result.Data = "New", fresh
				return fresh
			end
			local migrated, reason = ProfileSchema.migrate(old)
			if migrated == nil then
				result.Status = if reason == "NewerVersion" then "NewerVersion" else "Corrupt"
				return nil -- cancel: never overwrite data we cannot read
			end
			if lockIsFresh(self, migrated.Lock, session, now) then
				result.Status = "Locked"
				return nil
			end
			local clean, fixes = ProfileSchema.reconcile(migrated, catalog)
			clean.Lock = { Session = session, Time = now }
			result.Status, result.Data, result.Fixes = "Loaded", clean, fixes
			return clean
		end)
		if not ok then
			return nil, "Failed"
		end
		if result.Status == "Locked" and lockAttempt < self.Config.LockRetries then
			log(self, "Info", `{key} is locked by another session; retrying`)
			self.Deps.Sleep(self.Config.LockRetryDelay)
			continue
		end
		if result.Status == "New" or result.Status == "Loaded" then
			return result.Data, result.Status :: LoadStatus, result.Fixes
		end
		return nil, (result.Status or "Failed") :: LoadStatus
	end
	return nil, "Locked"
end

-- Writes `data` if `session` still owns the lock. Returns (ok, status).
function ProfileStore.Save(
	self: ProfileStore,
	userId: number,
	session: string,
	data: { [string]: any },
	release: boolean
): (boolean, SaveStatus)
	local key = self:keyOf(userId)
	local status: SaveStatus? = nil
	local ok = update(self, key, function(old: any)
		local now = self.Deps.Now()
		status = nil
		if typeof(old) ~= "table" or typeof(old.Lock) ~= "table" or old.Lock.Session ~= session then
			status = "LockLost" -- another session took over (or the data is gone): do not write
			return nil
		end
		local out = table.clone(data)
		out.Version = ProfileSchema.Version
		out.SavedAt = now
		out.SaveCount = (if typeof(old.SaveCount) == "number" then old.SaveCount else 0) + 1
		out.Lock = if release then nil else { Session = session, Time = now }
		status = "Saved"
		return out
	end)
	if not ok then
		return false, "Failed"
	end
	if status == "LockLost" then
		log(self, "Warn", `{key}: session lock lost; save skipped so newer progress is kept`)
	end
	return status == "Saved", status or "Failed"
end

return ProfileStore
