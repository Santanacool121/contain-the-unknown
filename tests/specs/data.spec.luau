--!nonstrict
-- Phase 6 saved data: the profile schema (defaults, migrations, reconciliation),
-- the session-locked ProfileStore against the in-memory DataStore mock, moving a
-- profile in and out of the game managers (ProfileSections), offline containment
-- (OfflineRules) and the tutorial steps. No engine, no real DataStore.

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local DataConfig = rt:require(SERVER .. ".Data.DataConfig")
	local Schema = rt:require(SERVER .. ".Data.ProfileSchema")
	local ProfileStore = rt:require(SERVER .. ".Data.ProfileStore")
	local MemoryStore = rt:require(SERVER .. ".Data.MemoryStore")
	local Sections = rt:require(SERVER .. ".Data.ProfileSections")
	local OfflineRules = rt:require(SERVER .. ".Data.OfflineRules")
	local Ledger = rt:require(SERVER .. ".Economy.Ledger")
	local Upgrades = rt:require(SERVER .. ".Economy.Upgrades")
	local Progression = rt:require(SERVER .. ".Economy.Progression")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local ContainmentManager = rt:require(SERVER .. ".Containment.ContainmentManager")
	local Tutorial = rt:require(SERVER .. ".Onboarding.Tutorial")

	local BLOB, WATCHER, VOID = "CTU-001", "CTU-002", "CTU-003"
	local catalog = Schema.catalog()

	-- A ProfileStore over a MemoryStore with a controllable clock; sleeps are recorded.
	local function newStore(mem)
		local clock = { t = 1000, sleeps = {}, budget = nil }
		mem = mem or MemoryStore.new()
		local store = ProfileStore.new({
			Store = mem,
			Now = function()
				return clock.t
			end,
			Sleep = function(s)
				table.insert(clock.sleeps, s)
				clock.t += s
			end,
			Budget = function()
				return if clock.budget then clock.budget() else 100
			end,
			Catalog = catalog,
		})
		return store, mem, clock
	end

	-- One "server": the pure managers, as the services hold them. Facilities 1-3 have
	-- chambers A and B; everyone owns facility `owners[id]`.
	local function newServer()
		local owners = {}
		local world = {
			isOwner = function(key, id)
				return owners[id] == key
			end,
			distanceTo = function()
				return 3
			end,
			isHome = function()
				return true
			end,
			canBreach = function()
				return true
			end,
			keyOf = function(anomalyId)
				local def = Defs.get(anomalyId)
				return def and def.Key
			end,
			random = function(min)
				return min
			end,
		}
		local ledger = Ledger.new(EconomyConfig)
		local inventory = CaptureInventory.new(catalog.DefaultCapacity)
		local manager = ContainmentManager.new(world, inventory, ContainmentConfig)
		for id = 1, 3 do
			manager:AddFacility(id, { "A", "B" })
		end
		return {
			Owners = owners,
			Parts = {
				Ledger = ledger,
				Upgrades = Upgrades.new(EconomyConfig.Upgrades, ledger),
				Progression = Progression.new(EconomyConfig, ledger),
				Inventory = inventory,
				Containment = manager,
			},
		}
	end

	local AT_HOME = { HasFacility = true, AtFacility = true }

	-- Joins `player` (plain table, UserId) to `server` on facility `facilityId` with
	-- the profile `data` (already loaded).
	local function join(server, player, data, facilityId)
		server.Owners[facilityId] = player
		Sections.applyAccount(server.Parts, player, data, 0)
		return Sections.applyChambers(server.Parts, facilityId, data.Chambers, 0)
	end

	local function leave(server, player, data, facilityId)
		local out = Sections.export(server.Parts, player, data, facilityId)
		server.Parts.Ledger:Close(player)
		server.Parts.Upgrades:Clear(player)
		server.Parts.Progression:Close(player)
		server.Parts.Inventory:Clear(player)
		server.Parts.Containment:ClearFacility(facilityId)
		server.Owners[facilityId] = nil
		return out
	end

	---------------------------------------------------------------------------
	Test.describe("Profile schema", function()
		Test.it("has a complete, valid default profile", function()
			local d = Schema.default()
			Test.eq(d.Version, Schema.Version)
			Test.eq(d.Economy.Balance, EconomyConfig.StartingBalance)
			Test.eq(d.Inventory.Capacity, catalog.DefaultCapacity)
			Test.eq(d.Tutorial.Step, 1)
			Test.eq(d.Settings.HudScale, 1)
			local clean, fixes = Schema.reconcile(d, catalog)
			Test.eq(#fixes, 0, "a default profile needs no repairs")
			Test.eq(clean.Economy.Balance, d.Economy.Balance)
		end)

		Test.it("never stores a plot or facility id", function()
			local d = Schema.default()
			for key in d do
				Test.falsy(string.find(string.lower(key), "plot") or string.find(string.lower(key), "facility"), key)
			end
		end)

		Test.it("migrates an unversioned (version 0) profile", function()
			local data, reason = Schema.migrate({ Balance = 1234, Owned = { "ImprovedScanner" } })
			Test.eq(reason, nil)
			Test.eq(data.Version, 1)
			Test.eq(data.Economy.Balance, 1234)
			Test.eq(data.Economy.Owned[1], "ImprovedScanner")
		end)

		Test.it("runs migrations in order and reports gaps and failures", function()
			local steps = {
				[1] = function(old)
					return { Version = 1, A = old.A or 0 }
				end,
				[2] = function(old)
					return { Version = 2, A = old.A + 1, B = true }
				end,
			}
			local data = Schema.migrate({ A = 5 }, steps, 2)
			Test.eq(data.Version, 2)
			Test.eq(data.A, 6)
			Test.truthy(data.B)
			local _, gap = Schema.migrate({ Version = 1 }, { [1] = steps[1] }, 3)
			Test.eq(gap, "MissingMigration")
			local _, bad = Schema.migrate({ Version = 0 }, {
				[1] = function()
					error("boom")
				end,
			}, 1)
			Test.eq(bad, "Corrupt")
		end)

		Test.it("refuses corrupt and newer data instead of guessing", function()
			Test.eq(select(2, Schema.migrate("garbage")), "Corrupt")
			Test.eq(select(2, Schema.migrate(42)), "Corrupt")
			Test.eq(select(2, Schema.migrate({ Version = "1" })), "Corrupt")
			Test.eq(select(2, Schema.migrate({ Version = -1 })), "Corrupt")
			Test.eq(select(2, Schema.migrate({ Version = Schema.Version + 1 })), "NewerVersion")
		end)

		Test.it("repairs wrong types, unknown ids and out-of-range numbers", function()
			local clean, fixes = Schema.reconcile({
				Version = 1,
				Economy = {
					Balance = -50,
					Earned = 0 / 0,
					Once = { "X", "X", 5 },
					Owned = { "Nope", "ImprovedScanner" },
				},
				Research = { Xp = 1e20, Discovered = { BLOB, "CTU-999" }, Contained = { "Blob", "Dragon" } },
				Inventory = { Capacity = 999, Items = { { Uid = "U1", AnomalyId = "CTU-999" }, "bad" } },
				Chambers = { A = { Uid = "U2", AnomalyId = BLOB, Stability = 400 }, Z = { Uid = "U3" } },
				Tutorial = { Step = 99, Done = "yes" },
				Settings = { HudScale = 9, ReduceMotion = 1 },
			}, catalog)
			Test.eq(clean.Economy.Balance, 0)
			Test.eq(clean.Economy.Earned, 0)
			Test.eq(table.concat(clean.Economy.Once, ","), "X")
			Test.eq(table.concat(clean.Economy.Owned, ","), "ImprovedScanner")
			Test.eq(clean.Research.Xp, DataConfig.MaxXp)
			Test.eq(table.concat(clean.Research.Discovered, ","), BLOB)
			Test.eq(table.concat(clean.Research.Contained, ","), "Blob")
			Test.eq(clean.Inventory.Capacity, catalog.MaxCapacity)
			Test.eq(#clean.Inventory.Items, 0)
			Test.eq(clean.Chambers.A.Stability, 100)
			Test.eq(clean.Chambers.A.State, "Contained")
			Test.eq(clean.Chambers.Z, nil)
			Test.eq(clean.Tutorial.Step, Schema.TutorialSteps + 1)
			Test.eq(clean.Tutorial.Done, false)
			Test.eq(clean.Settings.HudScale, 1.3)
			Test.eq(clean.Settings.ReduceMotion, false)
			Test.truthy(#fixes > 0, "repairs are reported")
		end)

		Test.it("keeps each anomaly uid once in the whole profile", function()
			local clean = Schema.reconcile({
				Version = 1,
				Chambers = {
					A = { Uid = "U1", AnomalyId = BLOB, Stability = 80 },
					B = { Uid = "U1", AnomalyId = BLOB, Stability = 80 },
				},
				Inventory = {
					Items = {
						{ Uid = "U1", AnomalyId = BLOB },
						{ Uid = "U2", AnomalyId = WATCHER },
						{ Uid = "U2", AnomalyId = WATCHER },
					},
				},
			}, catalog)
			Test.truthy(clean.Chambers.A)
			Test.eq(clean.Chambers.B, nil, "second chamber with the same uid dropped")
			Test.eq(#clean.Inventory.Items, 1, "inventory copies of chamber / repeated uids dropped")
			Test.eq(clean.Inventory.Items[1].Uid, "U2")
		end)

		Test.it("keeps completed contracts paid exactly once", function()
			local clean = Schema.reconcile({
				Version = 1,
				Economy = { Balance = 900, Once = {} },
				Research = { Contracts = { CaptureBlobs = { Progress = 3, Done = false }, Bogus = { Progress = 1 } } },
			}, catalog)
			local c = clean.Research.Contracts.CaptureBlobs
			Test.truthy(c.Done, "reaching the target means done")
			Test.eq(c.Progress, 3)
			Test.truthy(table.find(clean.Economy.Once, "Contract:CaptureBlobs"), "reward id restored")
			Test.eq(clean.Research.Contracts.Bogus, nil)
		end)

		Test.it("validates one setting change at a time", function()
			Test.eq(Schema.cleanSetting("HudScale", 1.12), 1.1)
			Test.eq(Schema.cleanSetting("HudScale", 0.1), 0.8)
			Test.eq(Schema.cleanSetting("HudScale", 0 / 0), nil)
			Test.eq(Schema.cleanSetting("HudScale", true), nil)
			Test.eq(Schema.cleanSetting("ReduceMotion", true), true)
			Test.eq(Schema.cleanSetting("Balance", 1e9), nil)
			Test.eq(Schema.cleanSetting(nil, 1), nil)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Profile store", function()
		Test.it("creates a new locked profile for a first-time player", function()
			local store, mem = newStore()
			local data, status = store:Load(1, "S1")
			Test.eq(status, "New")
			Test.eq(data.Economy.Balance, EconomyConfig.StartingBalance)
			local raw = mem:Peek("Player_1")
			Test.eq(raw.Lock.Session, "S1")
		end)

		Test.it("saves and loads a profile unchanged", function()
			local store = newStore()
			local data = store:Load(7, "S1")
			data.Economy.Balance = 4321
			data.Economy.Owned = { "ImprovedScanner" }
			data.Inventory.Items = { { Uid = "A1", AnomalyId = BLOB, CapturedAt = 5 } }
			data.Tutorial.Step = 6
			Test.eq(select(2, store:Save(7, "S1", data, true)), "Saved")
			local again, status = store:Load(7, "S2")
			Test.eq(status, "Loaded")
			Test.eq(again.Economy.Balance, 4321)
			Test.eq(again.Economy.Owned[1], "ImprovedScanner")
			Test.eq(again.Inventory.Items[1].Uid, "A1")
			Test.eq(again.Tutorial.Step, 6)
			Test.eq(again.SaveCount, 1)
		end)

		Test.it("migrates stored old-format data on load", function()
			local store, mem = newStore()
			mem:Poke("Player_3", { Balance = 2500 })
			local data, status = store:Load(3, "S1")
			Test.eq(status, "Loaded")
			Test.eq(data.Economy.Balance, 2500)
			Test.eq(mem:Peek("Player_3").Version, Schema.Version)
		end)

		Test.it("never overwrites corrupt or newer data", function()
			local store, mem = newStore()
			mem:Poke("Player_4", "not a table")
			local data, status = store:Load(4, "S1")
			Test.eq(data, nil)
			Test.eq(status, "Corrupt")
			Test.eq(mem:Peek("Player_4"), "not a table", "left untouched")
			mem:Poke("Player_5", { Version = Schema.Version + 1, Economy = { Balance = 1 } })
			data, status = store:Load(5, "S1")
			Test.eq(status, "NewerVersion")
			Test.eq(mem:Peek("Player_5").Version, Schema.Version + 1)
		end)

		Test.it("fails safely, never creating a fresh profile, when the store is down", function()
			local store, mem, clock = newStore()
			local data = store:Load(6, "S1")
			data.Economy.Balance = 9999
			store:Save(6, "S1", data, true)
			mem:FailNext(DataConfig.MaxAttempts)
			local loaded, status = store:Load(6, "S2")
			Test.eq(loaded, nil)
			Test.eq(status, "Failed")
			Test.eq(mem:Peek("Player_6").Economy.Balance, 9999, "existing data kept")
			Test.eq(mem:Peek("Player_6").Lock, nil, "no lock taken")
			Test.eq(#clock.sleeps, DataConfig.MaxAttempts - 1)
		end)

		Test.it("retries failed requests with exponential backoff", function()
			local store, mem, clock = newStore()
			mem:FailNext(3)
			local data, status = store:Load(8, "S1")
			Test.truthy(data)
			Test.eq(status, "New")
			Test.eq(table.concat(clock.sleeps, ","), "1,2,4")
			mem:FailNext(DataConfig.MaxAttempts - 1)
			clock.sleeps = {}
			Test.eq(select(2, store:Save(8, "S1", data, false)), "Saved")
			Test.eq(table.concat(clock.sleeps, ","), "1,2,4,8")
		end)

		Test.it("caps the backoff delay", function()
			local store, mem, clock = newStore()
			store.Config = table.clone(DataConfig)
			store.Config.MaxAttempts = 8
			mem:FailNext(7)
			store:Load(9, "S1")
			Test.eq(table.concat(clock.sleeps, ","), "1,2,4,8,16,16,16")
		end)

		Test.it("waits for request budget before each request", function()
			local store, _, clock = newStore()
			local calls = 0
			clock.budget = function()
				calls += 1
				return if calls <= 3 then 0 else 5
			end
			local _, status = store:Load(10, "S1")
			Test.eq(status, "New")
			Test.eq(table.concat(clock.sleeps, ","), "1,1,1", "waited for budget")
			clock.budget = function()
				return 0
			end
			clock.sleeps = {}
			store:Load(11, "S1")
			Test.eq(#clock.sleeps, DataConfig.BudgetWait, "waits are bounded")
		end)

		Test.it("locks a profile to one session at a time", function()
			local store, mem, clock = newStore()
			store:Load(12, "ServerA")
			local data, status = store:Load(12, "ServerB")
			Test.eq(data, nil)
			Test.eq(status, "Locked")
			Test.eq(#clock.sleeps, DataConfig.LockRetries, "retried while the lock was held")
			Test.eq(mem:Peek("Player_12").Lock.Session, "ServerA")
		end)

		Test.it("gets the profile once the other session releases it", function()
			local store, mem = newStore()
			local data = store:Load(13, "ServerA")
			data.Economy.Balance = 777
			local releasedAfter = 2
			mem.BeforeTransform = function()
				releasedAfter -= 1
				if releasedAfter == 0 then
					local raw = mem:Peek("Player_13")
					raw.Lock = nil -- ServerA's leave save finished
					raw.Economy.Balance = 777
					mem:Poke("Player_13", raw)
				end
			end
			local loaded, status = store:Load(13, "ServerB")
			Test.eq(status, "Loaded")
			Test.eq(loaded.Economy.Balance, 777, "sees the released, newest data")
		end)

		Test.it("takes over a stale lock from a crashed server", function()
			local store, _, clock = newStore()
			store:Load(14, "Crashed")
			clock.t += DataConfig.LockTimeout + 1
			local _, status = store:Load(14, "Fresh")
			Test.eq(status, "Loaded")
		end)

		Test.it("stops a stale session from overwriting newer progress", function()
			local store, mem, clock = newStore()
			local old = store:Load(15, "Old")
			clock.t += DataConfig.LockTimeout + 1
			local new = store:Load(15, "New")
			new.Economy.Balance = 5000
			store:Save(15, "New", new, false)
			old.Economy.Balance = 1
			local ok, status = store:Save(15, "Old", old, true)
			Test.falsy(ok)
			Test.eq(status, "LockLost")
			Test.eq(mem:Peek("Player_15").Economy.Balance, 5000, "newer progress kept")
			Test.eq(mem:Peek("Player_15").Lock.Session, "New")
		end)

		Test.it("checks the lock inside the atomic update (concurrent sessions)", function()
			local store, mem = newStore()
			local data = store:Load(16, "A")
			-- Another server takes the profile between our read and our write.
			mem.BeforeTransform = function()
				local raw = mem:Peek("Player_16")
				raw.Lock = { Session = "B", Time = 1000 }
				raw.Economy.Balance = 12345
				mem:Poke("Player_16", raw)
			end
			data.Economy.Balance = 1
			Test.eq(select(2, store:Save(16, "A", data, false)), "LockLost")
			Test.eq(mem:Peek("Player_16").Economy.Balance, 12345)
		end)

		Test.it("releases the lock when the player leaves, refreshes it on autosave", function()
			local store, mem, clock = newStore()
			local data = store:Load(17, "A")
			clock.t += 300
			store:Save(17, "A", data, false)
			Test.eq(mem:Peek("Player_17").Lock.Time, clock.t, "autosave refreshes the lock")
			store:Save(17, "A", data, true)
			Test.eq(mem:Peek("Player_17").Lock, nil)
			Test.eq(select(2, store:Load(17, "B")), "Loaded", "the next server gets it at once")
		end)

		Test.it("does not save for a session that never held the lock", function()
			local store, mem = newStore()
			local ok, status = store:Save(18, "Nobody", Schema.default(), true)
			Test.falsy(ok)
			Test.eq(status, "LockLost")
			Test.eq(mem:Peek("Player_18"), nil)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Saved progress", function()
		-- A player who has done a bit of everything on facility 1.
		local function playedProfile()
			local server = newServer()
			local p = { Name = "P", UserId = 1 }
			local data = Schema.default()
			join(server, p, data, 1)
			local parts = server.Parts
			parts.Ledger:Credit(p, 20000, "Test", 0)
			Test.truthy(parts.Upgrades:Buy(p, "ImprovedScanner", AT_HOME, 0))
			Test.truthy(parts.Upgrades:Buy(p, "InventoryExpansion", AT_HOME, 0))
			parts.Inventory:SetCapacity(p, parts.Upgrades:Effects(p).Capacity)
			for i = 1, 3 do
				parts.Progression:Captured(p, "Blob", "B" .. i, 0)
			end
			parts.Progression:Discovered(p, "CTU-002", "Watcher", 0)
			Test.truthy(parts.Inventory:Add(p, { Uid = "B1", AnomalyId = BLOB, CapturedAt = 1 }))
			Test.truthy(parts.Inventory:Add(p, { Uid = "W1", AnomalyId = WATCHER, CapturedAt = 2 }))
			Test.truthy(parts.Containment:Store(p, 1, "A", "B1", 0))
			parts.Containment:DebugSet(1, "A", 63.27, false, 0)
			return server, p, data
		end

		Test.it("keeps credits, lifetime earnings, upgrades, contracts and items", function()
			local server, p, data = playedProfile()
			local balance = server.Parts.Ledger:Balance(p)
			local earned = server.Parts.Ledger:Earned(p)
			local saved = leave(server, p, data, 1)
			local store = newStore()
			store:Load(1, "S1")
			store:Save(1, "S1", saved, true)
			local loaded = store:Load(1, "S2")

			local other = newServer()
			join(other, p, loaded, 2)
			local parts = other.Parts
			Test.eq(parts.Ledger:Balance(p), balance)
			Test.eq(parts.Ledger:Earned(p), earned)
			Test.truthy(parts.Upgrades:Owns(p, "ImprovedScanner"))
			Test.truthy(parts.Upgrades:Owns(p, "InventoryExpansion"))
			Test.eq(parts.Inventory:CapacityOf(p), parts.Upgrades:Effects(p).Capacity)
			local snap = parts.Progression:Snapshot(p)
			Test.truthy(table.find(snap.Discovered, "CTU-002"))
			local items = parts.Inventory:Get(p)
			Test.eq(#items, 1)
			Test.eq(items[1].Uid, "W1")
		end)

		Test.it("Phase 7F: keeps an archive transfer after save and rejoin, never the specimen", function()
			local server, p, data = playedProfile()
			Test.truthy(server.Parts.Inventory:Archive(p, "W1"), "archived")
			Test.truthy(server.Parts.Progression:RecordStat(p, WATCHER, "Archived"))
			local saved = leave(server, p, data, 1)
			local store = newStore()
			store:Load(1, "S1")
			store:Save(1, "S1", saved, true)
			local loaded = store:Load(1, "S2")
			Test.eq(#loaded.Inventory.Items, 0, "the archived specimen is not saved")
			Test.eq(loaded.Research.Stats[WATCHER].Archived, 1, "archive count saved")
			Test.truthy(table.find(loaded.Research.Discovered, WATCHER), "discovery kept")
			local other = newServer()
			join(other, p, loaded, 2)
			Test.eq(#other.Parts.Inventory:Get(p), 0)
			Test.eq(other.Parts.Progression:Stats(p)[WATCHER].Archived, 1)
		end)

		Test.it("Phase 7F: a crash before the save restores the specimen, but pays nothing", function()
			-- The last write before the archive is what a crashed server leaves behind.
			local server, p, data = playedProfile()
			local before = Sections.export(server.Parts, p, data, 1)
			local balance = server.Parts.Ledger:Balance(p)
			Test.truthy(server.Parts.Inventory:Archive(p, "W1"))
			Test.eq(server.Parts.Ledger:Balance(p), balance, "archive pays nothing")
			local clean = Schema.reconcile(before, catalog)
			Test.eq(#clean.Inventory.Items, 1, "rolled back to the last save (KNOWN_ISSUES #66)")
			Test.eq(clean.Economy.Balance, balance, "no credits gained either way")
		end)

		Test.it("Phase 7F: keeps chambers E and F, the new upgrades and Applied Research", function()
			local server = newServer()
			server.Parts.Containment:AddFacility(4, { "A", "B", "C", "D", "E", "F" })
			local p = { Name = "P", UserId = 4 }
			local data = Schema.default()
			join(server, p, data, 4)
			local parts = server.Parts
			parts.Ledger:Credit(p, 1e7, "Test", 0)
			for _, id in
				{
					"ThirdChamber",
					"FourthChamber",
					"FifthChamber",
					"SixthChamber",
					"InventoryExpansion",
					"InventoryExpansion2",
					"ImprovedScanner",
					"AdvancedScanner",
					"QuantumScanner",
					"AppliedResearch1",
					"AppliedResearch2",
				}
			do
				Test.truthy(parts.Upgrades:Buy(p, id, AT_HOME, 0), id)
			end
			parts.Inventory:SetCapacity(p, parts.Upgrades:Effects(p).Capacity)
			Test.truthy(parts.Inventory:Add(p, { Uid = "E1", AnomalyId = BLOB, CapturedAt = 1 }))
			Test.truthy(parts.Inventory:Add(p, { Uid = "F1", AnomalyId = BLOB, CapturedAt = 2 }))
			Test.truthy(parts.Containment:Store(p, 4, "E", "E1", 0))
			Test.truthy(parts.Containment:Store(p, 4, "F", "F1", 0))
			local saved = leave(server, p, data, 4)
			local store = newStore()
			store:Load(4, "S1")
			store:Save(4, "S1", saved, true)
			local loaded = store:Load(4, "S2")
			Test.eq(loaded.Chambers.E.Uid, "E1")
			Test.eq(loaded.Chambers.F.Uid, "F1")
			for _, id in { "SixthChamber", "QuantumScanner", "InventoryExpansion2", "AppliedResearch2" } do
				Test.truthy(table.find(loaded.Economy.Owned, id), id .. " saved")
			end
			local other = newServer()
			other.Parts.Containment:AddFacility(5, { "A", "B", "C", "D", "E", "F" })
			join(other, p, loaded, 5)
			Test.truthy(other.Parts.Upgrades:Owns(p, "AppliedResearch2"))
			Test.eq(other.Parts.Upgrades:Effects(p).Capacity, 12)
		end)

		Test.it("never pays a completed contract twice after rejoining", function()
			local server, p, data = playedProfile()
			Test.truthy(server.Parts.Ledger:HasReceived(p, "Contract:CaptureBlobs"))
			local saved = leave(server, p, data, 1)
			local clean = Schema.reconcile(saved, catalog)
			local other = newServer()
			join(other, p, clean, 1)
			local before = other.Parts.Ledger:Balance(p)
			for i = 4, 8 do
				other.Parts.Progression:Captured(p, "Blob", "B" .. i, 0)
			end
			Test.eq(other.Parts.Ledger:Balance(p), before, "no second reward")
		end)

		Test.it("rebuilds contained anomalies on a different plot", function()
			local server, p, data = playedProfile()
			local saved = leave(server, p, data, 1)
			Test.eq(saved.Chambers.A.Uid, "B1")
			Test.eq(saved.Chambers.A.Stability, 63.3)
			local other = newServer()
			local result = join(other, p, Schema.reconcile(saved, catalog), 3)
			Test.eq(table.concat(result.Restored, ","), "A")
			local chamber = other.Parts.Containment:Get(3, "A")
			Test.eq(chamber.State, "Contained")
			Test.eq(chamber.Uid, "B1")
			Test.eq(chamber.Stability, 63.3)
			Test.eq(other.Parts.Containment:Get(1, "A").State, "Empty", "nothing tied to the old plot")
			-- The owner can retrieve it as usual.
			Test.truthy(other.Parts.Containment:Retrieve(p, 3, "A", 1))
			Test.truthy(other.Parts.Inventory:Has(p, "B1"))
		end)

		Test.it("keeps expansion chambers until they are rebuilt", function()
			local data = Schema.default()
			data.Economy.Owned = { "ThirdChamber" }
			data.Chambers.C = { Uid = "V1", AnomalyId = VOID, State = "Contained", Stability = 90, NeedActive = false }
			local server = newServer()
			local p = { Name = "P" }
			local result = join(server, p, data, 1)
			Test.truthy(result.Kept.C, "chamber C is not built yet: kept, not lost")
			local out = Sections.export(server.Parts, p, data, 1, result.Kept)
			Test.eq(out.Chambers.C.Uid, "V1", "saved again while waiting")
			server.Parts.Containment:AddFacility(1, { "C" })
			result = Sections.applyChambers(server.Parts, 1, result.Kept, 0)
			Test.eq(table.concat(result.Restored, ","), "C")
		end)

		Test.it("keeps chambers saved while the player waits for a facility", function()
			local data = Schema.default()
			data.Chambers.A = { Uid = "X1", AnomalyId = BLOB, State = "Contained", Stability = 50, NeedActive = true }
			local server = newServer()
			local p = { Name = "P" }
			Sections.applyAccount(server.Parts, p, data, 0)
			local out = Sections.export(server.Parts, p, data, nil, data.Chambers)
			Test.eq(out.Chambers.A.Uid, "X1")
		end)

		Test.it("cannot duplicate an anomaly held by someone else on the server", function()
			local server = newServer()
			local a, b = { Name = "A" }, { Name = "B" }
			local da = Schema.default()
			join(server, a, da, 1)
			Test.truthy(server.Parts.Inventory:Add(a, { Uid = "U1", AnomalyId = BLOB, CapturedAt = 0 }))
			Test.truthy(server.Parts.Inventory:Add(a, { Uid = "U2", AnomalyId = BLOB, CapturedAt = 0 }))
			Test.truthy(server.Parts.Containment:Store(a, 1, "A", "U2", 0))
			-- A forged / stale profile for B containing A's anomalies.
			local db = Schema.default()
			db.Inventory.Items = { { Uid = "U1", AnomalyId = BLOB, CapturedAt = 0 } }
			db.Chambers.A = { Uid = "U2", AnomalyId = BLOB, State = "Contained", Stability = 80, NeedActive = false }
			local result = join(server, b, db, 2)
			Test.eq(#server.Parts.Inventory:Get(b), 0, "inventory uid refused")
			Test.eq(#result.Restored, 0)
			Test.eq(result.Dropped[1], "A: Duplicate")
		end)

		Test.it("restores the same anomalies after leaving and rejoining the same server", function()
			local server, p, data = playedProfile()
			local saved = Schema.reconcile(leave(server, p, data, 1), catalog)
			local again = { Name = "P", UserId = 1 } -- a new Player object, same profile
			local result = join(server, again, saved, 2)
			Test.eq(table.concat(result.Restored, ","), "A")
			Test.eq(#server.Parts.Inventory:Get(again), 1)
			-- and they are still unique: a second restore is refused
			local third = { Name = "Copy" }
			local dup = join(server, third, saved, 3)
			Test.eq(#dup.Restored, 0)
			Test.eq(#server.Parts.Inventory:Get(third), 0)
		end)

		Test.it("saves nothing for a player whose account never opened", function()
			local server = newServer()
			Test.eq(Sections.export(server.Parts, { Name = "Ghost" }, Schema.default(), 1), nil)
		end)

		Test.it("keeps tutorial progress and settings", function()
			local store = newStore()
			local data = store:Load(30, "S1")
			data.Tutorial.Step = 5
			data.Settings.HudScale = 1.15
			data.Settings.ReduceMotion = true
			store:Save(30, "S1", data, true)
			local loaded = store:Load(30, "S2")
			Test.eq(loaded.Tutorial.Step, 5)
			Test.eq(loaded.Tutorial.Done, false)
			Test.eq(loaded.Settings.HudScale, 1.15)
			Test.eq(loaded.Settings.ReduceMotion, true)
			loaded.Tutorial.Done, loaded.Tutorial.Skipped = true, true
			store:Save(30, "S2", loaded, true)
			local done = store:Load(30, "S3")
			Test.truthy(done.Tutorial.Done)
			Test.truthy(done.Tutorial.Skipped)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Offline containment", function()
		Test.it("saves contained chambers exactly, empty ones not at all", function()
			Test.eq(OfflineRules.save(nil), nil)
			Test.eq(OfflineRules.save({ State = "Empty" }), nil)
			local s = OfflineRules.save({
				Uid = "U",
				AnomalyId = BLOB,
				State = "Contained",
				Stability = 41.26,
				NeedActive = true,
			})
			Test.eq(s.Stability, 41.3)
			Test.truthy(s.NeedActive)
		end)

		Test.it("restores saved stability with no offline decay or income", function()
			local r = OfflineRules.restore({ State = "Contained", Stability = 41.3, NeedActive = true })
			Test.eq(r.Stability, 41.3)
			Test.truthy(r.NeedActive)
			Test.falsy(r.Recovered)
			-- However long they were away (the rules take no time input at all).
			local server = newServer()
			local p = { Name = "P" }
			local data = Schema.default()
			data.Chambers.B =
				{ Uid = "U9", AnomalyId = WATCHER, State = "Contained", Stability = 88, NeedActive = false }
			join(server, p, data, 1)
			Test.eq(server.Parts.Containment:Get(1, "B").Stability, 88)
			Test.eq(server.Parts.Ledger:Balance(p), EconomyConfig.StartingBalance, "no offline income")
		end)

		Test.it("gives a returning owner the normal grace before any breach", function()
			local server = newServer()
			local p = { Name = "P" }
			local data = Schema.default()
			data.Chambers.A = { Uid = "U1", AnomalyId = BLOB, State = "Contained", Stability = 0.5, NeedActive = true }
			server.Owners[1] = p
			Sections.applyAccount(server.Parts, p, data, 0)
			Sections.applyChambers(server.Parts, 1, data.Chambers, 1000)
			local breached = false
			for t = 1001, 1000 + ContainmentConfig.ReturnGrace - 1 do
				for _, e in server.Parts.Containment:Tick(1, t) do
					if e.Kind == "Breach" then
						breached = true
					end
				end
			end
			Test.falsy(breached, "no breach during ReturnGrace")
		end)

		Test.it("turns a breach into a deterministic, unprofitable recovery", function()
			local server = newServer()
			local p = { Name = "P", UserId = 2 }
			local data = Schema.default()
			join(server, p, data, 1)
			local parts = server.Parts
			Test.truthy(parts.Inventory:Add(p, { Uid = "U1", AnomalyId = BLOB, CapturedAt = 0 }))
			Test.truthy(parts.Containment:Store(p, 1, "A", "U1", 0))
			parts.Containment:DebugSet(1, "A", 0.2, true, 0, true)
			local t = 0
			local chamber = parts.Containment:Get(1, "A")
			while chamber.State ~= "Breached" and t < 400 do
				t += 1
				parts.Containment:Tick(1, t)
			end
			Test.eq(chamber.State, "Breached", "setup: the chamber breached")
			local balance = parts.Ledger:Balance(p)
			local xp = parts.Progression:Snapshot(p).Xp

			-- The owner disconnects mid-breach.
			local saved = Schema.reconcile(leave(server, p, data, 1), catalog)
			Test.eq(saved.Chambers.A.State, "Breached")
			Test.eq(saved.Chambers.A.Uid, "U1")
			Test.eq(
				ContainmentConfig.Breach.OwnerLeftPolicy,
				"Remove",
				"the escaped copy is never released to the wild"
			)

			local other = newServer()
			local result = join(other, p, saved, 2)
			Test.eq(table.concat(result.Recovered, ","), "A")
			local back = other.Parts.Containment:Get(2, "A")
			Test.eq(back.State, "Contained")
			Test.eq(back.Uid, "U1")
			Test.eq(back.Stability, OfflineRules.BreachRecoveryStability)
			Test.truthy(back.NeedActive, "needs maintenance straight away")
			Test.truthy(
				OfflineRules.BreachRecoveryStability < ContainmentConfig.RecapturedStability,
				"worse than recapturing it"
			)
			Test.eq(other.Parts.Ledger:Balance(p), balance, "no credits for leaving")
			Test.eq(other.Parts.Progression:Snapshot(p).Xp, xp, "no XP for leaving")
			-- Restoring the same save twice cannot make a second copy.
			Test.eq(#join(other, { Name = "Copy" }, saved, 3).Restored, 0)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Tutorial", function()
		local function facts(overrides)
			local f = {
				HasFacility = true,
				SecondsInStep = 0,
				ScannerEquipped = false,
				InZone = false,
				DiscoveredBlob = false,
				Captured = false,
				ItemCount = 0,
				AtFacility = true,
				Stored = false,
				IncomePaid = false,
				Maintained = false,
				NearShop = false,
			}
			for k, v in overrides or {} do
				f[k] = v
			end
			return f
		end

		Test.it("has the ten onboarding steps in order", function()
			local ids = {}
			for _, s in Tutorial.Steps do
				table.insert(ids, s.Id)
			end
			Test.eq(table.concat(ids, ","), "Facility,Scanner,Zone,Discover,Capture,Return,Store,Income,Maintain,Shop")
			Test.eq(Tutorial.Count, Schema.TutorialSteps)
		end)

		Test.it("waits on each step until its condition is met", function()
			Test.eq(Tutorial.advance(1, facts()), 1, "facility intro is shown for a moment")
			Test.eq(Tutorial.advance(1, facts({ SecondsInStep = Tutorial.FacilityIntroSeconds })), 2)
			Test.eq(Tutorial.advance(2, facts()), 2)
			Test.eq(Tutorial.advance(2, facts({ ScannerEquipped = true })), 3)
			Test.eq(Tutorial.advance(5, facts({ AtFacility = false })), 5)
			Test.eq(Tutorial.advance(6, facts({ ItemCount = 1, AtFacility = false })), 6)
			Test.eq(Tutorial.advance(6, facts({ ItemCount = 1, AtFacility = true })), 7)
		end)

		Test.it("skips steps that are already done and reports entering them", function()
			local step, entered = Tutorial.advance(
				3,
				facts({ InZone = true, DiscoveredBlob = true, Captured = true, ItemCount = 0, Stored = true })
			)
			Test.eq(step, 8, "a returning player with a contained anomaly goes to income")
			Test.eq(table.concat(entered, ","), "Discover,Capture,Return,Store,Income")
			local s2, e2 = Tutorial.advance(8, facts({ IncomePaid = true }))
			Test.eq(s2, 9)
			Test.eq(e2[1], "Maintain", "entering Maintain (the service brings the first need forward)")
		end)

		Test.it("does not use time from an earlier step", function()
			-- Long on step 1 must not complete anything time-based later.
			local step = Tutorial.advance(1, facts({ SecondsInStep = 500, ScannerEquipped = false }))
			Test.eq(step, 2)
		end)

		Test.it("finishes after the shop step", function()
			local step = Tutorial.advance(10, facts({ NearShop = true }))
			Test.truthy(Tutorial.isFinished(step))
			Test.falsy(Tutorial.isFinished(10))
		end)
	end)
end
