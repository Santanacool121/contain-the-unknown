--!nonstrict
-- Containment chambers (server/Containment/ContainmentManager) with a fake world:
-- players are plain tables, distances and "home" are set directly.

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local Config = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local Manager = rt:require(SERVER .. ".Containment.ContainmentManager")

	local BLOB, WATCHER, VOID = "CTU-001", "CTU-002", "CTU-003"

	-- Facility 1 owned by `owner`, facility 2 by `other`. Everyone stands 3 studs away
	-- from every device unless w.distance says otherwise. random() returns its minimum,
	-- so needs start exactly IntervalMin seconds after storing or fixing.
	local function setup(capacity)
		local w = { owners = {}, distance = {}, away = {}, canBreach = true }
		local world = {
			isOwner = function(key, id)
				return w.owners[id] == key
			end,
			distanceTo = function(key, _id, _slot, _device)
				if w.distance[key] == false then
					return nil
				end
				return w.distance[key] or 3
			end,
			isHome = function(id)
				return not w.away[id]
			end,
			canBreach = function()
				return w.canBreach
			end,
			keyOf = function(anomalyId)
				local def = Defs.get(anomalyId)
				return def and def.Key
			end,
			random = function(min, _max)
				return min
			end,
		}
		local inventory = CaptureInventory.new(capacity or 5)
		local m = Manager.new(world, inventory, Config)
		m:AddFacility(1, { "A", "B" })
		m:AddFacility(2, { "A", "B" })
		local owner, other = { Name = "Owner" }, { Name = "Other" }
		w.owners[1], w.owners[2] = owner, other
		local n = 0
		local function give(player, anomalyId)
			n += 1
			local uid = "U" .. n
			assert(inventory:Add(player, { Uid = uid, AnomalyId = anomalyId, CapturedAt = 0 }))
			return uid
		end
		return m, inventory, w, owner, other, give
	end

	local function kinds(events)
		local list = {}
		for _, e in events do
			table.insert(list, e.Kind .. (if e.New then ":" .. e.New else ""))
		end
		return table.concat(list, ",")
	end

	-- Runs the manager for `seconds` in 1 s steps from `from`; returns all events and the end time.
	local function run(m, from, seconds)
		local all = {}
		local t = from
		for _ = 1, seconds do
			t += 1
			for _, e in m:Tick(1, t) do
				table.insert(all, e)
			end
		end
		return all, t
	end

	Test.describe("Containment transfers", function()
		Test.it("store an anomaly from the owner's cells into an empty chamber", function()
			local m, inv, _, owner, _, give = setup()
			local uid = give(owner, BLOB)
			local chamber, reason = m:Store(owner, 1, "A", uid, 0)
			Test.truthy(chamber, reason)
			Test.eq(chamber.State, "Contained")
			Test.eq(chamber.Uid, uid)
			Test.eq(chamber.Stability, Config.InitialStability)
			Test.eq(chamber.Status, "Secure")
			Test.eq(inv:Count(owner), 0, "left the inventory")
			Test.eq(m:GetByUid(uid), chamber, "found by uid")
		end)

		Test.it("refuse visitors, players too far away, occupied chambers and unknown chambers", function()
			local m, _, w, owner, other, give = setup()
			local uid = give(owner, BLOB)
			local otherUid = give(other, WATCHER)
			Test.eq(select(2, m:Store(other, 1, "A", otherUid, 0)), "NotOwner", "visitor storing in my chamber")
			Test.eq(select(2, m:Store(owner, 1, "C", uid, 0)), "UnknownChamber")
			Test.eq(select(2, m:Store(owner, "1", "A", uid, 0)), "UnknownChamber", "id must be a number")
			w.distance[owner] = 40
			Test.eq(select(2, m:Store(owner, 1, "A", uid, 0)), "TooFar")
			w.distance[owner] = false
			Test.eq(select(2, m:Store(owner, 1, "A", uid, 0)), "TooFar", "no character")
			w.distance[owner] = nil
			Test.truthy(m:Store(owner, 1, "A", uid, 0))
			local second = give(owner, VOID)
			Test.eq(select(2, m:Store(owner, 1, "A", second, 0)), "Occupied")
			Test.eq(select(2, m:Retrieve(other, 1, "A")), "NotOwner", "visitor retrieving")
			Test.eq(select(2, m:Maintain(other, 1, "A", "FeedingHatch", 0)), "NotOwner", "visitor maintaining")
		end)

		Test.it("never duplicate an anomaly across chambers and inventories", function()
			local m, inv, _, owner, other, give = setup()
			local uid = give(owner, BLOB)
			Test.truthy(m:Store(owner, 1, "A", uid, 0))
			Test.eq(select(2, m:Store(owner, 1, "B", uid, 0)), "NotInInventory", "same uid in a second chamber")
			Test.eq(select(2, inv:Add(owner, { Uid = uid, AnomalyId = BLOB, CapturedAt = 0 })), "Duplicate")
			Test.eq(select(2, m:Store(other, 2, "A", uid, 0)), "NotInInventory", "another player's uid")
			Test.eq(select(2, m:Store(owner, 1, "B", "nope", 0)), "NotInInventory", "made-up uid")
			local item = m:Retrieve(owner, 1, "A")
			Test.eq(item.Uid, uid)
			Test.eq(inv:Count(owner), 1, "back in the inventory")
			Test.eq(select(2, m:Retrieve(owner, 1, "A")), "Empty", "second retrieve")
			Test.eq(inv:Count(owner), 1, "still one")
			Test.eq(select(2, inv:Restore(owner, item)), "NotStored", "cannot restore twice")
			Test.eq(m:GetByUid(uid), nil)
		end)

		Test.it("only retrieve a safely contained anomaly into free space", function()
			local m, _, _, owner, _, give = setup(2)
			local uid = give(owner, BLOB)
			Test.truthy(m:Store(owner, 1, "A", uid, 0))
			m:DebugSet(1, "A", 50, false, 0)
			Test.eq(select(2, m:Retrieve(owner, 1, "A")), "Unstable", "at 50 (Warning)")
			m:DebugSet(1, "A", 51, false, 0)
			give(owner, WATCHER)
			give(owner, VOID)
			Test.eq(select(2, m:Retrieve(owner, 1, "A")), "InventoryFull")
		end)
	end)

	Test.describe("Stability", function()
		Test.it("maps values to the configured status bands", function()
			local cases = {
				[100] = "Secure",
				[76] = "Secure",
				[75] = "Stable",
				[51] = "Stable",
				[50] = "Warning",
				[26] = "Warning",
				[25] = "Critical",
				[1] = "Critical",
				[0] = "Breach",
			}
			for value, status in cases do
				Test.eq(Manager.statusOf(value, Config), status, tostring(value))
			end
		end)

		Test.it("decays only while maintenance is overdue and recovers after it", function()
			local m, _, _, owner, _, give = setup()
			local req = Config.Requirements.Blob
			local chamber = m:Store(owner, 1, "A", give(owner, BLOB), 0)
			local events, t = run(m, 0, req.IntervalMin - 1)
			Test.eq(kinds(events), "", "nothing before the need")
			Test.eq(chamber.Stability, 100, "no decay while fed")
			events, t = run(m, t, 1)
			Test.eq(kinds(events), "NeedStarted")
			Test.truthy(chamber.NeedActive, "hungry")
			_, t = run(m, t, 100)
			-- 101 seconds overdue (the need drains in the tick it starts).
			local drained = 100 - 101 * req.DecayPerSecond
			Test.truthy(math.abs(chamber.Stability - drained) < 0.01, "drained")
			Test.truthy(m:Maintain(owner, 1, "A", "FeedingHatch", t))
			local after = chamber.Stability
			Test.truthy(math.abs(after - (drained + req.RestoreBonus)) < 0.01, "restore bonus")
			run(m, t, 10)
			Test.truthy(chamber.Stability > after, "recovers")
			Test.falsy(chamber.NeedActive, "need cleared")
		end)
	end)

	Test.describe("Maintenance", function()
		Test.it("needs a different device for each anomaly", function()
			local m, _, _, owner, _, give = setup()
			local expected = {
				{ BLOB, "FeedingHatch" },
				{ WATCHER, "SurveillancePanel" },
				{ VOID, "StabilizerTerminal" },
			}
			for _, case in expected do
				local anomalyId, device = case[1], case[2]
				local chamber = m:Store(owner, 1, "A", give(owner, anomalyId), 0)
				Test.eq(m:RequirementOf(chamber).Device, device, anomalyId)
				Test.eq(select(2, m:Maintain(owner, 1, "A", device, 0)), "NotNeeded", anomalyId .. " not yet")
				m:DebugSet(1, "A", 90, true, 0)
				m:Tick(1, 1)
				Test.truthy(chamber.NeedActive, anomalyId .. " need started")
				for _, wrong in { "FeedingHatch", "SurveillancePanel", "StabilizerTerminal" } do
					if wrong ~= device then
						Test.eq(select(2, m:Maintain(owner, 1, "A", wrong, 1)), "WrongDevice", `{anomalyId} {wrong}`)
					end
				end
				Test.truthy(m:Maintain(owner, 1, "A", device, 1), anomalyId .. " fixed")
				Test.falsy(chamber.NeedActive)
				Test.truthy(m:Retrieve(owner, 1, "A"), "take it back out")
			end
		end)

		Test.it("uses configurable decay rates, intervals and hold times", function()
			for key, req in Config.Requirements do
				Test.truthy(req.DecayPerSecond > 0 and req.IntervalMin <= req.IntervalMax, key)
				Test.truthy(req.HoldDuration > 0 and req.RestoreBonus > 0, key)
				local found = false
				for _, def in Defs.List do
					found = found or def.Key == key
				end
				Test.truthy(found, key .. " exists")
			end
		end)
	end)

	Test.describe("Breaches", function()
		-- Stores a Blob and makes it overdue right away.
		local function neglected(capacity)
			local m, inv, w, owner, other, give = setup(capacity)
			local uid = give(owner, BLOB)
			local chamber = m:Store(owner, 1, "A", uid, 0)
			m:DebugSet(1, "A", 30, true, 0)
			return m, inv, w, owner, other, chamber, uid
		end

		Test.it("fire once, only at stability 0, after the chamber was Critical long enough", function()
			local m, _, _, _, _, chamber = neglected()
			m:DebugSet(1, "A", 2, false, 0) -- near zero, but just entered Critical
			local events, t = run(m, 0, 30)
			Test.eq(chamber.State, "Contained", "held while the Critical warning is fresh")
			Test.eq(chamber.Stability, 1, "held at the bottom of Critical")
			local breaches = 0
			events, t = run(m, t, Config.MinCriticalTime)
			for _, e in events do
				if e.Kind == "Breach" then
					breaches += 1
				end
			end
			Test.eq(breaches, 1, "one breach")
			Test.eq(chamber.State, "Breached")
			Test.eq(chamber.Stability, 0)
			events = run(m, t, 120)
			Test.eq(kinds(events), "", "no repeated triggers")
			Test.eq(m:CountBreached(), 1)
		end)

		Test.it("give a full warning sequence before breaching from Secure", function()
			local m, _, _, owner, _, give = setup()
			local chamber = m:Store(owner, 1, "A", give(owner, BLOB), 0)
			local events = run(m, 0, 2000)
			local order = {}
			local breachAt, criticalAt
			for i, e in events do
				if e.Kind == "StatusChanged" then
					table.insert(order, e.New)
				elseif e.Kind == "Breach" then
					breachAt = i
				end
				if e.New == "Critical" then
					criticalAt = i
				end
			end
			Test.eq(table.concat(order, ","), "Stable,Warning,Critical,Breach")
			Test.truthy(breachAt and criticalAt and breachAt > criticalAt, "critical first")
			Test.eq(chamber.State, "Breached")
		end)

		Test.it("never happen while the owner is away, and wait for them after they return", function()
			local m, _, w, _, _, chamber = neglected()
			w.away[1] = true
			local _, t = run(m, 0, 3000)
			Test.eq(chamber.State, "Contained", "no breach while away")
			Test.eq(chamber.Stability, Config.AwayFloor, "floored at Critical")
			w.away[1] = nil
			_, t = run(m, t, Config.ReturnGrace - 2)
			Test.eq(chamber.State, "Contained", "grace after coming home")
			run(m, t, 5)
			Test.eq(chamber.State, "Breached", "breaches once the grace is over")
		end)

		Test.it("drain slower while the owner is away", function()
			local m, _, w, _, _, chamber = neglected()
			w.away[1] = true
			run(m, 0, 10)
			local req = Config.Requirements.Blob
			Test.truthy(
				math.abs(chamber.Stability - (30 - 10 * req.DecayPerSecond * Config.AwayDecayMultiplier)) < 0.01,
				"half speed"
			)
		end)

		Test.it("hold at Critical while the server is at its escaped-anomaly limit", function()
			local m, _, w, _, _, chamber = neglected()
			w.canBreach = false
			local _, t = run(m, 0, 2000)
			Test.eq(chamber.State, "Contained")
			Test.eq(chamber.Stability, 1)
			w.canBreach = true
			run(m, t, 2)
			Test.eq(chamber.State, "Breached")
		end)

		Test.it("lock the chamber until recapture, then restore the same anomaly to it", function()
			local m, inv, _, owner, _, chamber, uid = neglected()
			run(m, 0, 2000)
			Test.eq(chamber.State, "Breached")
			Test.eq(select(2, m:Retrieve(owner, 1, "A")), "Breached", "cannot retrieve")
			Test.eq(select(2, m:Maintain(owner, 1, "A", "FeedingHatch", 0)), "Breached", "cannot maintain")
			Test.eq(select(2, m:Store(owner, 1, "A", "x", 0)), "Breached", "cannot store")
			local restored = m:CompleteRecapture(uid, 2001)
			Test.eq(restored, chamber, "same chamber")
			Test.eq(chamber.Uid, uid, "same uid")
			Test.eq(chamber.State, "Contained")
			Test.eq(chamber.Stability, Config.RecapturedStability)
			Test.eq(m:CompleteRecapture(uid, 2002), nil, "only once")
			Test.eq(inv:Count(owner), 0, "nothing added to any inventory")
			Test.eq(m:CountBreached(), 0)
		end)

		Test.it("are cleared with the facility when the owner leaves mid-breach", function()
			local m, inv, _, owner, _, chamber, uid = neglected()
			run(m, 0, 2000)
			local cleared = m:ClearFacility(1)
			Test.eq(#cleared, 1)
			Test.eq(cleared[1].State, "Breached", "reported as breached")
			Test.eq(cleared[1].Uid, uid, "with its uid")
			Test.eq(chamber.State, "Empty")
			Test.eq(m:GetByUid(uid), nil)
			Test.eq(m:CompleteRecapture(uid, 2001), nil, "late recapture does nothing")
			inv:Clear(owner)
			Test.eq(
				select(2, inv:Add({}, { Uid = uid, AnomalyId = BLOB, CapturedAt = 0 })),
				"Duplicate",
				"still claimed"
			)
			Test.eq(#m:ClearFacility(1), 0, "second clear is empty")
		end)
	end)
end
