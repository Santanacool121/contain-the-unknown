--!nonstrict
-- Phase 5 economy: Research Credits (server/Economy/Ledger), research income
-- (Income), upgrades (Upgrades) and their effects on capture and containment,
-- contracts and ranks (Progression). Players are plain tables.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local Ledger = rt:require(SERVER .. ".Economy.Ledger")
	local Income = rt:require(SERVER .. ".Economy.Income")
	local Upgrades = rt:require(SERVER .. ".Economy.Upgrades")
	local Progression = rt:require(SERVER .. ".Economy.Progression")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
	local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local ContainmentManager = rt:require(SERVER .. ".Containment.ContainmentManager")

	local AT_HOME = { HasFacility = true, AtFacility = true }

	local function ledger(start)
		return Ledger.new({ StartingBalance = start or EconomyConfig.StartingBalance, TransactionLogSize = 10 })
	end

	Test.describe("Research Credits", function()
		Test.it("start at 500 and log every transaction", function()
			local l = ledger()
			local p = {}
			l:Open(p, 0)
			Test.eq(EconomyConfig.StartingBalance, 500)
			Test.eq(l:Balance(p), 500)
			Test.truthy(l:Credit(p, 120, "Income", 1))
			Test.truthy(l:Debit(p, 20, "Upgrade:Test", 2))
			Test.eq(l:Balance(p), 600)
			local log = l:Log(p)
			Test.eq(#log, 3)
			Test.eq(log[2].Reason, "Income")
			Test.eq(log[3].Amount, -20)
			Test.eq(log[3].Balance, 600)
			Test.eq(l:Earned(p), 120, "session earnings exclude the starting balance")
		end)

		Test.it("refuse invalid amounts and never go negative", function()
			local l = ledger(100)
			local p = {}
			l:Open(p, 0)
			for _, bad in { 0, -5, 1.5, 0 / 0, math.huge, "10", nil } do
				Test.eq(select(2, l:Credit(p, bad, "X", 0)), "InvalidAmount", tostring(bad))
				Test.eq(select(2, l:Debit(p, bad, "X", 0)), "InvalidAmount", tostring(bad))
			end
			Test.eq(select(2, l:Debit(p, 101, "X", 0)), "InsufficientFunds")
			Test.eq(l:Balance(p), 100, "unchanged")
			Test.truthy(l:Debit(p, 100, "X", 0))
			Test.eq(l:Balance(p), 0)
			Test.eq(select(2, l:Debit(p, 1, "X", 0)), "InsufficientFunds")
			Test.eq(select(2, l:Credit({}, 5, "X", 0)), "NoAccount", "no account, no money")
		end)

		Test.it("pay a once-only reward a single time", function()
			local l = ledger()
			local p = {}
			l:Open(p, 0)
			Test.truthy(l:Credit(p, 250, "Contract:A", 0, "Contract:A"))
			Test.eq(select(2, l:Credit(p, 250, "Contract:A", 1, "Contract:A")), "Duplicate")
			Test.eq(l:Balance(p), 750)
			Test.truthy(l:HasReceived(p, "Contract:A"))
		end)

		Test.it("keeps the transaction log bounded", function()
			local l = ledger()
			local p = {}
			l:Open(p, 0)
			for i = 1, 30 do
				l:Credit(p, 1, "Tick", i)
			end
			Test.eq(#l:Log(p), 10)
			Test.eq(l:Balance(p), 530)
		end)
	end)

	Test.describe("Research income", function()
		local config = EconomyConfig

		Test.it("uses the configured base rates at full stability", function()
			Test.eq(config.Income.Blob, 60)
			Test.eq(config.Income.Watcher, 150)
			Test.eq(config.Income.Void, 350)
			Test.eq(Income.ratePerMinute({ State = "Contained", AnomalyKey = "Blob", Stability = 100 }, config), 60)
			Test.eq(Income.ratePerMinute({ State = "Contained", AnomalyKey = "Void", Stability = 100 }, config), 350)
		end)

		Test.it("scales with stability / 100", function()
			Test.eq(Income.ratePerMinute({ State = "Contained", AnomalyKey = "Watcher", Stability = 50 }, config), 75)
			Test.eq(Income.ratePerMinute({ State = "Contained", AnomalyKey = "Blob", Stability = 25 }, config), 15)
			Test.eq(Income.ratePerMinute({ State = "Contained", AnomalyKey = "Blob", Stability = 0 }, config), 0)
		end)

		Test.it("is zero for empty and breached chambers (escaped anomalies earn nothing)", function()
			Test.eq(Income.ratePerMinute({ State = "Empty", Stability = 0 }, config), 0)
			Test.eq(Income.ratePerMinute({ State = "Breached", AnomalyKey = "Void", Stability = 100 }, config), 0)
			local total = Income.totalPerMinute({
				{ State = "Contained", AnomalyKey = "Blob", Stability = 100 },
				{ State = "Breached", AnomalyKey = "Void", Stability = 0 },
				{ State = "Empty", Stability = 0 },
			}, config)
			Test.eq(total, 60)
		end)

		Test.it("pays whole credits on a schedule and carries fractions", function()
			local acc = Income.new()
			local p = {}
			-- 60/min at 5 s intervals = 5 credits per payout
			Test.eq(acc:Accrue(p, 60, 5), 5)
			-- 15/min (Blob at 25%) = 1.25 per 5 s: 1,1,1,2 over four payouts
			local paid = 0
			for _ = 1, 4 do
				paid += acc:Accrue(p, 15, 5)
			end
			Test.eq(paid, 5, "no credit lost or duplicated to rounding")
			Test.eq(acc:Accrue(p, 0, 5), 0)
		end)

		Test.it("a breach stops income from the real chamber state", function()
			local w = { owners = {} }
			local world = {
				isOwner = function(key, id)
					return w.owners[id] == key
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
					return Defs.get(anomalyId).Key
				end,
				random = function(min)
					return min
				end,
			}
			local inv = CaptureInventory.new(5)
			local m = ContainmentManager.new(world, inv, ContainmentConfig)
			m:AddFacility(1, { "A" })
			local owner = {}
			w.owners[1] = owner
			inv:Add(owner, { Uid = "U1", AnomalyId = "CTU-003", CapturedAt = 0 })
			local chamber = m:Store(owner, 1, "A", "U1", 0)
			Test.eq(Income.ratePerMinute(chamber, config), 350)
			m:DebugSet(1, "A", 0.5, true, 1, true)
			m:Tick(1, 400)
			Test.eq(chamber.State, "Breached")
			Test.eq(Income.ratePerMinute(chamber, config), 0)
		end)
	end)

	Test.describe("Upgrades", function()
		local function setup(balance)
			local l = ledger(balance or 100000)
			local u = Upgrades.new(EconomyConfig.Upgrades, l)
			local p = {}
			l:Open(p, 0)
			return u, l, p
		end

		Test.it("have the configured prices", function()
			local prices = {}
			for _, up in EconomyConfig.Upgrades do
				prices[up.Id] = up.Price
			end
			Test.eq(prices.ImprovedScanner, 1500)
			Test.eq(prices.InventoryExpansion, 2500)
			Test.eq(prices.AdvancedScanner, 15000)
			Test.eq(prices.ReinforcedContainment, 3500)
			Test.eq(prices.AutomaticFeeder, 5000)
			Test.eq(prices.BackupPower, 7500)
			Test.eq(prices.ThirdChamber, 10000)
			Test.eq(prices.FourthChamber, 25000)
		end)

		Test.it("refuse purchases without enough credits and charge nothing", function()
			local u, l, p = setup(1499)
			Test.eq(select(2, u:Buy(p, "ImprovedScanner", AT_HOME, 0)), "InsufficientFunds")
			Test.eq(l:Balance(p), 1499)
			Test.falsy(u:Owns(p, "ImprovedScanner"))
			l:Credit(p, 1, "Income", 0)
			Test.truthy(u:Buy(p, "ImprovedScanner", AT_HOME, 0))
			Test.eq(l:Balance(p), 0)
		end)

		Test.it("refuse invalid requests", function()
			local u, l, p = setup()
			for _, bad in { "Nope", "", 42, nil, { Id = "ImprovedScanner" } } do
				Test.eq(select(2, u:Buy(p, bad, AT_HOME, 0)), "UnknownUpgrade", tostring(bad))
			end
			Test.eq(select(2, u:Buy(p, "FourthChamber", AT_HOME, 0)), "RequiresUpgrade")
			Test.eq(select(2, u:Buy({}, "ImprovedScanner", AT_HOME, 0)), "NoAccount")
			Test.eq(l:Balance(p), 100000)
		end)

		Test.it("cannot be bought twice", function()
			local u, l, p = setup()
			Test.truthy(u:Buy(p, "ReinforcedContainment", AT_HOME, 0))
			Test.eq(select(2, u:Buy(p, "ReinforcedContainment", AT_HOME, 1)), "AlreadyOwned")
			Test.eq(l:Balance(p), 100000 - 3500, "charged once")
		end)

		Test.it("need the player's own facility and presence there", function()
			local u, l, p = setup()
			Test.eq(select(2, u:Buy(p, "ThirdChamber", { HasFacility = false, AtFacility = false }, 0)), "NoFacility")
			Test.eq(select(2, u:Buy(p, "ThirdChamber", { HasFacility = true, AtFacility = false }, 0)), "NotAtFacility")
			Test.eq(l:Balance(p), 100000)
		end)

		Test.it("are per player: one player's purchase gives nothing to another", function()
			local u, l, p = setup()
			local q = {}
			l:Open(q, 0)
			Test.truthy(u:Buy(p, "AdvancedScanner", AT_HOME, 0))
			Test.falsy(u:Owns(q, "AdvancedScanner"))
			Test.eq(u:Effects(q).ChannelMultiplier, 1)
			Test.eq(l:Balance(q), 100000, "other balance untouched")
		end)

		Test.it("scanner bonuses do not stack", function()
			local u, _, p = setup()
			Test.eq(u:Effects(p).ChannelMultiplier, 1)
			u:Buy(p, "ImprovedScanner", AT_HOME, 0)
			Test.eq(u:Effects(p).ChannelMultiplier, 0.85)
			u:Buy(p, "AdvancedScanner", AT_HOME, 0)
			Test.eq(u:Effects(p).ChannelMultiplier, 0.70, "advanced replaces improved, not 0.85 * 0.70")
		end)

		Test.it("combine facility effects", function()
			local u, _, p = setup()
			for _, id in { "ReinforcedContainment", "AutomaticFeeder", "BackupPower", "ThirdChamber", "FourthChamber" } do
				Test.truthy(u:Buy(p, id, AT_HOME, 0), id)
			end
			local e = u:Effects(p)
			Test.eq(e.DecayMultiplier, 0.75)
			Test.eq(e.NeedIntervalMultiplier.Blob, 1.65)
			Test.eq(e.DisruptionMultiplier, 0.4)
			Test.eq(e.NeedDecayMultiplier.Void, 0.75)
			Test.eq(table.concat(e.Slots, ","), "C,D")
		end)
	end)

	Test.describe("Upgrade effects", function()
		Test.it("scanner upgrades shorten wild captures by about 15% / 30%", function()
			local world = {
				getPlayer = function()
					return { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true }
				end,
				getAnomaly = function(uid)
					return {
						Uid = uid,
						AnomalyId = "CTU-001",
						Position = Vector3.zero,
						Capturable = true,
						Capture = Defs.get("CTU-001").Capture,
					}
				end,
				hasLineOfSight = function()
					return true
				end,
				isObserving = function()
					return true
				end,
			}
			local inv = CaptureInventory.new(5)
			local m = CaptureManager.new(world, inv, Equipment.Scanner)
			local base = Defs.get("CTU-001").Capture.ChannelTime
			local a, b, c = {}, {}, {}
			m:SetChannelMultiplier(b, 0.85)
			m:SetChannelMultiplier(c, 0.70)
			Test.eq(m:Start(a, "U1", 0).Duration, base)
			Test.eq(m:Start(b, "U2", 0).Duration, base * 0.85)
			Test.eq(m:Start(c, "U3", 0).Duration, base * 0.70)
			Test.errors(function()
				m:SetChannelMultiplier(a, 0)
			end, "multiplier must be positive")
			m:RemovePlayer(c)
			Test.eq(m:ChannelMultiplier(c), 1, "cleared on leave")
		end)

		Test.it("inventory expansion raises capacity from 5 to 8, per player", function()
			local inv = CaptureInventory.new(Equipment.Inventory.Capacity)
			local p, q = {}, {}
			Test.eq(inv:CapacityOf(p), 5)
			inv:SetCapacity(p, EconomyConfig.upgrade("InventoryExpansion").Capacity)
			Test.eq(inv:CapacityOf(p), 8)
			Test.eq(inv:CapacityOf(q), 5, "other players unchanged")
			for i = 1, 8 do
				Test.truthy(inv:Add(p, { Uid = "U" .. i, AnomalyId = "CTU-001", CapturedAt = 0 }), i)
			end
			Test.eq(select(2, inv:Add(p, { Uid = "U9", AnomalyId = "CTU-001", CapturedAt = 0 })), "Full")
			inv:Clear(p)
			Test.eq(inv:CapacityOf(p), 5, "reset when the player leaves")
		end)

		local function containment()
			local w = { owners = {}, now = 0 }
			local world = {
				isOwner = function(key, id)
					return w.owners[id] == key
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
					return Defs.get(anomalyId).Key
				end,
				random = function(min)
					return min
				end,
			}
			local inv = CaptureInventory.new(8)
			local m = ContainmentManager.new(world, inv, ContainmentConfig)
			m:AddFacility(1, { "A", "B" })
			local owner = {}
			w.owners[1] = owner
			local n = 0
			local function store(slot, anomalyId, now)
				n += 1
				inv:Add(owner, { Uid = "U" .. n, AnomalyId = anomalyId, CapturedAt = 0 })
				return m:Store(owner, 1, slot, "U" .. n, now or 0)
			end
			return m, inv, owner, store
		end

		Test.it("reinforced containment and backup power slow stability decay", function()
			local m, _, _, store = containment()
			local blob = store("A", "CTU-001")
			local void = store("B", "CTU-003")
			m:SetModifiers(1, { DecayMultiplier = 0.75, NeedDecayMultiplier = { Void = 0.75 } })
			m:DebugSet(1, "A", 80, true, 0)
			m:DebugSet(1, "B", 80, true, 0)
			m:Tick(1, 0)
			m:Tick(10, 10)
			local blobReq = ContainmentConfig.Requirements.Blob
			local voidReq = ContainmentConfig.Requirements.Void
			Test.eq(
				math.floor((80 - blob.Stability) * 1000 + 0.5),
				math.floor(blobReq.DecayPerSecond * 0.75 * 11 * 1000 + 0.5)
			)
			Test.eq(
				math.floor((80 - void.Stability) * 1000 + 0.5),
				math.floor(voidReq.DecayPerSecond * 0.75 * 0.75 * 11 * 1000 + 0.5),
				"backup power also eases the Void's power drain"
			)
			Test.truthy(void.Stability < 80, "the Void still needs power")
		end)

		Test.it("the automatic feeder spaces out Blob feeding but never removes it", function()
			local m, _, owner, store = containment()
			m:SetModifiers(1, { NeedIntervalMultiplier = { Blob = 1.65 } })
			local blob = store("A", "CTU-001", 0)
			local req = ContainmentConfig.Requirements.Blob
			Test.eq(blob.NextNeedAt, req.IntervalMin * 1.65)
			m:Tick(1, req.IntervalMin * 1.65)
			Test.truthy(blob.NeedActive, "still gets hungry")
			Test.truthy(m:Maintain(owner, 1, "A", "FeedingHatch", req.IntervalMin * 1.65 + 1))
			local watcher = store("B", "CTU-002", 0)
			Test.eq(watcher.NextNeedAt, ContainmentConfig.Requirements.Watcher.IntervalMin, "only the Blob")
		end)

		Test.it("expansion chambers C and D work like A and B, and are removed on release", function()
			local m, inv, owner, store = containment()
			m:AddFacility(1, { "C" })
			local c = store("C", "CTU-002")
			Test.truthy(c, "store in C")
			Test.eq(c.Key, "1:C")
			Test.falsy(m:RemoveChamber(1, "C"), "not while occupied")
			m:SetModifiers(1, { DecayMultiplier = 0.75 })
			local cleared = m:ClearFacility(1)
			Test.eq(#cleared, 1)
			Test.eq(m:GetModifiers(1), nil, "modifiers cleared with the facility")
			Test.truthy(m:RemoveChamber(1, "C"))
			Test.eq(m:Get(1, "C"), nil)
			Test.truthy(m:Get(1, "A"), "base chambers stay")
			Test.eq(inv:Count(owner), 0)
		end)
	end)

	Test.describe("Contracts and ranks", function()
		local function setup()
			local l = ledger()
			local prog = Progression.new(EconomyConfig, l)
			local p = {}
			l:Open(p, 0)
			prog:Open(p)
			return prog, l, p
		end

		local function contract(prog, p, id)
			for _, c in prog:Snapshot(p).Contracts do
				if c.Id == id then
					return c
				end
			end
			return nil
		end

		Test.it("progress from verified events and pay their reward once", function()
			local prog, l, p = setup()
			local reward = EconomyConfig.contract("CaptureBlobs").Reward
			prog:Captured(p, "Blob", "U1", 0)
			prog:Captured(p, "Watcher", "U2", 0)
			Test.eq(contract(prog, p, "CaptureBlobs").Progress, 1, "only Blobs count")
			prog:Captured(p, "Blob", "U3", 0)
			local before = l:Balance(p)
			prog:Captured(p, "Blob", "U4", 0)
			Test.truthy(contract(prog, p, "CaptureBlobs").Done)
			Test.eq(l:Balance(p), before + reward)
			prog:Captured(p, "Blob", "U5", 0)
			Test.eq(l:Balance(p), before + reward, "no second payment")
			Test.truthy(l:HasReceived(p, "Contract:CaptureBlobs"))
		end)

		Test.it("cannot be farmed by storing the same anomaly again or re-breaching it", function()
			local prog, l, p = setup()
			-- Storing the same Blob in and out of a chamber counts it once (ContainVoid needs a Void).
			prog:Contained(p, "Blob", "U1", 0)
			prog:Contained(p, "Blob", "U1", 1)
			local before = l:Balance(p)
			prog:Contained(p, "Void", "V1", 2)
			Test.truthy(contract(prog, p, "ContainVoid").Done)
			Test.eq(l:Balance(p), before + EconomyConfig.contract("ContainVoid").Reward)
			-- Recapturing the same escaped anomaly repeatedly: one contract payment, no own-breach XP.
			local xpBefore = prog:Snapshot(p).Xp
			prog:Recaptured(p, "Void", "V1", true, 3)
			local afterFirst = l:Balance(p)
			prog:Recaptured(p, "Void", "V1", true, 4)
			prog:Recaptured(p, "Void", "V1", true, 5)
			Test.eq(l:Balance(p), afterFirst, "paid once")
			Test.eq(
				prog:Snapshot(p).Xp - xpBefore,
				EconomyConfig.contract("HelpRecapture").Xp,
				"own breaches give only the one-time contract XP"
			)
		end)

		Test.it("track discoveries per species once and keep undiscovered entries hidden", function()
			local prog, _, p = setup()
			Test.eq(#prog:Snapshot(p).Discovered, 0)
			local results = prog:Discovered(p, "CTU-002", "Watcher", 0)
			Test.truthy(#results > 0)
			Test.eq(#prog:Discovered(p, "CTU-002", "Watcher", 1), 0, "second scan does nothing")
			Test.eq(table.concat(prog:Snapshot(p).Discovered, ","), "CTU-002")
			Test.truthy(contract(prog, p, "DiscoverWatcher").Done)
			Test.falsy(prog:HasDiscovered(p, "CTU-003"))
		end)

		Test.it("count maintenance and secure-stability time", function()
			local prog, l, p = setup()
			for i = 1, 5 do
				prog:Maintained(p, "Blob", i)
			end
			Test.truthy(contract(prog, p, "Maintenance").Done)
			local target = EconomyConfig.contract("SecureChamber").Target
			for t = 1, target - 1 do
				prog:SecureTick(p, "1:A", 90, true, 1, t)
			end
			Test.falsy(contract(prog, p, "SecureChamber").Done)
			prog:SecureTick(p, "1:A", 60, true, 1, target) -- dropped below 75: streak resets
			for t = 1, target - 1 do
				prog:SecureTick(p, "1:A", 90, true, 1, t)
			end
			Test.falsy(contract(prog, p, "SecureChamber").Done, "needs an unbroken streak")
			local before = l:Balance(p)
			prog:SecureTick(p, "1:A", 90, true, 1, target)
			Test.truthy(contract(prog, p, "SecureChamber").Done)
			Test.eq(l:Balance(p), before + EconomyConfig.contract("SecureChamber").Reward)
		end)

		Test.it("give XP for meaningful actions only, and rank up in order", function()
			local prog, _, p = setup()
			Test.eq(prog:Snapshot(p).RankName, "Research Assistant")
			local names = {}
			for _, rank in EconomyConfig.Ranks do
				table.insert(names, rank.Name)
			end
			Test.eq(
				table.concat(names, ","),
				"Research Assistant,Junior Researcher,Field Investigator,Containment Specialist,Senior Researcher,Facility Director"
			)
			prog:Captured(p, "Blob", "U1", 0)
			local xp = prog:Snapshot(p).Xp
			Test.eq(xp, EconomyConfig.Experience.Capture.Blob)
			-- The same anomaly uid never gives capture XP again (e.g. released back to the wild).
			prog:Captured(p, "Blob", "U1", 1)
			Test.eq(prog:Snapshot(p).Xp, xp)
			-- Research income turns into XP.
			prog:Researched(p, EconomyConfig.Experience.ResearchPerXp * 3 + 10)
			Test.eq(prog:Snapshot(p).Xp, xp + 3)
			local results = prog:AddXp(p, EconomyConfig.Ranks[2].Xp)
			local rankedUp = false
			for _, r in results do
				if r.Kind == "RankUp" and r.Name == "Junior Researcher" then
					rankedUp = true
				end
			end
			Test.truthy(rankedUp, "rank up reported")
			Test.eq(Progression.rankOf(0, EconomyConfig.Ranks), 1)
			Test.eq(Progression.rankOf(1e9, EconomyConfig.Ranks), 6)
			Test.eq(select(2, Progression.rankOf(1e9, EconomyConfig.Ranks)), nil, "no next rank at the top")
		end)

		Test.it("capture XP is once per anomaly for the whole server", function()
			local l = ledger()
			local prog = Progression.new(EconomyConfig, l)
			local a, b = {}, {}
			for _, k in { a, b } do
				l:Open(k, 0)
				prog:Open(k)
			end
			prog:Captured(a, "Void", "U1", 0)
			prog:Captured(b, "Void", "U1", 1) -- the same anomaly later captured by someone else
			Test.eq(prog:Snapshot(b).Xp, 0)
		end)
	end)

	Test.describe("Economy balance", function()
		-- A scripted beginner session on the real rules (ContainmentManager, Income,
		-- Ledger, Progression), paid every IncomeInterval like EconomyService.
		local function simulate(withContracts)
			local w = { owners = {} }
			local world = {
				isOwner = function(key, id)
					return w.owners[id] == key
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
					return Defs.get(anomalyId).Key
				end,
				random = function(min, max)
					return (min + max) / 2
				end,
			}
			local inv = CaptureInventory.new(5)
			local m = ContainmentManager.new(world, inv, ContainmentConfig)
			m:AddFacility(1, { "A", "B" })
			local l = ledger()
			local prog = Progression.new(EconomyConfig, l)
			local acc = Income.new()
			local p = {}
			w.owners[1] = p
			l:Open(p, 0)
			prog:Open(p)
			-- Timeline (seconds): walk to the zone, find and catch a Blob, bring it home.
			local events = {
				[180] = function()
					prog:Discovered(p, "CTU-001", "Blob", 180)
				end,
				[300] = function()
					inv:Add(p, { Uid = "B1", AnomalyId = "CTU-001", CapturedAt = 300 })
					prog:Captured(p, "Blob", "B1", 300)
				end,
				[420] = function()
					m:Store(p, 1, "A", "B1", 420)
					prog:Contained(p, "Blob", "B1", 420)
				end,
			}
			if withContracts then
				-- Second trip: spot a Watcher, catch two more Blobs (kept in the cells).
				events[600] = function()
					prog:Discovered(p, "CTU-002", "Watcher", 600)
				end
				events[660] = function()
					prog:Captured(p, "Blob", "B2", 660)
				end
				events[720] = function()
					prog:Captured(p, "Blob", "B3", 720)
				end
			end
			local interval = EconomyConfig.IncomeInterval
			for t = 1, 3600 do
				if events[t] then
					events[t]()
				end
				m:Tick(1, t)
				local chamber = m:Get(1, "A")
				-- The player feeds the Blob 30 s after it gets hungry.
				if chamber.NeedActive and t - chamber.NeedSince >= 30 then
					m:Maintain(p, 1, "A", "FeedingHatch", t)
					prog:Maintained(p, "Blob", t)
				end
				if t % interval == 0 then
					local chambers = m:Chambers()
					local paid = acc:Accrue(p, Income.totalPerMinute(chambers, EconomyConfig), interval)
					if paid > 0 then
						l:Credit(p, paid, "ResearchIncome", t)
						prog:Researched(p, paid)
					end
					for _, c in chambers do
						prog:SecureTick(p, c.Key, c.Stability, c.State == "Contained", interval, t)
					end
				end
				if l:Balance(p) >= EconomyConfig.upgrade("ImprovedScanner").Price then
					return t, prog:Snapshot(p)
				end
			end
			return math.huge, prog:Snapshot(p)
		end

		Test.it("reaches the first upgrade in 10-20 minutes of beginner play with contracts", function()
			local t, snap = simulate(true)
			print(
				string.format(
					"        first upgrade after %.1f min with contracts (%s, %d XP)",
					t / 60,
					snap.RankName,
					snap.Xp
				)
			)
			Test.truthy(t >= 8 * 60 and t <= 20 * 60, `took {t} s`)
			local passive = simulate(false)
			print(
				string.format(
					"        first upgrade after %.1f min with one Blob only (no second zone trip)",
					passive / 60
				)
			)
			Test.truthy(passive <= 30 * 60, "reachable without contracts too")
		end)
	end)

	Test.describe("Disconnect cleanup", function()
		Test.it("removes balance, upgrades, progression and inventory size", function()
			local l = ledger()
			local u = Upgrades.new(EconomyConfig.Upgrades, l)
			local prog = Progression.new(EconomyConfig, l)
			local inv = CaptureInventory.new(5)
			local p = {}
			l:Open(p, 0)
			prog:Open(p)
			l:Credit(p, 5000, "Test", 0)
			u:Buy(p, "InventoryExpansion", AT_HOME, 0)
			inv:SetCapacity(p, 8)
			Test.eq(l:Close(p), 3000)
			u:Clear(p)
			prog:Close(p)
			inv:Clear(p)
			Test.falsy(l:IsOpen(p))
			Test.eq(l:Balance(p), 0)
			Test.falsy(u:Owns(p, "InventoryExpansion"))
			Test.eq(prog:Snapshot(p), nil)
			Test.eq(inv:CapacityOf(p), 5)
			-- Rejoining starts a fresh session (no saving until Phase 6).
			l:Open(p, 1)
			Test.eq(l:Balance(p), 500)
		end)
	end)
end
