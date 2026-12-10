--!nonstrict
-- Phase 7E Part 2: the approved balance pass (docs/BALANCE_REPORT.md).
--   Transfer to the Archive, duplicate research income, Applied Research, the six new
--   upgrades, chambers E and F, and the rarity rules R1-R5 (fixed tier shares,
--   active Legendary/Mythic cooldowns, eligible-player scaling).

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
	local AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
	local AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig")
	local ZonePresence = rt:require(SERVER .. ".Anomalies.ZonePresence")
	local Income = rt:require(SERVER .. ".Economy.Income")
	local Ledger = rt:require(SERVER .. ".Economy.Ledger")
	local Upgrades = rt:require(SERVER .. ".Economy.Upgrades")
	local Progression = rt:require(SERVER .. ".Economy.Progression")
	local ProfileSchema = rt:require(SERVER .. ".Data.ProfileSchema")
	local Rng = rt:require(SERVER .. ".Util.Rng")

	local ECLIPSE = Defs.get("CTU-009")
	local UNKNOWN = Defs.get("CTU-010")

	local function near(actual, expected, tolerance, message)
		Test.truthy(math.abs(actual - expected) <= tolerance, `{message}: {actual} vs {expected}`)
	end

	local function item(uid, id)
		return { Uid = uid, AnomalyId = id or "CTU-001", CapturedAt = 0 }
	end

	-- A wallet with every upgrade affordable.
	local function richUpgrades()
		local ledger = Ledger.new({ StartingBalance = 0, TransactionLogSize = 10 })
		ledger:Open("P", 0)
		ledger:Credit("P", 1e8, "Test", 0)
		return Upgrades.new(EconomyConfig.Upgrades, ledger), ledger
	end
	local HERE = { HasFacility = true, AtFacility = true }

	Test.describe("Transfer to the Archive (inventory)", function()
		Test.it("permanently removes the held item and retires its uid", function()
			local inv = CaptureInventory.new(5)
			local owner = {}
			Test.truthy(inv:Add(owner, item("U1", "CTU-002")))
			local archived = inv:Archive(owner, "U1")
			Test.eq(archived.AnomalyId, "CTU-002")
			Test.eq(inv:Count(owner), 0)
			Test.truthy(inv:IsArchived("U1"))
			Test.eq(select(2, inv:Add(owner, item("U1"))), "Archived", "never re-added")
			Test.eq(inv:RestoreSaved(owner, { item("U1") }), 0, "a stale save cannot bring it back")
			Test.falsy(inv:Claim("U1"), "not claimable into a chamber")
			Test.falsy(select(1, inv:Restore(owner, item("U1"))), "not restorable")
			inv:Forget("U1")
			Test.truthy(inv:IsArchived("U1"), "Forget does not clear it")
		end)

		Test.it("refuses an item the player does not hold, or one in a chamber", function()
			local inv = CaptureInventory.new(5)
			local a, b = {}, {}
			inv:Add(a, item("A1"))
			Test.eq(inv:Archive(b, "A1"), nil, "another player's item")
			Test.eq(inv:Count(a), 1)
			Test.eq(inv:Archive(a, "nope"), nil, "unknown uid")
			Test.truthy(inv:Take(a, "A1"), "stored in a chamber")
			Test.eq(inv:Archive(a, "A1"), nil, "a stored specimen is not in the inventory")
			Test.eq(inv:Archive(nil, "A1"), nil, "no owner")
		end)

		Test.it("cannot archive the same specimen twice (no duplication)", function()
			local inv = CaptureInventory.new(5)
			local a = {}
			inv:Add(a, item("D1"))
			Test.truthy(inv:Archive(a, "D1"))
			Test.eq(inv:Archive(a, "D1"), nil)
		end)

		Test.it("unlocks a full inventory: archive one, then a new capture fits", function()
			local inv = CaptureInventory.new(3)
			local a = {}
			for i = 1, 3 do
				Test.truthy(inv:Add(a, item("F" .. i)))
			end
			Test.truthy(inv:IsFull(a))
			Test.eq(select(2, inv:Add(a, item("F4"))), "Full")
			Test.truthy(inv:Archive(a, "F2"))
			Test.truthy(inv:Add(a, item("F4")), "room again")
			Test.eq(inv:Count(a), 3)
		end)
	end)

	Test.describe("Transfer to the Archive (CaptureService)", function()
		-- CaptureService with stub services: the real request handler and checks.
		local function service(opts)
			opts = opts or {}
			local CaptureService = rt:require(SERVER .. ".Services.CaptureService")
			local handlers, sent, archived = {}, {}, {}
			CaptureService:Init({
				NetService = {
					Connect = function(_, name, _validator, handler)
						handlers[name] = handler
					end,
					FireClient = function(_, name, _player, ...)
						table.insert(sent, { name, ... })
					end,
				},
				AnomalyService = {},
				DataService = {
					IsLoaded = function()
						return opts.Loaded ~= false
					end,
				},
				FacilityService = {
					IsAtOwnFacility = function()
						return opts.AtFacility ~= false
					end,
				},
				ResearchService = {
					RecordArchived = function(_, player, id)
						table.insert(archived, { player, id })
					end,
				},
			})
			return CaptureService, handlers, archived
		end

		Test.it("archives a held specimen only when the confirmed identity matches", function()
			local CaptureService, handlers, archived = service()
			Test.truthy(handlers.ArchiveSpecimen, "remote handler connected")
			local player = { Name = "p1" }
			local store = CaptureService:GetInventoryStore()
			store:Add(player, item("S1", "CTU-004"))
			Test.eq(select(2, CaptureService:ArchiveSpecimen(player, "S1", "CTU-001")), "Mismatch")
			Test.eq(store:Count(player), 1, "kept after a mismatch")
			Test.eq(select(2, CaptureService:ArchiveSpecimen({ Name = "p2" }, "S1", "CTU-004")), "NotHeld")
			Test.truthy(CaptureService:ArchiveSpecimen(player, "S1", "CTU-004"))
			Test.eq(store:Count(player), 0)
			Test.eq(#archived, 1, "archive statistic recorded")
			Test.eq(archived[1][2], "CTU-004")
			Test.eq(select(2, CaptureService:ArchiveSpecimen(player, "S1", "CTU-004")), "NotHeld", "only once")
		end)

		Test.it("refuses while the profile loads and away from the player's facility", function()
			local CaptureService = service({ Loaded = false })
			local player = { Name = "p1" }
			CaptureService:GetInventoryStore():Add(player, item("L1"))
			Test.eq(select(2, CaptureService:ArchiveSpecimen(player, "L1", "CTU-001")), "NotReady")
			local again = service({ AtFacility = false })
			again:GetInventoryStore():Add(player, item("L2"))
			Test.eq(select(2, again:ArchiveSpecimen(player, "L2", "CTU-001")), "NotAtFacility")
			Test.eq(again:GetInventoryStore():Count(player), 1)
		end)

		Test.it("pays nothing: the source never touches the ledger", function()
			local fs = require("@lune/fs")
			local src = fs.readFile("src/server/Services/CaptureService.luau")
			local s = string.find(src, "function CaptureService:ArchiveSpecimen", 1, true)
			local e = string.find(src, "local function onArchive", 1, true)
			local body = string.sub(src, s, e)
			Test.falsy(string.find(body, "Credit", 1, true), "no credits")
			Test.falsy(string.find(body, "Ledger", 1, true), "no ledger")
		end)
	end)

	Test.describe("Archive statistics and saves", function()
		Test.it("counts archived specimens and keeps the discovery", function()
			local ledger = Ledger.new({ StartingBalance = 0, TransactionLogSize = 10 })
			local rarityOf = {}
			for _, d in Defs.List do
				rarityOf[d.Key] = d.Rarity
			end
			local prog = Progression.new(EconomyConfig, ledger, rarityOf)
			ledger:Open("P", 0)
			prog:Open("P")
			prog:Discovered("P", "CTU-002", "Shade", 0)
			Test.truthy(prog:RecordStat("P", "CTU-002", "Archived"))
			Test.truthy(prog:RecordStat("P", "CTU-002", "Archived"))
			Test.eq(prog:Stats("P")["CTU-002"].Archived, 2)
			Test.truthy(prog:HasDiscovered("P", "CTU-002"), "discovery history kept")
			Test.eq(ledger:Balance("P"), 0, "no credits")
		end)

		Test.it("saves Archived stats, chambers E and F and the new upgrades", function()
			local data = ProfileSchema.default()
			data.Research.Stats = {
				["CTU-002"] = { Encounters = 3, Captures = 2, Contained = 1, Archived = 1, FirstSeen = 5 },
				["CTU-001"] = { Encounters = 1, Captures = 1, Contained = 0, FirstSeen = 5 }, -- Phase 7D shape
			}
			data.Chambers.E =
				{ Uid = "U-e", AnomalyId = "CTU-001", State = "Contained", Stability = 90, NeedActive = false }
			data.Chambers.F =
				{ Uid = "U-f", AnomalyId = "CTU-002", State = "Contained", Stability = 70, NeedActive = false }
			data.Economy.Owned = {
				"ThirdChamber",
				"FourthChamber",
				"FifthChamber",
				"SixthChamber",
				"QuantumScanner",
				"AppliedResearch1",
				"AppliedResearch2",
			}
			local clean = ProfileSchema.reconcile(data, ProfileSchema.catalog())
			Test.eq(clean.Research.Stats["CTU-002"].Archived, 1)
			Test.eq(clean.Research.Stats["CTU-001"].Archived, 0, "older saves default to 0")
			Test.eq(clean.Chambers.E.AnomalyId, "CTU-001")
			Test.eq(clean.Chambers.F.AnomalyId, "CTU-002")
			for _, id in data.Economy.Owned do
				Test.truthy(table.find(clean.Economy.Owned, id), id .. " kept")
			end
			Test.eq(clean.Version, ProfileSchema.Version, "no version bump: old saves load unchanged")
		end)
	end)

	Test.describe("Duplicate research and Applied Research", function()
		local function chamber(key, stability)
			return { State = "Contained", AnomalyKey = key, Stability = stability or 100 }
		end

		Test.it("halves each further specimen of one species", function()
			local rates =
				Income.rates({ chamber("Blob"), chamber("Blob"), chamber("Shade"), chamber("Blob") }, EconomyConfig)
			Test.eq(rates[1].Duplicate, 1)
			Test.eq(rates[2].Duplicate, 0.5)
			Test.eq(rates[3].Duplicate, 1, "another species is not a duplicate")
			Test.eq(rates[4].Duplicate, 0.25)
			local blob = EconomyConfig.Income.Blob
			Test.eq(rates[4].Rate, blob * 0.25)
			Test.eq(Income.totalPerMinute({ chamber("Blob"), chamber("Blob") }, EconomyConfig), blob * 1.5)
		end)

		Test.it("gives the full rate to the most stable duplicate", function()
			local rates = Income.rates({ chamber("Void", 50), chamber("Void", 100) }, EconomyConfig)
			Test.eq(rates[2].Duplicate, 1)
			Test.eq(rates[1].Duplicate, 0.5)
		end)

		Test.it("caps the research bonus at MaxResearchBonus and ignores bad values", function()
			Test.eq(Income.bonusOf(0.12, EconomyConfig), 0.12)
			Test.eq(Income.bonusOf(5, EconomyConfig), EconomyConfig.MaxResearchBonus)
			Test.eq(Income.bonusOf(-1, EconomyConfig), 0)
			Test.eq(Income.bonusOf(0 / 0, EconomyConfig), 0)
			local base = EconomyConfig.Income.Unknown
			local total = Income.totalPerMinute({ chamber("Unknown") }, EconomyConfig, 10)
			Test.eq(total, base * (1 + EconomyConfig.MaxResearchBonus))
		end)

		Test.it("sells 15 Applied Research levels in order, priced on a curve", function()
			local levels = {}
			for _, u in EconomyConfig.Upgrades do
				if u.Series == "AppliedResearch" then
					table.insert(levels, u)
				end
			end
			Test.eq(#levels, 15)
			Test.eq(levels[1].Requires, "FourthChamber")
			for i = 2, 15 do
				Test.eq(levels[i].Requires, levels[i - 1].Id)
				Test.truthy(levels[i].Price > levels[i - 1].Price, "rising price")
			end
			Test.eq(levels[1].Price, 20000)
			local full = 0
			for _, u in levels do
				full += u.ResearchBonus
			end
			Test.truthy(full >= EconomyConfig.MaxResearchBonus, "all levels reach the cap")
			Test.truthy(EconomyConfig.MaxResearchBonus <= 0.3, "never more than +30%")
		end)

		Test.it("adds research bonus as levels are bought, capped in income", function()
			local upgrades = richUpgrades()
			for _, id in { "ThirdChamber", "FourthChamber", "AppliedResearch1", "AppliedResearch2" } do
				Test.truthy(upgrades:Buy("P", id, HERE, 0), id)
			end
			Test.eq(select(2, upgrades:Buy("P", "AppliedResearch4", HERE, 0)) ~= nil, true, "levels in order")
			local effects = upgrades:Effects("P")
			Test.truthy(math.abs(effects.ResearchBonus - 0.04) < 1e-9)
			for i = 3, 15 do
				upgrades:Buy("P", "AppliedResearch" .. i, HERE, 0)
			end
			Test.eq(Income.bonusOf(upgrades:Effects("P").ResearchBonus, EconomyConfig), EconomyConfig.MaxResearchBonus)
		end)
	end)

	Test.describe("New upgrades", function()
		Test.it("are priced and chained as approved", function()
			local expect = {
				InventoryExpansion2 = { 20000, "InventoryExpansion" },
				QuantumScanner = { 40000, "AdvancedScanner" },
				ContainmentGrade2 = { 30000, "ReinforcedContainment" },
				FifthChamber = { 60000, "FourthChamber" },
				ContainmentGrade3 = { 80000, "ContainmentGrade2" },
				SixthChamber = { 120000, "FifthChamber" },
			}
			for id, e in expect do
				local u = EconomyConfig.upgrade(id)
				Test.truthy(u, id)
				Test.eq(u.Price, e[1], id .. " price")
				Test.eq(u.Requires, e[2], id .. " requires")
			end
		end)

		Test.it("apply their effects", function()
			local upgrades = richUpgrades()
			for _, id in
				{
					"InventoryExpansion",
					"InventoryExpansion2",
					"ImprovedScanner",
					"AdvancedScanner",
					"QuantumScanner",
					"ReinforcedContainment",
					"ContainmentGrade2",
					"ContainmentGrade3",
					"ThirdChamber",
					"FourthChamber",
					"FifthChamber",
					"SixthChamber",
				}
			do
				Test.truthy(upgrades:Buy("P", id, HERE, 0), id)
			end
			local e = upgrades:Effects("P")
			Test.eq(e.Capacity, 12)
			Test.eq(e.ChannelMultiplier, 0.6)
			Test.eq(e.RangeMultiplier, 1.25)
			Test.truthy(table.find(e.RangeRarities, "Legendary") and table.find(e.RangeRarities, "Mythic"))
			Test.truthy(math.abs(e.DecayMultiplier - 0.75 * 0.8) < 1e-9, "Grade II stacks on Reinforced")
			Test.eq(e.NeedIntervalMultiplier["*"], 1.25, "Grade III: every species")
			Test.truthy(table.find(e.Slots, "E") and table.find(e.Slots, "F"), "chambers E and F")
			Test.eq(Equipment.ScannerTierNames[Equipment.ScannerTiers.Quantum], "Quantum Scanner")
		end)

		Test.it("Quantum Scanner reaches further for Legendary and Mythic only", function()
			local w = { players = {}, anomalies = {} }
			local m = CaptureManager.new({
				getPlayer = function(key)
					return w.players[key]
				end,
				getAnomaly = function(uid)
					return w.anomalies[uid]
				end,
				hasLineOfSight = function()
					return true
				end,
				isObserving = function()
					return true
				end,
			}, CaptureInventory.new(5), Equipment.Scanner)
			local p = {}
			local function at(distance)
				w.players[p] = {
					Position = Vector3.new(distance, 0, 0),
					Alive = true,
					HasScanner = true,
					ScannerTier = 3,
				}
			end
			w.anomalies.E1 = {
				Uid = "E1",
				AnomalyId = ECLIPSE.Id,
				Position = Vector3.zero,
				Capturable = true,
				Capture = ECLIPSE.Capture,
			}
			local blob = Defs.get("CTU-001")
			w.anomalies.B1 =
				{ Uid = "B1", AnomalyId = blob.Id, Position = Vector3.zero, Capturable = true, Capture = blob.Capture }
			local far = ECLIPSE.Capture.MaxRange * 1.2
			at(far)
			Test.falsy(m:CanStart(p, "E1", 0), "out of range without the Quantum Scanner")
			m:SetRangeMultiplier(p, 1.25, { "Legendary", "Mythic" })
			Test.truthy(m:CanStart(p, "E1", 0), "in range with it")
			at(blob.Capture.MaxRange * 1.2)
			Test.falsy(m:CanStart(p, "B1", 0), "a Common keeps its normal range")
			m:SetRangeMultiplier(p, 1, {})
			at(far)
			Test.falsy(m:CanStart(p, "E1", 0), "cleared")
			Test.falsy(pcall(m.SetRangeMultiplier, m, p, 5, { "Mythic" }), "absurd multipliers refused")
		end)
	end)

	Test.describe("Rarity rules (R1-R5)", function()
		local siteZero = rt:require(SERVER .. ".World.SiteZeroBuilder").build(roblox.Instance.new("Folder")).SpawnPoints

		local function spawner(seed, active)
			local defs = {}
			for _, d in Defs.List do
				if table.find(d.Spawn.Zones, "SiteZero") then
					table.insert(defs, d)
				end
			end
			return AnomalySpawner.new({
				Zone = "SiteZero",
				MaxActive = 5,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = AnomalyConfig.PointCooldown,
				ActiveCooldown = if active == false then nil else AnomalyConfig.ActiveCooldown,
			}, defs, siteZero, Rng.new(seed))
		end
		local function state(players)
			return {
				ActiveByDef = {},
				ActiveTotal = 0,
				OccupiedPoints = {},
				PlayerPositions = {},
				ZonePlayers = players,
				EligiblePlayers = players,
			}
		end

		Test.it("uses the approved cooldowns and active-cooldown settings", function()
			Test.eq(ECLIPSE.Spawn.RespawnCooldown, 3600)
			Test.eq(UNKNOWN.Spawn.RespawnCooldown, 10800)
			local a = AnomalyConfig.ActiveCooldown
			Test.truthy(a.Tiers.Legendary and a.Tiers.Mythic)
			Test.falsy(a.Tiers.Epic or a.Tiers.Rare, "only Legendary and Mythic")
			Test.eq(AnomalySpawner.scaleFor(a, 0), 0, "no eligible players: frozen")
			Test.eq(AnomalySpawner.scaleFor(a, 1), 1)
			Test.eq(AnomalySpawner.scaleFor(a, 8), a.MaxScale)
			Test.eq(AnomalySpawner.scaleFor(a, 30), a.MaxScale, "capped")
		end)

		Test.it("starts a new server part-way through the cooldown (no server hopping)", function()
			for seed = 1, 20 do
				local s = spawner(seed)
				local left = s:ActiveCooldownLeft(UNKNOWN.Id)
				local cd = UNKNOWN.Spawn.RespawnCooldown
				Test.truthy(
					left >= cd * AnomalyConfig.ActiveCooldown.InitialMin - 1e-6 and left <= cd + 1e-6,
					`initial {left}`
				)
				Test.truthy(s:ActiveCooldownLeft(ECLIPSE.Id) > 0)
				Test.eq(s:ActiveCooldownLeft("CTU-001"), 0, "Commons have no active cooldown")
			end
		end)

		Test.it("counts only eligible time, faster with more players, never between checks", function()
			local s = spawner(3)
			local start = s:ActiveCooldownLeft(ECLIPSE.Id)
			s:Advance(0, state(1))
			s:Advance(5, state(0))
			Test.eq(s:ActiveCooldownLeft(ECLIPSE.Id), start, "nobody eligible: no progress")
			s:Advance(10, state(1))
			Test.truthy(math.abs(s:ActiveCooldownLeft(ECLIPSE.Id) - (start - 5)) < 1e-6, "one player: real time")
			s:Advance(13, state(4))
			local scale = AnomalySpawner.scaleFor(AnomalyConfig.ActiveCooldown, 4)
			Test.truthy(math.abs(s:ActiveCooldownLeft(ECLIPSE.Id) - (start - 5 - 3 * scale)) < 1e-6, "scaled")
			local before = s:ActiveCooldownLeft(ECLIPSE.Id)
			s:Advance(13 + 3600, state(1))
			Test.truthy(
				math.abs(s:ActiveCooldownLeft(ECLIPSE.Id) - (before - AnomalyConfig.ActiveCooldown.MaxStep)) < 1e-6,
				"a long gap counts at most MaxStep"
			)
		end)

		Test.it("a removed Legendary waits at least its full cooldown of eligible time", function()
			for seed = 1, 20 do
				local s = spawner(seed)
				s:MarkRemoved(ECLIPSE.Id, 0)
				local left = s:ActiveCooldownLeft(ECLIPSE.Id)
				local cd = ECLIPSE.Spawn.RespawnCooldown
				Test.truthy(left >= cd and left <= cd * (1 + AnomalyConfig.ActiveCooldown.Jitter) + 1e-6, `{left}`)
				Test.eq(select(2, s:Validate(ECLIPSE.Id, siteZero[1].Id, 0, state(1))), "type on cooldown")
			end
		end)

		Test.it("keeps tier shares fixed when a tier has nothing to spawn (R5)", function()
			-- Blackwood: Commons all capped -> those checks spawn nothing, Rare stays ~8 %.
			local points = {}
			for _, p in rt:require(SERVER .. ".World.ZoneLayout").SpawnPoints do
				table.insert(points, { Id = p.Id, Zone = "Blackwood", Position = p.Position, Tags = p.Tags })
			end
			local s = AnomalySpawner.new({
				Zone = "Blackwood",
				MaxActive = 50,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = 0,
			}, Defs.List, points, Rng.new(7))
			local st = state(1)
			for _, d in Defs.List do
				if d.Rarity == "Common" then
					st.ActiveByDef[d.Id] = d.Spawn.MaxActive
				end
			end
			local rare, uncommon, nothing, n = 0, 0, 0, 4000
			for _ = 1, n do
				local d = s:Choose(0, st)
				if d == nil then
					nothing += 1
				elseif d.Rarity == "Rare" then
					rare += 1
				elseif d.Rarity == "Uncommon" then
					uncommon += 1
				end
			end
			local weights = AnomalyConfig.RarityWeights
			local total = weights.Common + weights.Uncommon + weights.Rare -- Blackwood tiers
			near(rare / n, weights.Rare / total, 0.03, "Rare keeps its share")
			near(nothing / n, weights.Common / total, 0.04, "capped Commons spawn nothing")
			Test.truthy(uncommon > 0)
		end)

		Test.it("never offers tiers the zone has no species of", function()
			local s = spawner(9, false)
			local st = state(1)
			for _ = 1, 500 do
				local d = s:Choose(0, st)
				if d then
					Test.truthy(table.find(d.Spawn.Zones, "SiteZero"), d.Id)
				end
			end
		end)
	end)

	Test.describe("Eligible explorers (ZonePresence)", function()
		local cfg = AnomalyConfig.Presence

		Test.it("counts a player who has stayed and moved", function()
			local zp = ZonePresence.new(cfg)
			for t = 0, 60, 5 do
				zp:Update("A", "SiteZero", Vector3.new(t * 2, 0, 0), t)
			end
			Test.truthy(zp:IsEligible("A", "SiteZero", 60))
			Test.eq(zp:Count("SiteZero", 60), 1)
			Test.falsy(zp:IsEligible("A", "HollowMines", 60), "other zone")
		end)

		Test.it("ignores idle players, fresh arrivals and zone hoppers", function()
			local zp = ZonePresence.new(cfg)
			for t = 0, 300, 5 do
				zp:Update("Idle", "SiteZero", Vector3.new(1, 0, 1), t)
			end
			Test.falsy(zp:IsEligible("Idle", "SiteZero", 300), "AFK")
			zp:Update("New", "SiteZero", Vector3.zero, 290)
			zp:Update("New", "SiteZero", Vector3.new(80, 0, 0), 300)
			Test.falsy(zp:IsEligible("New", "SiteZero", 300), "under MinDwell")
			for t = 0, 120, 5 do
				local zone = if t % 20 == 0 then nil else "SiteZero"
				zp:Update("Hop", zone, Vector3.new(t, 0, 0), t)
			end
			Test.falsy(zp:IsEligible("Hop", "SiteZero", 120), "hopping restarts the dwell time")
		end)

		Test.it("forgets players who leave", function()
			local zp = ZonePresence.new(cfg)
			for t = 0, 60, 5 do
				zp:Sync({ { Key = "A", Zone = "SiteZero", Position = Vector3.new(t * 2, 0, 0) } }, t)
			end
			Test.eq(zp:Count("SiteZero", 60), 1)
			zp:Sync({}, 65)
			Test.eq(zp:Count("SiteZero", 65), 0)
		end)
	end)

	Test.describe("Chambers E and F", function()
		local FacilityBuilder = rt:require(SERVER .. ".World.FacilityBuilder")
		local FacilityLayout = rt:require(SERVER .. ".World.FacilityLayout")
		local UpgradeVisuals = rt:require(SERVER .. ".World.UpgradeVisuals")
		local LayoutValidator = rt:require(SERVER .. ".World.LayoutValidator")
		local WorldLayout = rt:require(SERVER .. ".World.WorldLayout")
		local plotCF = roblox.CFrame.new(400, 0, 400)

		Test.it("builds a six-chamber facility inside its plot and the part budget", function()
			local model = FacilityBuilder.build(1, plotCF, roblox.Instance.new("Folder")).Model
			for _, slot in { "C", "D", "E", "F" } do
				local room = FacilityBuilder.buildExpansionChamber(model, plotCF, slot)
				Test.truthy(room, slot)
				Test.eq(room.Name, "ContainmentChamber" .. slot)
				for _, device in { "TransferTerminal", "FeedingHatch", "SurveillancePanel", "StabilizerTerminal" } do
					Test.truthy(room:FindFirstChild(device), `{slot} {device}`)
				end
				Test.eq(FacilityBuilder.buildExpansionChamber(model, plotCF, slot), nil, slot .. " once")
				UpgradeVisuals.reinforceChamber(room)
				UpgradeVisuals.feeder(room)
			end
			UpgradeVisuals.backupPower(model)
			local parts, half = 0, FacilityLayout.PlotSize.X / 2 + 0.01
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
					local p = plotCF:PointToObjectSpace(d.CFrame.Position)
					Test.truthy(math.abs(p.X) <= half and math.abs(p.Z) <= half, d:GetFullName() .. " inside")
					Test.truthy(d.Anchored and not d.CanTouch, d.Name .. " anchored, untouchable")
				end
			end
			print(string.format("        six-chamber facility: %d parts", parts))
			Test.lessOrEqual(parts, 520, "same budget as the four-chamber facility")
			Test.eq(#LayoutValidator.check(WorldLayout, FacilityLayout, 8), 0, "layout validator clean")
		end)
	end)
end
