--!nonstrict
-- Phase 7D: Phase 7C follow-ups (natural Mythic spawning by seeded simulation,
-- co-operative recapture of the Eclipse and the Unknown) and world events
-- (definitions, scheduler, runs and rewards, rules, containment pressure, crisis
-- assists, surge spawn weights, balance).

local roblox = require("@lune/roblox")
local Instance, Vector3 = roblox.Instance, roblox.Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local EventDefinitions = rt:require("ReplicatedStorage.Shared.Events.EventDefinitions")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local Remotes = rt:require("ReplicatedStorage.Shared.Net.Remotes")
	local Keys = rt:require("ReplicatedStorage.Shared.Keys")
	local ZoneInfo = rt:require("ReplicatedStorage.Shared.ZoneInfo")
	local Rng = rt:require(SERVER .. ".Util.Rng")
	local AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
	local AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig")
	local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local Manager = rt:require(SERVER .. ".Containment.ContainmentManager")
	local SiteZeroBuilder = rt:require(SERVER .. ".World.SiteZeroBuilder")
	local EventScheduler = rt:require(SERVER .. ".Events.EventScheduler")
	local EventRun = rt:require(SERVER .. ".Events.EventRun")
	local EventRules = rt:require(SERVER .. ".Events.EventRules")

	local ECLIPSE = Defs.get("CTU-009")
	local UNKNOWN = Defs.get("CTU-010")
	local Schedule = EventDefinitions.Schedule
	local function def(id)
		return EventDefinitions.get(id)
	end

	---------------------------------------------------------------------------
	-- Phase 7C follow-ups
	---------------------------------------------------------------------------
	Test.describe("Natural Mythic spawning (seeded simulation)", function()
		local built = SiteZeroBuilder.build(Instance.new("Folder"))
		local residents = {}
		for _, d in Defs.List do
			if table.find(d.Spawn.Zones, "SiteZero") then
				table.insert(residents, d)
			end
		end
		local depthOf = {}
		for _, p in built.SpawnPoints do
			depthOf[p.Id] = p.Depth or 0
		end

		-- Runs the real spawner with the real config for `hours`, one check every
		-- SpawnInterval. Each anomaly lives 60-240 s (captured or despawned), then is
		-- removed, which starts its species' RespawnCooldown. One player waits at the
		-- safe entry (zonePlayers says how many count as inside the zone).
		local function simulate(seed, hours, zonePlayers)
			local rng, life = Rng.new(seed), Rng.new(seed + 1000)
			local spawner = AnomalySpawner.new({
				Zone = "SiteZero",
				MaxActive = AnomalyConfig.ZoneMaxActive.SiteZero,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = AnomalyConfig.PointCooldown,
			}, residents, built.SpawnPoints, rng)
			local arrival = SiteZeroBuilder.arrival("Zone").Position
			local alive, counts, log = {}, {}, {}
			local lastUnknownRemoved = nil
			local maxUnknownAlive = 0
			local step = AnomalyConfig.SpawnInterval
			for i = 1, math.floor(hours * 3600 / step) do
				local t = i * step
				for j = #alive, 1, -1 do
					if alive[j].Until <= t then
						spawner:MarkRemoved(alive[j].Id, t)
						if alive[j].Id == UNKNOWN.Id then
							lastUnknownRemoved = t
						end
						table.remove(alive, j)
					end
				end
				local byDef, occupied = {}, {}
				for _, a in alive do
					byDef[a.Id] = (byDef[a.Id] or 0) + 1
					occupied[a.Point] = true
				end
				local state = {
					ActiveByDef = byDef,
					ActiveTotal = #alive,
					OccupiedPoints = occupied,
					PlayerPositions = { arrival },
					ZonePlayers = zonePlayers,
				}
				local d, point = spawner:Choose(t, state)
				if d then
					assert(spawner:Validate(d.Id, point.Id, t, state))
					spawner:MarkSpawned(point.Id, t)
					table.insert(alive, { Id = d.Id, Point = point.Id, Until = t + life:range(60, 240) })
					counts[d.Key] = (counts[d.Key] or 0) + 1
					if d.Id == UNKNOWN.Id then
						table.insert(log, { At = t, Depth = depthOf[point.Id], After = lastUnknownRemoved })
					end
				end
				local unknownAlive = 0
				for _, a in alive do
					if a.Id == UNKNOWN.Id then
						unknownAlive += 1
					end
				end
				maxUnknownAlive = math.max(maxUnknownAlive, unknownAlive)
			end
			return counts, log, maxUnknownAlive
		end

		local HOURS = 10
		local results = {}
		for seed = 1, 3 do
			results[seed] = { simulate(seed, HOURS, 1) }
		end

		Test.it("spawns the Unknown naturally, under its rules, in every seed", function()
			for seed, r in results do
				local counts, log, maxAlive = r[1], r[2], r[3]
				Test.truthy((counts.Unknown or 0) >= 1, `seed {seed}: at least one natural Unknown`)
				Test.eq(maxAlive, 1, "never two at once")
				for _, s in log do
					Test.truthy(s.Depth >= UNKNOWN.Spawn.Conditions.MinDepth, "deep points only")
					if s.After then
						Test.truthy(s.At - s.After >= UNKNOWN.Spawn.RespawnCooldown, "respawn cooldown kept")
					end
				end
				print(
					string.format(
						"        seed %d over %dh: Unknown %.2f/h, Eclipse %.2f/h, Watcher %.1f/h, Shade %.1f/h",
						seed,
						HOURS,
						(counts.Unknown or 0) / HOURS,
						(counts.Eclipse or 0) / HOURS,
						(counts.Watcher or 0) / HOURS,
						(counts.Shade or 0) / HOURS
					)
				)
			end
		end)

		Test.it("keeps the Unknown the rarest species and cooldown-bound", function()
			for _, r in results do
				local counts = r[1]
				Test.truthy((counts.Unknown or 0) < (counts.Eclipse or 0), "rarer than the Eclipse")
				for key, n in counts do
					if key ~= "Unknown" then
						Test.truthy((counts.Unknown or 0) < n, "rarer than " .. key)
					end
				end
				-- At most one per RespawnCooldown (plus its own lifetime).
				Test.lessOrEqual(counts.Unknown or 0, math.ceil(HOURS * 3600 / UNKNOWN.Spawn.RespawnCooldown), "bound")
			end
		end)

		Test.it("never spawns the Unknown with nobody inside Site Zero", function()
			local counts = simulate(7, 3, 0)
			Test.eq(counts.Unknown or 0, 0)
			Test.truthy((counts.Shade or 0) > 0, "other species still spawn")
		end)
	end)

	Test.describe("Co-operative recapture (Eclipse and Unknown)", function()
		local function setup()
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
			}, CaptureInventory.new(5), Equipment.Scanner, ContainmentConfig.Recapture)
			return m, w
		end
		local function escaped(w, uid, d)
			local capture = table.clone(d.Capture)
			capture.ChannelTime *= ContainmentConfig.Recapture.ChannelMultiplier
			w.anomalies[uid] = {
				Uid = uid,
				AnomalyId = d.Id,
				Position = Vector3.zero,
				Capturable = true,
				Recapture = true,
				Capture = capture,
			}
			return capture.ChannelTime
		end
		-- Beams with `helpers` from t=0 in 0.5 s steps; returns when it succeeded and the events.
		local function beam(m, uid, helpers, until_, onStep)
			for _, h in helpers do
				assert(m:Start(h, uid, 0))
			end
			local t = 0
			while t < until_ do
				t += 0.5
				if onStep then
					onStep(t)
				end
				local successes = {}
				for _, e in m:Tick(t) do
					if e.Kind == "Success" then
						table.insert(successes, e)
					end
				end
				if #successes > 0 then
					return t, successes
				end
			end
			return nil, {}
		end

		for _, d in { ECLIPSE, UNKNOWN } do
			Test.it(d.Key .. ": two helpers share one bar and finish faster than one", function()
				local m, w = setup()
				local duration = escaped(w, "R1", d)
				local a, b = { Name = "A" }, { Name = "B" }
				-- A helper needs no scanner upgrade for a recapture.
				w.players[a] = { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 0 }
				w.players[b] = { Position = Vector3.new(-5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 0 }
				local doneAt, successes = beam(m, "R1", { a, b }, duration + 5)
				Test.truthy(doneAt, "recaptured together")
				local together = duration / (1 + ContainmentConfig.Recapture.HelperBonus)
				Test.truthy(math.abs(doneAt - together) <= 0.5, `took {doneAt}s, expected ~{together}s`)
				Test.eq(#successes, 2, "both helpers credited")
				for _, e in successes do
					Test.truthy(e.Recapture, "recapture success")
					Test.eq(e.Helpers, 2)
				end

				local solo, wsolo = setup()
				escaped(wsolo, "R2", d)
				wsolo.players[a] = w.players[a]
				local soloAt = beam(solo, "R2", { a }, duration + 5)
				Test.truthy(soloAt and soloAt > doneAt, "solo is slower")
			end)

			Test.it(d.Key .. ": progress survives one helper being disrupted", function()
				local m, w = setup()
				local duration = escaped(w, "R3", d)
				local a, b = { Name = "A" }, { Name = "B" }
				w.players[a] = { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 2 }
				w.players[b] = { Position = Vector3.new(-5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 2 }
				local disrupt = d.Tuning.ScannerDisrupt or d.Tuning.FoldDisrupt or 2.5
				local doneAt = beam(m, "R3", { a, b }, duration * 2, function(t)
					if t == 3 then
						m:Disrupt(a, t, disrupt) -- a blackout / fold catches A
					elseif t == 3 + disrupt + 0.5 then
						m:Start(a, "R3", t) -- A comes back
					end
				end)
				Test.truthy(doneAt and doneAt < duration, `recaptured at {doneAt}s despite the disruption`)
			end)
		end
	end)

	---------------------------------------------------------------------------
	-- World events
	---------------------------------------------------------------------------
	Test.describe("World event definitions", function()
		Test.it("defines the four events with the brief's durations", function()
			Test.eq(#EventDefinitions.List, 4)
			Test.eq(def("PowerFailure").Duration, 180)
			Test.eq(def("ContainmentCrisis").Duration, 300)
			Test.eq(def("AnomalousSurge").Duration, 300)
			Test.eq(def("RealityCollapse").Duration, 480)
		end)

		Test.it("starts with a 20-35 minute gap and gives advance warning", function()
			Test.eq(Schedule.IntervalMin, 20 * 60)
			Test.eq(Schedule.IntervalMax, 35 * 60)
			Test.truthy(Schedule.WarningTime >= 15, "warning time")
			for _, d in EventDefinitions.List do
				Test.truthy(string.find(d.Warning, "{seconds}", 1, true), d.Id .. " warning says when")
				Test.truthy(d.Cooldown >= Schedule.IntervalMin, d.Id .. " cooldown at least one gap")
				Test.truthy(d.Reward.MinScore >= 1, d.Id .. " needs participation")
				Test.truthy(d.Reward.FailureShare >= 0 and d.Reward.FailureShare < 1, d.Id .. " failure share")
			end
		end)

		Test.it("makes Reality Collapse the rarest event", function()
			for _, d in EventDefinitions.List do
				if d.Id ~= "RealityCollapse" then
					Test.truthy(def("RealityCollapse").Weight < d.Weight, "rarer than " .. d.Id)
				end
			end
			Test.truthy(def("RealityCollapse").Cooldown >= 60 * 60, "long cooldown")
		end)

		Test.it("surges only rarer tiers, never Common or Mythic", function()
			local mults = def("AnomalousSurge").Tuning.WeightMultipliers
			Test.eq(mults.Common, nil)
			Test.eq(mults.Mythic, nil)
			Test.truthy(mults.Rare > 1 and mults.Epic > 1, "Rare and Epic boosted")
			for zone in def("AnomalousSurge").Tuning.Zones do
				Test.truthy(ZoneInfo.Zones[zone], zone .. " is a real zone")
			end
		end)

		Test.it("scales targets with players and formats warnings", function()
			local spec = { Base = 3, PerExtraPlayer = 2, Max = 9 }
			Test.eq(EventDefinitions.scaled(spec, 1), 3)
			Test.eq(EventDefinitions.scaled(spec, 0), 3, "never below solo")
			Test.eq(EventDefinitions.scaled(spec, 3), 7)
			Test.eq(EventDefinitions.scaled(spec, 10), 9, "capped")
			Test.eq(EventDefinitions.format("in {zone} in {seconds}s", { seconds = 30, zone = "X" }), "in X in 30s")
		end)

		Test.it("has a server-to-client remote and replicated attributes", function()
			Test.eq(Remotes.Events.WorldEvent.Direction, "ServerToClient")
			Test.eq(Keys.Attributes.WorldEvent, "WorldEvent")
			Test.eq(Keys.Attributes.CrisisAssist, "CrisisAssist")
		end)
	end)

	Test.describe("Event scheduler", function()
		local function eligibleAll()
			local e = {}
			for _, d in EventDefinitions.List do
				e[d.Id] = true
			end
			return e
		end

		Test.it("waits FirstMin-FirstMax for the first event", function()
			for seed = 1, 20 do
				local s = EventScheduler.new(Schedule, EventDefinitions.List, Rng.new(seed), 100)
				Test.truthy(s.NextAt >= 100 + Schedule.FirstMin and s.NextAt <= 100 + Schedule.FirstMax)
				Test.falsy(s:Due(100 + Schedule.FirstMin - 1), "not before")
			end
		end)

		Test.it("warns, starts, expires, and never stacks", function()
			local s = EventScheduler.new(Schedule, EventDefinitions.List, Rng.new(3), 0)
			local d = def("PowerFailure")
			local current = s:Begin(d, 10)
			Test.eq(current.Phase, "Warning")
			Test.eq(select(2, s:Begin(def("AnomalousSurge"), 11)), "Busy", "one major event at a time")
			Test.falsy(s:Due(99999), "not due while one is current")
			Test.eq(s:Advance(10 + Schedule.WarningTime - 1), nil)
			Test.eq(s:Advance(10 + Schedule.WarningTime), "Started")
			Test.eq(s:Phase(), "Active")
			Test.eq(s:Advance(10 + Schedule.WarningTime + d.Duration - 1), nil)
			Test.eq(s:Advance(10 + Schedule.WarningTime + d.Duration), "Expired")
			local ended = s:Finish(300)
			Test.eq(ended.Def.Id, "PowerFailure")
			Test.eq(s:Phase(), "Idle")
			Test.truthy(s.NextAt >= 300 + Schedule.IntervalMin and s.NextAt <= 300 + Schedule.IntervalMax, "gap")
			Test.eq(s:CooldownLeft("PowerFailure", 300), d.Cooldown)
		end)

		Test.it("picks only eligible events that are off cooldown", function()
			local s = EventScheduler.new(Schedule, EventDefinitions.List, Rng.new(4), 0)
			for _ = 1, 50 do
				local picked = s:Pick(0, { AnomalousSurge = true })
				Test.eq(picked.Id, "AnomalousSurge")
			end
			s:Begin(def("AnomalousSurge"), 0)
			s:Finish(10)
			Test.eq(s:Pick(20, { AnomalousSurge = true }), nil, "on cooldown")
			Test.eq(s.NextAt, 20 + Schedule.RetryDelay, "retries later")
			Test.eq(s:Pick(20, {}), nil, "nothing eligible")
			Test.eq(s:Pick(10 + def("AnomalousSurge").Cooldown, { AnomalousSurge = true }).Id, "AnomalousSurge")
		end)

		Test.it("runs 2-3 events an hour at most, never overlapping, over a simulated day", function()
			local s = EventScheduler.new(Schedule, EventDefinitions.List, Rng.new(9), 0)
			local counts, intervals, lastEnd = {}, {}, nil
			local busyUntil = -1
			local t = 0
			while t < 24 * 3600 do
				t += 1
				if s:Due(t) then
					local d = s:Pick(t, eligibleAll())
					if d then
						Test.truthy(t > busyUntil, "no overlap")
						s:Begin(d, t)
						counts[d.Id] = (counts[d.Id] or 0) + 1
						if lastEnd then
							table.insert(intervals, t - lastEnd)
						end
					end
				end
				if s:Advance(t) == "Expired" then
					s:Finish(t)
					lastEnd = t
					busyUntil = t
				end
			end
			local total = 0
			for _, n in counts do
				total += n
			end
			for _, gap in intervals do
				Test.truthy(gap >= Schedule.IntervalMin and gap <= Schedule.IntervalMax + Schedule.RetryDelay)
			end
			local perHour = total / 24
			print(string.format(
				"        %d events in 24h (%.2f/h): %s",
				total,
				perHour,
				(function()
					local parts = {}
					for id, n in counts do
						table.insert(parts, id .. "=" .. n)
					end
					table.sort(parts)
					return table.concat(parts, " ")
				end)()
			))
			Test.truthy(perHour >= 1.5 and perHour <= 3, "1.5-3 events per hour")
			Test.truthy((counts.RealityCollapse or 0) < (counts.AnomalousSurge or 0), "collapse is rare")
		end)
	end)

	Test.describe("Event runs, participation and rewards", function()
		local function newRun(id, players)
			local d = def(id)
			return EventRun.new(d, id .. "#1", {
				{ Id = "A", Label = "A", Spec = { Base = 3, PerExtraPlayer = 2, Max = 9 } },
				{ Id = "B", Label = "B", Target = 2 },
			}, players or 1)
		end

		Test.it("counts each token once and never past the target", function()
			local r = newRun("RealityCollapse")
			Test.truthy(r:Contribute(1, "A", 1, "Tear1", 0))
			Test.eq(select(2, r:Contribute(2, "A", 1, "Tear1", 1)), "Duplicate", "same tear twice")
			Test.truthy(r:Contribute(2, "A", 1, "Tear2", 1))
			Test.truthy(r:Contribute(2, "A", 1, "Tear3", 2))
			Test.eq(select(2, r:Contribute(1, "A", 1, "Tear4", 3)), "ObjectiveDone")
			Test.eq(r:Objective("A").Progress, 3)
			Test.eq(select(2, r:Contribute(1, "Z", 1, nil, 3)), "UnknownObjective")
			Test.eq(select(2, r:Contribute("x", "B", 1, nil, 3)), "BadUser")
			Test.eq(select(2, r:Contribute(1, "B", -1, nil, 3)), "BadPoints")
			Test.eq(select(2, r:Contribute(1, "B", 0 / 0, nil, 3)), "BadPoints")
			Test.falsy(r:IsComplete())
			r:Contribute(1, "B", 2, nil, 4)
			Test.truthy(r:IsComplete())
			r:Finish("Success")
			Test.eq(select(2, r:Contribute(1, "B", 1, nil, 5)), "Ended", "nothing after the end")
		end)

		Test.it("scales objectives for solo play and for groups", function()
			Test.eq(newRun("RealityCollapse", 1):Objective("A").Target, 3)
			Test.eq(newRun("RealityCollapse", 4):Objective("A").Target, 9)
			local c = def("RealityCollapse").Tuning
			Test.eq(EventDefinitions.scaled(c.Tears, 1) + EventDefinitions.scaled(c.Pylons, 1), 5, "solo: 5 objects")
		end)

		Test.it("lowers targets when players leave, never below progress", function()
			local r = newRun("RealityCollapse", 4)
			for i = 1, 6 do
				r:Contribute(1, "A", 1, "T" .. i, i)
			end
			r:Rescale(1)
			Test.eq(r:Objective("A").Target, 6, "kept at progress made")
			local r2 = newRun("RealityCollapse", 4)
			r2:Rescale(1)
			Test.eq(r2:Objective("A").Target, 3, "back to the solo target")
			r2:Rescale(10)
			Test.eq(r2:Objective("A").Target, 3, "never raised mid-event")
			Test.eq(r2:Objective("B").Target, 2, "fixed targets unchanged")
		end)

		Test.it("pays only meaningful participants, capped, once", function()
			local d = def("ContainmentCrisis")
			local r = EventRun.new(d, "C#1", { { Id = "S", Label = "S", Target = 50 } }, 1)
			r:Contribute(10, "S", 1, nil, 0) -- below MinScore (2)
			for _ = 1, 20 do
				r:Contribute(20, "S", 1, nil, 1) -- far past MaxContributions
			end
			r:Contribute(30, "S", 2, "R1:30", 2)
			Test.eq(next(r:Payouts()), nil, "nothing while running")
			r:Finish("Success")
			local pay = r:Payouts()
			Test.eq(pay[10], nil, "one action is not enough")
			Test.eq(pay[40], nil, "standing around earns nothing (AFK)")
			Test.eq(pay[20].Credits, d.Reward.Credits + d.Reward.PerContribution * d.Reward.MaxContributions, "capped")
			Test.eq(pay[20].Credits, EventRun.maxPayout(d))
			Test.eq(pay[30].Credits, d.Reward.Credits + d.Reward.PerContribution * 2)
			Test.eq(pay[30].Xp, d.Reward.Xp)
			Test.truthy(r:MarkPaid(20))
			Test.falsy(r:MarkPaid(20), "paid once")
			Test.eq(r:Payouts()[20], nil, "not offered again")
		end)

		Test.it("never asks for more participation than the event allows (solo crisis)", function()
			local d = def("ContainmentCrisis")
			Test.truthy(d.Reward.MinScore > 1, "normally two actions")
			local r = EventRun.new(d, "C#9", { { Id = "S", Label = "S", Target = EventRules.crisisTarget(1, 1) } }, 1)
			Test.eq(r:MinScore(), 1, "one chamber: one action is the whole event")
			r:Contribute(5, "S", 1, nil, 0)
			Test.truthy(r:IsComplete())
			r:Finish("Success")
			Test.eq(r:Payouts()[5].Credits, d.Reward.Credits + d.Reward.PerContribution, "the solo player is paid")
		end)

		Test.it("pays a share on failure and nothing when cancelled", function()
			local d = def("RealityCollapse")
			local failed = EventRun.new(d, "R#1", { { Id = "A", Label = "A", Target = 9 } }, 1)
			failed:Contribute(1, "A", 3, nil, 0)
			failed:Finish("Failed")
			local full = d.Reward.Credits + d.Reward.PerContribution * 3
			Test.eq(failed:Payouts()[1].Credits, math.floor(full * d.Reward.FailureShare))
			local cancelled = EventRun.new(d, "R#2", { { Id = "A", Label = "A", Target = 9 } }, 1)
			cancelled:Contribute(1, "A", 3, nil, 0)
			cancelled:Finish("Cancelled")
			Test.eq(next(cancelled:Payouts()), nil)
			local power = def("PowerFailure")
			local pf = EventRun.new(power, "P#1", { { Id = "G", Label = "G", Target = 3 } }, 1)
			pf:Contribute(1, "G", 1, "Generator1", 0)
			pf:Finish("Failed")
			Test.eq(next(pf:Payouts()), nil, "a failed power failure pays nothing")
		end)

		Test.it("keeps a player's score across a disconnect (keyed by UserId)", function()
			local r = newRun("RealityCollapse", 2)
			r:Contribute(77, "A", 1, "T1", 0)
			-- the player leaves; the run only knows UserIds, so a rejoin continues
			r:Rescale(1)
			r:Contribute(77, "A", 1, "T2", 30)
			Test.eq(r:ScoreOf(77), 2)
			Test.eq(r.Participants[77].Contributions, 2)
		end)
	end)

	Test.describe("Event rules", function()
		local function facts(o)
			local f = { Players = 1, Veterans = 0, VeteranChambers = 0, Enterable = { Blackwood = 1 } }
			for k, v in o or {} do
				f[k] = v
			end
			return f
		end

		Test.it("protects beginners", function()
			Test.truthy(EventRules.isBeginner(1, false))
			Test.truthy(EventRules.isBeginner(5, true), "in the tutorial")
			Test.falsy(EventRules.isBeginner(EventDefinitions.Protection.MinRank, false))
		end)

		Test.it("offers only events that make sense for the players present", function()
			local e = EventRules.eligible(facts())
			Test.falsy(e.PowerFailure, "only beginners: no power failure")
			Test.falsy(e.ContainmentCrisis, "no veteran chambers: no crisis")
			Test.truthy(e.AnomalousSurge, "Blackwood is always open")
			Test.falsy(e.RealityCollapse, "nobody may enter Site Zero")
			e = EventRules.eligible(facts({
				Veterans = 1,
				VeteranChambers = 2,
				Enterable = { Blackwood = 1, SiteZero = 1 },
			}))
			Test.truthy(e.PowerFailure and e.ContainmentCrisis and e.AnomalousSurge and e.RealityCollapse)
			e = EventRules.eligible(facts({ Players = 0, Veterans = 1, VeteranChambers = 1 }))
			for id, ok in e do
				Test.falsy(ok, id .. " with nobody in the server")
			end
		end)

		Test.it("picks a surge zone someone may enter", function()
			local rng = Rng.new(5)
			for _ = 1, 100 do
				Test.eq(EventRules.pickSurgeZone(facts(), rng), "Blackwood")
			end
			local seen = {}
			for _ = 1, 300 do
				seen[EventRules.pickSurgeZone(facts({ Enterable = { Blackwood = 1, HollowMines = 1 } }), rng)] = true
			end
			Test.truthy(seen.Blackwood and seen.HollowMines and not seen.SiteZero)
			Test.eq(EventRules.pickSurgeZone(facts({ Enterable = {} }), rng), nil)
		end)

		Test.it("never asks a crisis for more maintenance than there are chambers", function()
			Test.eq(EventRules.crisisTarget(1, 1), 1, "solo, one chamber")
			Test.eq(EventRules.crisisTarget(1, 4), def("ContainmentCrisis").Tuning.Target.Base)
			Test.eq(EventRules.crisisTarget(8, 30), def("ContainmentCrisis").Tuning.Target.Max)
		end)

		Test.it("aims strikes at players outside the safe entry, a few at a time", function()
			local safe = ZoneInfo.Zones.SiteZero.SafeZone
			local inSafe = Vector3.new((safe.MinX + safe.MaxX) / 2, 0, (safe.MinZ + safe.MaxZ) / 2)
			local out = EventRules.strikeTargets({ inSafe }, 3, safe, Rng.new(1))
			Test.eq(#out, 0, "the safe entry is a rest area")
			local many = {}
			for i = 1, 6 do
				table.insert(many, Vector3.new(-400 - i * 10, 0, -300))
			end
			Test.eq(#EventRules.strikeTargets(many, 3, safe, Rng.new(1)), 3, "at most StrikeTargetsMax")
			Test.truthy(EventRules.inStrike(Vector3.zero, 9, Vector3.new(6, 5, 6)))
			Test.falsy(EventRules.inStrike(Vector3.zero, 9, Vector3.new(7, 0, 7)), "outside the ring")
		end)

		Test.it("leaves time to step out of a collapse strike", function()
			local t = def("RealityCollapse").Tuning
			-- walking at 16 studs/s from the centre clears the ring with time to spare
			Test.truthy(t.StrikeRadius / 16 + 0.5 < t.StrikeWarning, "dodgeable")
			Test.truthy(t.StrikeDamage * 2 < 100, "two hits never kill")
			Test.truthy(t.StrikeInterval > t.StrikeWarning + 2, "a breather between waves")
		end)
	end)

	Test.describe("Containment under events", function()
		local function setup()
			local w = { owners = {}, assist = false, backup = false }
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
					local d = Defs.get(anomalyId)
					return d and d.Key
				end,
				random = function(min, _max)
					return min
				end,
				canAssist = function(_key, _id)
					return w.assist
				end,
			}
			local inventory = CaptureInventory.new(5)
			local m = Manager.new(world, inventory, ContainmentConfig)
			m:AddFacility(1, { "A", "B" })
			m:AddFacility(2, { "A", "B" })
			local owner, other = { Name = "Owner" }, { Name = "Other" }
			w.owners[1], w.owners[2] = owner, other
			local n = 0
			local function store(player, facility, slot, anomalyId)
				n += 1
				local uid = "U" .. n
				assert(inventory:Add(player, { Uid = uid, AnomalyId = anomalyId, CapturedAt = 0 }))
				return assert(m:Store(player, facility, slot, uid, 0))
			end
			return m, w, owner, other, store
		end
		local pf = def("PowerFailure").Tuning
		local function pressure(exempt)
			return {
				DrainPerSecond = pf.DrainPerSecond,
				Floor = pf.Floor,
				BackupPowerMultiplier = pf.BackupPowerMultiplier,
				Exempt = exempt or {},
			}
		end

		Test.it("a power failure drains chambers to its floor, never into a breach", function()
			local m, _, owner, other, store = setup()
			local a = store(owner, 1, "A", "CTU-001")
			local b = store(other, 2, "A", "CTU-001")
			m:SetPressure(pressure({ [2] = true }))
			local breaches = 0
			-- the Blob's own need starts after IntervalMin (240 s), after the event (180 s)
			Test.truthy(def("PowerFailure").Duration < ContainmentConfig.Requirements.Blob.IntervalMin)
			for t = 1, def("PowerFailure").Duration do
				for _, e in m:Tick(1, t) do
					if e.Kind == "Breach" then
						breaches += 1
					end
				end
			end
			Test.eq(breaches, 0, "no breach from the event")
			Test.truthy(a.Stability < 100 and a.Stability >= pf.Floor, `drained to {a.Stability}`)
			-- left alone long enough, pressure alone stops at the floor
			local m2, _, o2, _, s2 = setup()
			local c = s2(o2, 1, "A", "CTU-001")
			c.NextNeedAt = math.huge
			m2:SetPressure(pressure())
			for t = 1, 1000 do
				for _, e in m2:Tick(1, t) do
					Test.truthy(e.Kind ~= "Breach", "no breach")
				end
			end
			Test.eq(math.floor(c.Stability + 0.5), pf.Floor, "held at the floor")
			Test.eq(b.Stability, 100, "a beginner's facility is exempt")
			m:SetPressure(nil)
			for t = 1, 60 do
				m:Tick(1, 1000 + t)
			end
			Test.truthy(a.Stability > pf.Floor, "recovers afterwards")
		end)

		Test.it("Backup Power reduces the pressure", function()
			local m1, _, o1, _, s1 = setup()
			local m2, _, o2, _, s2 = setup()
			local plain = s1(o1, 1, "A", "CTU-001")
			local backed = s2(o2, 1, "A", "CTU-001")
			m2:SetModifiers(1, { BackupPower = true })
			m1:SetPressure(pressure())
			m2:SetPressure(pressure())
			for t = 1, 60 do
				m1:Tick(1, t)
				m2:Tick(1, t)
			end
			Test.truthy(backed.Stability > plain.Stability, `{backed.Stability} vs {plain.Stability}`)
			-- with Backup Power the drain is below natural recovery: no loss at all
			Test.truthy(pf.DrainPerSecond * pf.BackupPowerMultiplier <= ContainmentConfig.RecoverPerSecond)
			Test.truthy(backed.Stability >= 99, "no real loss")
		end)

		Test.it("a crisis brings needs forward, only earlier, only contained chambers", function()
			local m, _, owner, _, store = setup()
			local a = store(owner, 1, "A", "CTU-001")
			local before = a.NextNeedAt
			Test.eq(m:BringNeedsForward(1, 45, 10), 1)
			Test.truthy(a.NextNeedAt <= 10 + 45 and a.NextNeedAt < before)
			Test.eq(m:BringNeedsForward(1, 45, 10), 0, "never later or twice")
			Test.eq(m:BringNeedsForward(2, 45, 10), 0, "empty facility")
			m:Tick(1, a.NextNeedAt)
			Test.truthy(a.NeedActive, "the need starts")
			Test.eq(m:BringNeedsForward(1, 45, a.NextNeedAt), 0, "an active need is left alone")
		end)

		Test.it("lets others assist with maintenance during a crisis, nothing else", function()
			local m, w, owner, other, store = setup()
			local a = store(owner, 1, "A", "CTU-001")
			m:Tick(1, a.NextNeedAt)
			local req = m:RequirementOf(a)
			Test.eq(select(2, m:Maintain(other, 1, "A", req.Device, 1)), "NotOwner", "no crisis: owner only")
			w.assist = true
			Test.truthy(m:Maintain(other, 1, "A", req.Device, 1), "crisis: anyone may maintain")
			Test.eq(select(2, m:Retrieve(other, 1, "A", 2)), "NotOwner", "never retrieve someone else's anomaly")
			Test.eq(a.State, "Contained", "the owner keeps the anomaly")
		end)
	end)

	Test.describe("Anomalous surge spawn weights", function()
		local function points(n)
			local list = {}
			for i = 1, n do
				table.insert(list, {
					Id = "P" .. i,
					Zone = "Blackwood",
					Position = Vector3.new(i * 100, 0, 0),
					Tags = { "Forest", "Ruins", "Dark", "Open", "Deep", "Clearing", "Path" },
					Light = 0,
					Depth = 500,
				})
			end
			return list
		end
		local defs = {}
		for _, d in Defs.List do
			if table.find(d.Spawn.Zones, "Blackwood") then
				table.insert(defs, d)
			end
		end
		local function share(mults, seed)
			local s = AnomalySpawner.new({
				Zone = "Blackwood",
				MaxActive = 50,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = 0,
			}, defs, points(10), Rng.new(seed))
			s:SetWeightMultipliers(mults)
			local state =
				{ ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {}, ZonePlayers = 1 }
			local rare, total = 0, 4000
			for _ = 1, total do
				local d = s:Choose(0, state)
				if d and d.Rarity == "Rare" then
					rare += 1
				end
			end
			return rare / total, s
		end

		Test.it("makes rare species more common in the surge zone", function()
			local mults = def("AnomalousSurge").Tuning.WeightMultipliers
			local normal = share(nil, 2)
			local surged, s = share(mults, 2)
			print(string.format("        Rare share: %.3f normal, %.3f in a surge", normal, surged))
			Test.truthy(surged > normal * 1.5, "rare share up")
			s:SetWeightMultipliers(nil)
			Test.eq(s:GetWeightMultipliers(), nil, "cleared")
		end)

		Test.it("keeps population limits, zones and scanner requirements", function()
			local mults = def("AnomalousSurge").Tuning.WeightMultipliers
			local s = AnomalySpawner.new({
				Zone = "Blackwood",
				MaxActive = 2,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = 0,
			}, defs, points(10), Rng.new(3))
			s:SetWeightMultipliers(mults)
			local state =
				{ ActiveByDef = {}, ActiveTotal = 2, OccupiedPoints = {}, PlayerPositions = {}, ZonePlayers = 1 }
			Test.eq(s:Choose(0, state), nil, "zone limit still applies")
			Test.eq(select(2, s:Validate("CTU-001", "P1", 0, state)), "zone limit reached")
			Test.eq(
				select(
					2,
					s:Validate(
						"CTU-007",
						"P1",
						0,
						{ ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {} }
					)
				),
				"unknown anomaly",
				"Hollow Mines species stay out of Blackwood"
			)
			-- scanner requirements live on the definitions and are untouched
			Test.eq(Defs.get("CTU-005").Capture.ScannerTier, 1)
			Test.eq(Defs.get("CTU-009").Capture.ScannerTier, 2)
			Test.errors(function()
				s:SetWeightMultipliers({ Rare = 0 })
			end, "multipliers must be positive")
			Test.errors(function()
				s:SetWeightMultipliers({ Rare = 50 })
			end, "and bounded")
		end)
	end)

	Test.describe("Event balance", function()
		Test.it("keeps event income small next to endgame income", function()
			local maxPerRun = 0
			for _, d in EventDefinitions.List do
				maxPerRun = math.max(maxPerRun, EventRun.maxPayout(d))
			end
			local cycle = Schedule.IntervalMin + Schedule.WarningTime
			local runsPerHour = 3600 / cycle
			local eventPerHour = maxPerRun * runsPerHour
			local unknownPerHour = EconomyConfig.Income.Unknown * 60
			local blobPerHour = EconomyConfig.Income.Blob * 60
			print(
				string.format(
					"        event ceiling %d CR/h (best run %d CR) vs one Blob %d CR/h, one Unknown %d CR/h",
					eventPerHour,
					maxPerRun,
					blobPerHour,
					unknownPerHour
				)
			)
			-- Phase 7E: the approved income pass cut the Unknown to 2,000 CR/min, so the
			-- unchanged event ceiling is now about 6% of it (was 2%); still small.
			Test.truthy(eventPerHour < unknownPerHour * 0.10, "under 10% of one Unknown's income")
			Test.truthy(maxPerRun <= 3000, "no single run pays more than 3,000 CR")
		end)

		Test.it("changes no existing price or income rate", function()
			local prices = {}
			for _, u in EconomyConfig.Upgrades do
				prices[u.Id] = u.Price
			end
			Test.eq(prices.ImprovedScanner, 1500)
			Test.eq(prices.InventoryExpansion, 2500)
			Test.eq(prices.AdvancedScanner, 15000)
			Test.eq(prices.ReinforcedContainment, 3500)
			Test.eq(prices.AutomaticFeeder, 5000)
			Test.eq(prices.BackupPower, 7500)
			Test.eq(prices.ThirdChamber, 10000)
			Test.eq(prices.FourthChamber, 25000)
			Test.eq(EconomyConfig.Income.Eclipse, 1200) -- Phase 7E approved rate (was 2,500)
			Test.eq(EconomyConfig.Income.Unknown, 2000) -- Phase 7E approved rate (was 5,000)
		end)
	end)
end
