--!nonstrict
-- Phase 7E balance tool: a fresh player's progression over 25 hours of play.
--
-- The money, XP, contracts, ranks and purchases go through the game's real Ledger,
-- Progression and Upgrades modules with the real EconomyConfig, ZoneAccess and
-- ContainmentConfig. What the player meets comes from the rarity simulation
-- (one player, per zone). The player follows a simple, sensible policy:
--   * explore the deepest zone they may enter that still has something useful
--     (a species to discover, a capture a contract wants, or a better earner)
--   * scan every new species; capture what is worth a cell (a free inventory slot
--     is needed: captured anomalies only leave the inventory into a chamber)
--   * go home to store better earners, buy the next upgrade on the list, and keep
--     chambers maintained (needs start on the real intervals; away from home a
--     chamber drains at half speed and never breaches, as in the game)
--   * join every world event they are eligible for (solo payouts)
-- "Waiting" is play time with nothing left to do but earn credits for the next
-- purchase: every reachable species discovered, chambers holding the best earners
-- available, no contract in reach, and the next upgrade not yet affordable.
--
-- Assumptions are listed in docs/BALANCE_REPORT.md. Offline time is ignored:
-- nothing accrues offline (Phase 6 rules), so only play time matters.

local ProgressionSim = {}

local STEP = 5
local TRAVEL = { Blackwood = 45, HollowMines = 70, SiteZero = 80 }
local SCAN_TIME = 10
local CAPTURE_WALK = 25
local MAINTAIN_TIME = 8
local RETURN_BELOW = 60 -- go home when an income-weighted chamber falls below this
local PURCHASE_ORDER = {
	"ImprovedScanner",
	"ReinforcedContainment",
	"InventoryExpansion",
	"ThirdChamber",
	"AdvancedScanner",
	"BackupPower",
	"FourthChamber",
	"AutomaticFeeder",
}
ProgressionSim.Checkpoints = { 0.25, 0.5, 1, 3, 10, 25 }

-- Poisson meeting rates per zone and species (meetings per hour, one player).
function ProgressionSim.meetingRates(env, points, Rarity, overrides)
	local out = {}
	for _, zone in { "Blackwood", "HollowMines", "SiteZero" } do
		local r = Rarity.average(
			env,
			{ Zone = zone, Points = points[zone], Players = 1, Hours = 10, Overrides = overrides and overrides[zone] },
			{ 101, 202 }
		)
		out[zone] = {}
		for key, s in r do
			out[zone][key] = s.PerPlayerPerHour
		end
	end
	return out
end

-- opts: { Hours, Seed, Rates, Economy? (EconomyConfig-shaped override), Label }
function ProgressionSim.run(env, opts)
	local EC = opts.Economy or env.EconomyConfig
	local Defs, ZoneAccess, CC = env.Defs, env.ZoneAccess, env.ContainmentConfig
	local rng = env.Rng.new(opts.Seed)
	local ledger = env.Ledger.new({ StartingBalance = EC.StartingBalance, TransactionLogSize = 10 })
	local rarityOf, defByKey = {}, {}
	for _, d in Defs.List do
		rarityOf[d.Key] = d.Rarity
		defByKey[d.Key] = d
	end
	local prog = env.Progression.new(EC, ledger, rarityOf)
	local upgrades = env.Upgrades.new(EC.Upgrades, ledger)
	local P = "player"
	ledger:Open(P, 0)
	prog:Open(P)
	local here = { HasFacility = true, AtFacility = true }
	local order = opts.PurchaseOrder or PURCHASE_ORDER

	local now = 0
	local inventory = {} -- anomaly keys
	local chambers = {} -- { Key, Stability, NeedAt, NeedActive }
	local purchases = {}
	local waiting, atHome, exploring, eventTime, nothingToBuy, stuck = 0, 0, 0, 0, 0, 0
	local uidN = 0
	local entered = {}
	local nextEventAt = 900

	local function owns(id)
		return upgrades:Owns(P, id)
	end
	local function scannerTier()
		return if owns("AdvancedScanner") then 2 elseif owns("ImprovedScanner") then 1 else 0
	end
	local function channelMult()
		return if owns("AdvancedScanner") then 0.7 elseif owns("ImprovedScanner") then 0.85 else 1
	end
	local function capacity()
		return if owns("InventoryExpansion2") then 12 elseif owns("InventoryExpansion") then 8 else 5
	end
	local function slots()
		local n = 2
		for _, id in { "ThirdChamber", "FourthChamber", "FifthChamber", "SixthChamber" } do
			if owns(id) then
				n += 1
			end
		end
		return n
	end
	local function snapshot()
		return prog:Snapshot(P)
	end
	local function discoveredCount()
		local n = 0
		for _, d in Defs.List do
			if prog:HasDiscovered(P, d.Id) then
				n += 1
			end
		end
		return n
	end
	local function canEnter(zoneId)
		local owned = {}
		for _, id in upgrades:Owned(P) do
			owned[id] = true
		end
		local zone = ZoneAccess.get(zoneId)
		return #ZoneAccess.missing(zone, { Rank = snapshot().Rank, Discovered = discoveredCount(), Owned = owned }) == 0
	end
	local function income(key)
		return EC.Income[key] or 0
	end
	-- Proposed: the n-th specimen of one species earns DuplicateFactor^(n-1).
	local duplicateFactor = opts.DuplicateFactor or 1
	local function copiesOf(key, except)
		local n = 0
		for _, c in chambers do
			if c.Key == key and c ~= except then
				n += 1
			end
		end
		return n
	end
	local function canStore(key)
		local req = CC.Requirements[key]
		if req and req.RequiresReinforced and not owns("ReinforcedContainment") then
			return false
		end
		if req and req.RequiresBackupPower and not owns("BackupPower") then
			return false
		end
		return true
	end
	local function scheduleNeed(c)
		local req = CC.Requirements[c.Key]
		local mult = 1
		if c.Key == "Blob" and owns("AutomaticFeeder") then
			mult = 1.65
		end
		c.NeedAt = now + rng:range(req.IntervalMin, req.IntervalMax) * mult
		c.NeedActive = false
	end
	local function worstChamber()
		local worst, index = nil, nil
		for i, c in chambers do
			if worst == nil or income(c.Key) < income(worst.Key) then
				worst, index = c, i
			end
		end
		return worst, index
	end
	local doneCache, doneAt = nil, -1
	local function contractWants(key, event)
		if doneAt ~= now or doneCache == nil then
			doneCache, doneAt = {}, now
			for _, state in snapshot().Contracts do
				doneCache[state.Id] = state.Done
			end
		end
		for _, c in EC.Contracts do
			if c.Event == event and (c.AnomalyKey == key or (c.Rarity and c.Rarity == rarityOf[key])) then
				if not doneCache[c.Id] then
					return true
				end
			end
		end
		return false
	end
	-- Would storing `key` improve the chambers (empty slot, or beats the worst)?
	local function improves(key)
		if not canStore(key) then
			return false
		end
		if #chambers < slots() then
			return true
		end
		local worst = worstChamber()
		if worst == nil then
			return false
		end
		local gain = income(key) * duplicateFactor ^ copiesOf(key, worst)
		local loss = income(worst.Key) * duplicateFactor ^ copiesOf(worst.Key, worst)
		return gain > loss
	end
	local function credit(amount, reason)
		amount = math.floor(amount)
		if amount > 0 then
			ledger:Credit(P, amount, reason, now)
		end
	end

	-- Home visit: store, swap, maintain, buy.
	local function visitHome()
		-- Store into empty chambers, best first.
		table.sort(inventory, function(a, b)
			return income(a) > income(b)
		end)
		local i = 1
		while i <= #inventory do
			local key = inventory[i]
			if canStore(key) and #chambers < slots() then
				table.remove(inventory, i)
				local c = { Key = key, Stability = CC.InitialStability }
				scheduleNeed(c)
				table.insert(chambers, c)
				uidN += 1
				prog:Contained(P, key, "c" .. uidN, now)
				now += 6
			else
				i += 1
			end
		end
		-- Proposed "transfer to the archive": send away captured anomalies that would
		-- never be stored (nothing paid), so the inventory never locks up.
		if opts.CanArchive then
			local worst = worstChamber()
			for j = #inventory, 1, -1 do
				local key = inventory[j]
				if #chambers >= slots() and worst and income(key) <= income(worst.Key) then
					table.remove(inventory, j)
					now += 3
				end
			end
		end
		-- Swap: retrieve the worst earner (needs a free cell) to store a better one.
		for _, key in table.clone(inventory) do
			local worst, index = worstChamber()
			if
				worst
				and canStore(key)
				and income(key) > income(worst.Key)
				and worst.Stability >= CC.RetrieveMinStability
				and #inventory < capacity()
			then
				table.remove(chambers, index)
				table.insert(inventory, worst.Key)
				table.remove(inventory, table.find(inventory, key))
				local c = { Key = key, Stability = CC.InitialStability }
				scheduleNeed(c)
				table.insert(chambers, c)
				uidN += 1
				prog:Contained(P, key, "c" .. uidN, now)
				now += 10
			end
		end
		for _, c in chambers do
			if c.NeedActive then
				local req = CC.Requirements[c.Key]
				c.Stability = math.min(100, c.Stability + (req.RestoreBonus or 10))
				prog:Maintained(P, c.Key, now)
				scheduleNeed(c)
				now += MAINTAIN_TIME + 4 * #(req.Steps or {})
			end
		end
		for _, id in order do
			if not owns(id) then
				local bought = upgrades:Buy(P, id, here, now)
				if bought then
					table.insert(purchases, { Id = id, At = now })
				end
			end
		end
	end

	local function nextPurchase()
		for _, id in order do
			if not owns(id) then
				return upgrades:Find(id)
			end
		end
		return nil
	end

	-- Is there anything useful left in `zone`?
	local function zoneValue(zone)
		local value = 0
		for key, rate in opts.Rates[zone] do
			if rate > 0 then
				local d = defByKey[key]
				if not prog:HasDiscovered(P, d.Id) then
					value += 3
				end
				local tierOk = (d.Capture.ScannerTier or 0) <= scannerTier()
				if tierOk and #inventory < capacity() then
					if contractWants(key, "Captured") or contractWants(key, "Contained") then
						value += 2
					end
					if improves(key) then
						value += 1 + income(key) / 1000
					end
				end
			end
		end
		return value
	end
	local function chooseZone()
		local best, bestValue = "Blackwood", -1
		for _, zone in { "Blackwood", "HollowMines", "SiteZero" } do
			if canEnter(zone) then
				local v = zoneValue(zone)
				if v >= bestValue then -- ties go to the deeper zone
					best, bestValue = zone, v
				end
			end
		end
		return best, bestValue
	end

	local checkpoints = {}
	local cpIndex = 1
	local lastEarned = 0
	local zone = "Blackwood"
	local function payEvent()
		local snap = snapshot()
		local weights, byId = {}, {}
		for _, id in { "PowerFailure", "ContainmentCrisis", "AnomalousSurge", "RealityCollapse" } do
			local def = env.EventDefinitions.get(id)
			local ok = true
			if id == "PowerFailure" or id == "ContainmentCrisis" then
				ok = snap.Rank >= env.EventDefinitions.Protection.MinRank
					and (id ~= "ContainmentCrisis" or #chambers > 0)
			elseif id == "RealityCollapse" then
				ok = canEnter("SiteZero")
			end
			if ok then
				weights[id] = def.Weight
				byId[id] = def
			end
		end
		local id = rng:weighted(weights)
		if id == nil then
			return
		end
		local def = byId[id]
		local r = def.Reward
		local contributions
		if id == "PowerFailure" then
			contributions = env.EventDefinitions.scaled(def.Tuning.Generators, 1)
		elseif id == "ContainmentCrisis" then
			contributions = math.max(1, math.min(env.EventDefinitions.scaled(def.Tuning.Target, 1), #chambers))
		elseif id == "AnomalousSurge" then
			contributions = env.EventDefinitions.scaled(def.Tuning.Target, 1)
		else
			contributions = env.EventDefinitions.scaled(def.Tuning.Tears, 1)
				+ env.EventDefinitions.scaled(def.Tuning.Pylons, 1)
		end
		local success = rng:chance(0.85)
		local share = if success then 1 else r.FailureShare
		local credits = (r.Credits + r.PerContribution * math.min(contributions, r.MaxContributions)) * share
		credit(credits, "Event")
		prog:AddXp(P, math.floor(r.Xp * share))
		local spend = def.Duration * 0.8
		eventTime += spend
		return spend
	end

	local hours = opts.Hours
	while cpIndex <= #ProgressionSim.Checkpoints and ProgressionSim.Checkpoints[cpIndex] <= hours do
		-- Checkpoints.
		while cpIndex <= #ProgressionSim.Checkpoints and now >= ProgressionSim.Checkpoints[cpIndex] * 3600 do
			local snap = snapshot()
			local zones = {}
			for _, z in { "Blackwood", "HollowMines", "SiteZero" } do
				if canEnter(z) then
					table.insert(zones, z)
				end
			end
			local perMin = 0
			for _, c in chambers do
				perMin += income(c.Key)
			end
			local owned = {}
			for _, p in purchases do
				table.insert(owned, p.Id)
			end
			local earned = ledger:Earned(P)
			local window = (ProgressionSim.Checkpoints[cpIndex] - (ProgressionSim.Checkpoints[cpIndex - 1] or 0)) * 60
			table.insert(checkpoints, {
				Hours = ProgressionSim.Checkpoints[cpIndex],
				Balance = ledger:Balance(P),
				Earned = earned,
				EarnedPerMin = (earned - lastEarned) / window,
				ChamberIncome = perMin,
				Chambers = table.concat(
					(function()
						local t = {}
						for _, c in chambers do
							table.insert(t, c.Key)
						end
						return t
					end)(),
					", "
				),
				Inventory = #inventory .. "/" .. capacity(),
				Purchases = owned,
				Discovered = discoveredCount(),
				Rank = snap.Rank,
				RankName = snap.RankName,
				Zones = zones,
				Waiting = waiting,
				NothingToBuy = nothingToBuy,
				Stuck = stuck,
				AtHome = atHome,
				Events = eventTime,
				Zone = zone,
			})
			lastEarned = earned
			cpIndex += 1
		end

		local t0 = now
		local wasDone = nextPurchase() == nil
		-- World event?
		if now >= nextEventAt then
			local spent = payEvent() or 0
			now += spent
			local S = env.EventDefinitions.Schedule
			nextEventAt = now + rng:range(S.IntervalMin, S.IntervalMax)
		else
			-- Decide: home or explore.
			local goHome = false
			local nextUp = nextPurchase()
			if nextUp and ledger:Balance(P) >= nextUp.Price then
				goHome = true
			end
			-- A better earner is only worth a trip if it can actually go in: an empty
			-- chamber, or a free inventory cell to take the worst one out (retrieving
			-- needs a free cell, and captured anomalies cannot be released).
			for _, key in inventory do
				if improves(key) and (#chambers < slots() or #inventory < capacity()) then
					goHome = true
				end
			end
			local weighted, weight = 0, 0
			for _, c in chambers do
				weighted += c.Stability * math.max(1, income(c.Key))
				weight += math.max(1, income(c.Key))
			end
			if weight > 0 and weighted / weight < RETURN_BELOW then
				goHome = true
			end
			local needs = 0
			for _, c in chambers do
				if c.NeedActive then
					needs += 1
				end
			end
			local bestZone, value = chooseZone()
			if goHome then
				now += TRAVEL[zone]
				visitHome()
				atHome += now - t0
				zone = bestZone
				now += TRAVEL[zone]
			elseif value <= 0 then
				-- Nothing useful anywhere: stay home and tend the chambers (waiting).
				now += STEP
				if needs > 0 then
					visitHome()
				end
				waiting += now - t0
			else
				if bestZone ~= zone then
					now += TRAVEL[zone] + TRAVEL[bestZone]
					zone = bestZone
				end
				if not entered[zone] then
					entered[zone] = true
					prog:EnteredZone(P, zone, now)
				end
				-- Explore one step: meetings arrive at the simulated rates.
				now += STEP
				exploring += STEP
				for key, rate in opts.Rates[zone] do
					if rng:chance(rate * STEP / 3600) then
						local d = defByKey[key]
						uidN += 1
						local uid = "w" .. uidN
						if not prog:HasDiscovered(P, d.Id) then
							prog:Discovered(P, d.Id, key, now)
							now += SCAN_TIME
						end
						local tierOk = (d.Capture.ScannerTier or 0) <= scannerTier()
						local wanted = improves(key)
							or contractWants(key, "Captured")
							or contractWants(key, "Contained")
						-- Do not carry two of the same unless both would be stored.
						if tierOk and wanted and #inventory < capacity() and not table.find(inventory, key) then
							now += CAPTURE_WALK + d.Capture.ChannelTime * channelMult()
							prog:Captured(P, key, uid, now)
							table.insert(inventory, key)
						end
					end
				end
			end
		end

		-- Chambers run for the elapsed time: income, needs, drain and recovery.
		local dt = now - t0
		if wasDone then
			nothingToBuy += dt
		end
		if #inventory >= capacity() and #chambers >= slots() then
			stuck += dt
		end
		local home = false
		for _, c in chambers do
			local req = CC.Requirements[c.Key]
			if not c.NeedActive and now >= c.NeedAt then
				c.NeedActive = true
			end
			if c.NeedActive then
				local decay = req.DecayPerSecond * (if owns("ReinforcedContainment") then 0.75 else 1)
				decay *= if home then 1 else CC.AwayDecayMultiplier
				c.Stability = math.max(CC.AwayFloor, c.Stability - decay * dt)
			else
				c.Stability = math.min(100, c.Stability + CC.RecoverPerSecond * dt)
			end
			local before = 0
			for _, other in chambers do
				if other == c then
					break
				end
				if other.Key == c.Key then
					before += 1
				end
			end
			local earned = income(c.Key) * duplicateFactor ^ before * (c.Stability / 100) * dt / 60
			c.Carry = (c.Carry or 0) + earned
			local whole = math.floor(c.Carry)
			if whole > 0 then
				c.Carry -= whole
				credit(whole, "Research")
				prog:Researched(P, whole)
			end
			prog:SecureTick(P, c.Key .. tostring(c), c.Stability, true, dt, now)
		end
		-- "Waiting" also counts exploring that can only earn (no useful encounters
		-- left) while the next purchase is out of reach: handled by value <= 0 above.
	end
	return { Label = opts.Label, Checkpoints = checkpoints, Purchases = purchases }
end

local function fmtTime(seconds)
	if seconds >= 3600 then
		return string.format("%.1f h", seconds / 3600)
	end
	return string.format("%d min", math.floor(seconds / 60 + 0.5))
end

function ProgressionSim.print(result)
	print(`\n### Progression: {result.Label}`)
	print(
		"| Play time | Earned (total) | Credits/min in window | Chamber income/min | Balance | Rank | Species | Zones open | Waiting | Nothing left to buy | Inventory locked |"
	)
	print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for _, c in result.Checkpoints do
		print(
			string.format(
				"| %s | %d | %.0f | %d | %d | %d %s | %d | %s | %s | %s | %s |",
				fmtTime(c.Hours * 3600),
				c.Earned,
				c.EarnedPerMin,
				c.ChamberIncome,
				c.Balance,
				c.Rank,
				c.RankName,
				c.Discovered,
				table.concat(c.Zones, ", "),
				fmtTime(c.Waiting),
				fmtTime(c.NothingToBuy),
				fmtTime(c.Stuck)
			)
		)
	end
	print("\nChambers at each checkpoint:")
	for _, c in result.Checkpoints do
		print(
			`- {fmtTime(c.Hours * 3600)}: {c.Chambers} (inventory {c.Inventory}, home {fmtTime(c.AtHome)}, events {fmtTime(
				c.Events
			)})`
		)
	end
	print("\nPurchases:")
	for _, p in result.Purchases do
		print(`- {p.Id} at {fmtTime(p.At)}`)
	end
end

function ProgressionSim.report(env, points, Rarity, Proposal)
	local rates = ProgressionSim.meetingRates(env, points, Rarity)
	local results = {}
	for _, seed in { 1, 2, 3 } do
		local r =
			ProgressionSim.run(env, { Hours = 25, Seed = seed, Rates = rates, Label = `current rules, seed {seed}` })
		ProgressionSim.print(r)
		table.insert(results, r)
	end
	if Proposal and Proposal.Economy then
		local proposedRates = ProgressionSim.meetingRates(env, points, Rarity, Proposal.SpawnOverrides)
		local economy = Proposal.Economy(env.EconomyConfig)
		local r = ProgressionSim.run(env, {
			Hours = 25,
			Seed = 1,
			Rates = proposedRates,
			Economy = economy,
			PurchaseOrder = Proposal.purchaseOrder(),
			CanArchive = true,
			DuplicateFactor = Proposal.DuplicateFactor,
			Label = "proposed income and spawn rules, seed 1",
		})
		ProgressionSim.print(r)
	end
	return results
end

return ProgressionSim
