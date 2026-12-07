--!nonstrict
-- Capture rules (server/Anomalies/CaptureManager) and the temporary inventory
-- (CaptureInventory), with a fake world: players are plain tables.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")

	local S = Equipment.Scanner
	local BLOB = Defs.get("CTU-001")
	local WATCHER = Defs.get("CTU-002")

	-- A fake world. Positions are on a line; anomalies sit at the origin.
	local function setup(capacity)
		local w = { players = {}, anomalies = {}, sight = {}, observing = {} }
		local world = {
			getPlayer = function(key)
				return w.players[key]
			end,
			getAnomaly = function(uid)
				return w.anomalies[uid]
			end,
			hasLineOfSight = function(_key, uid)
				return w.sight[uid] ~= false
			end,
			isObserving = function(key, uid)
				return w.observing[key] == uid
			end,
		}
		local inventory = CaptureInventory.new(capacity or Equipment.Inventory.Capacity)
		local manager = CaptureManager.new(world, inventory, S)
		local function addPlayer(name, distance)
			local p = { Name = name }
			w.players[p] = { Position = Vector3.new(distance or 5, 0, 0), Alive = true, HasScanner = true }
			return p
		end
		local function addAnomaly(uid, def)
			local d = def or BLOB
			w.anomalies[uid] =
				{ Uid = uid, AnomalyId = d.Id, Position = Vector3.new(0, 0, 0), Capturable = true, Capture = d.Capture }
			return w.anomalies[uid]
		end
		return manager, inventory, w, addPlayer, addAnomaly
	end

	local function kinds(events)
		local list = {}
		for _, e in events do
			table.insert(list, e.Kind .. (if e.Reason then ":" .. e.Reason else ""))
		end
		return table.concat(list, ",")
	end

	Test.describe("Capture attempts", function()
		Test.it("succeed only after the full channel time, and are rewarded once", function()
			local m, inv, _, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			local started = m:Start(p, "U1", 0)
			Test.eq(started.Kind, "Started")
			Test.eq(started.Duration, BLOB.Capture.ChannelTime)
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime - 0.1)), "", "not yet")
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime)), "Success")
			Test.eq(inv:Count(p), 1, "in inventory")
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime + 1)), "", "no second reward")
			Test.truthy(m:IsClaimed("U1"), "claimed")
			Test.eq(inv:Count(p), 1, "still one item")
		end)

		Test.it("are refused without the scanner, when dead, out of range or without sight", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			addAnomaly("U1")
			local p = addPlayer("A")
			w.players[p].HasScanner = false
			Test.eq(select(2, m:Start(p, "U1", 0)), "NoScanner")
			w.players[p].HasScanner = true
			w.players[p].Alive = false
			Test.eq(select(2, m:Start(p, "U1", 0)), "Dead")
			w.players[p].Alive = true
			w.players[p].Position = Vector3.new(BLOB.Capture.MaxRange + S.RangeTolerance + 1, 0, 0)
			Test.eq(select(2, m:Start(p, "U1", 0)), "OutOfRange")
			w.players[p].Position = Vector3.new(5, 0, 0)
			w.sight.U1 = false
			Test.eq(select(2, m:Start(p, "U1", 0)), "NoLineOfSight")
			Test.eq(select(2, m:Start(p, "NOPE", 0)), "Unavailable", "unknown anomaly")
			Test.eq(select(2, m:Start({}, "U1", 0)), "NoPlayer", "unknown player")
		end)

		Test.it("are interrupted when the player moves out of range", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			m:Start(p, "U1", 0)
			w.players[p].Position = Vector3.new(40, 0, 0)
			Test.eq(kinds(m:Tick(1)), "Interrupted:OutOfRange")
			Test.eq(m:GetCapturer("U1"), nil, "anomaly freed")
		end)

		Test.it("allow a brief loss of sight but fail after the grace period", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			m:Start(p, "U1", 0)
			w.sight.U1 = false
			Test.eq(kinds(m:Tick(1)), "", "grace starts")
			w.sight.U1 = true
			Test.eq(kinds(m:Tick(1.3)), "", "sight back in time")
			w.sight.U1 = false
			m:Tick(1.5)
			Test.eq(kinds(m:Tick(1.5 + S.SightGrace + 0.05)), "Interrupted:NoLineOfSight")
		end)

		Test.it("on the Watcher require the capturer to keep observing it", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			local p = addPlayer("A", 8)
			addAnomaly("W1", WATCHER)
			Test.eq(select(2, m:Start(p, "W1", 0)), "NotObserving")
			w.observing[p] = "W1"
			Test.truthy(m:Start(p, "W1", 0), "starts while observing")
			w.observing[p] = nil
			m:Tick(1)
			Test.eq(kinds(m:Tick(1 + S.SightGrace + 0.05)), "Interrupted:NotObserving")
		end)

		Test.it("let go of the button: release ends the attempt with a short cooldown", function()
			local m, _, _, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			m:Start(p, "U1", 0)
			local e = m:Stop(p, 1)
			Test.eq(e.Reason, "Released")
			Test.eq(m:Stop(p, 1), nil, "nothing to stop twice")
			Test.eq(select(2, m:Start(p, "U1", 1 + S.CooldownAfterRelease / 2)), "Cooldown")
			Test.truthy(m:Start(p, "U1", 1 + S.CooldownAfterRelease + 0.01), "ready after the release cooldown")
		end)
	end)

	Test.describe("Equipment cooldowns and disruption", function()
		Test.it("block a new attempt right after a success or a failure", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			addAnomaly("U2")
			addAnomaly("U3")
			m:Start(p, "U1", 0)
			m:Tick(BLOB.Capture.ChannelTime)
			local t = BLOB.Capture.ChannelTime
			Test.eq(select(2, m:Start(p, "U2", t + 0.1)), "Cooldown", "after success")
			Test.truthy(m:CooldownRemaining(p, t + 0.1) > 0)
			Test.truthy(m:Start(p, "U2", t + S.CooldownAfterCapture + 0.01), "ready after capture cooldown")
			w.players[p].Position = Vector3.new(50, 0, 0)
			local t2 = t + S.CooldownAfterCapture + 1
			m:Tick(t2)
			w.players[p].Position = Vector3.new(5, 0, 0)
			Test.eq(select(2, m:Start(p, "U3", t2 + 0.1)), "Cooldown", "after failure")
			Test.truthy(m:Start(p, "U3", t2 + S.CooldownAfterInterrupt + 0.01), "ready after interrupt cooldown")
		end)

		Test.it("disruption interrupts the attempt and blocks the scanner for its duration", function()
			local m, _, _, addPlayer, addAnomaly = setup()
			local p = addPlayer("A")
			addAnomaly("U1")
			m:Start(p, "U1", 0)
			local e = m:Disrupt(p, 1, 3)
			Test.eq(e.Reason, "Disrupted")
			Test.truthy(m:IsDisrupted(p, 2))
			Test.eq(select(2, m:Start(p, "U1", 3.9)), "Disrupted")
			Test.truthy(m:Start(p, "U1", 4.01), "works again after the disruption")
		end)
	end)

	Test.describe("Multiplayer capture", function()
		Test.it("gives a contested anomaly to the first valid request only", function()
			local m, inv, _, addPlayer, addAnomaly = setup()
			local a, b = addPlayer("A"), addPlayer("B")
			addAnomaly("U1")
			Test.truthy(m:Start(a, "U1", 0), "A starts")
			Test.eq(select(2, m:Start(b, "U1", 0)), "Busy", "B is refused in the same instant")
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime)), "Success")
			Test.eq(inv:Count(a), 1)
			Test.eq(inv:Count(b), 0)
			Test.eq(select(2, m:Start(b, "U1", 10)), "Unavailable", "claimed anomalies cannot be captured again")
		end)

		Test.it("lets two players capture two different anomalies at the same time", function()
			local m, inv, _, addPlayer, addAnomaly = setup()
			local a, b = addPlayer("A"), addPlayer("B")
			addAnomaly("U1")
			addAnomaly("U2")
			m:Start(a, "U1", 0)
			m:Start(b, "U2", 0)
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime)), "Success,Success")
			Test.eq(inv:Count(a) + inv:Count(b), 2)
			Test.eq(inv:HolderOf("U1"), a)
			Test.eq(inv:HolderOf("U2"), b)
		end)

		Test.it("allows only one attempt per player", function()
			local m, _, _, addPlayer, addAnomaly = setup()
			local a = addPlayer("A")
			addAnomaly("U1")
			addAnomaly("U2")
			m:Start(a, "U1", 0)
			Test.eq(select(2, m:Start(a, "U2", 0)), "AlreadyCapturing")
		end)

		Test.it("frees the anomaly when the capturer disconnects mid-capture", function()
			local m, inv, w, addPlayer, addAnomaly = setup()
			local a, b = addPlayer("A"), addPlayer("B")
			addAnomaly("U1")
			addAnomaly("U0")
			m:Start(a, "U0", 0)
			m:Tick(BLOB.Capture.ChannelTime) -- A holds one item
			local t = BLOB.Capture.ChannelTime + S.CooldownAfterCapture + 0.1
			m:Start(a, "U1", t)
			Test.eq(select(2, m:Start(b, "U1", t)), "Busy")
			m:RemovePlayer(a)
			w.players[a] = nil
			Test.eq(m:GetSession(a), nil, "session gone")
			Test.eq(m:GetCapturer("U1"), nil, "anomaly free")
			Test.eq(inv:Count(a), 0, "leaver's temporary inventory cleared")
			Test.eq(kinds(m:Tick(t + 10)), "", "no reward for the leaver")
			Test.truthy(m:Start(b, "U1", t + 10), "B can now capture it")
			Test.eq(select(2, m:Start(b, "U0", t + 10)), "AlreadyCapturing")
			Test.eq(
				inv:Add(b, { Uid = "U0", AnomalyId = "CTU-001", CapturedAt = 0 }),
				false,
				"U0 can never be rewarded again"
			)
		end)

		Test.it("ends the attempt if the anomaly disappears", function()
			local m, _, w, addPlayer, addAnomaly = setup()
			local a = addPlayer("A")
			addAnomaly("U1")
			m:Start(a, "U1", 0)
			local e = m:AnomalyRemoved("U1", 1)
			Test.eq(e.Reason, "Unavailable")
			w.anomalies.U1 = nil
			Test.eq(kinds(m:Tick(5)), "")
		end)
	end)

	Test.describe("Captured anomaly inventory", function()
		Test.it("refuses a new attempt when full", function()
			local m, inv, _, addPlayer, addAnomaly = setup(2)
			local a = addPlayer("A")
			inv:Add(a, { Uid = "X1", AnomalyId = "CTU-001", CapturedAt = 0 })
			inv:Add(a, { Uid = "X2", AnomalyId = "CTU-001", CapturedAt = 0 })
			addAnomaly("U1")
			Test.eq(select(2, m:Start(a, "U1", 0)), "InventoryFull")
		end)

		Test.it("fails the attempt if the inventory filled up during the channel", function()
			local m, inv, _, addPlayer, addAnomaly = setup(1)
			local a = addPlayer("A")
			addAnomaly("U1")
			m:Start(a, "U1", 0)
			inv:Add(a, { Uid = "X1", AnomalyId = "CTU-001", CapturedAt = 0 })
			Test.eq(kinds(m:Tick(BLOB.Capture.ChannelTime)), "Interrupted:InventoryFull")
			Test.falsy(m:IsClaimed("U1"), "not claimed")
		end)

		Test.it("enforces capacity and unique anomaly instances", function()
			local inv = CaptureInventory.new(2)
			local a, b = {}, {}
			Test.truthy(inv:Add(a, { Uid = "U1", AnomalyId = "CTU-001", CapturedAt = 0 }))
			Test.eq(select(2, inv:Add(b, { Uid = "U1", AnomalyId = "CTU-001", CapturedAt = 0 })), "Duplicate")
			Test.truthy(inv:Add(a, { Uid = "U2", AnomalyId = "CTU-002", CapturedAt = 0 }))
			Test.eq(select(2, inv:Add(a, { Uid = "U3", AnomalyId = "CTU-001", CapturedAt = 0 })), "Full")
			Test.truthy(inv:IsFull(a))
			local items = inv:Get(a)
			items[1].Uid = "changed"
			Test.eq(inv:Get(a)[1].Uid, "U1", "Get returns copies")
			Test.errors(function()
				CaptureInventory.new(0)
			end)
		end)
	end)
end
