--!nonstrict
-- Anomaly definitions, state machine, behaviours (state transitions), models,
-- observation rules and the scanner tool.

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local StateMachine = rt:require(SERVER .. ".Anomalies.AnomalyStateMachine")
	local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
	local Observation = rt:require(SERVER .. ".Anomalies.Observation")
	local ScannerTool = rt:require(SERVER .. ".Anomalies.ScannerTool")
	local Rng = rt:require(SERVER .. ".Util.Rng")
	local ZoneLayout = rt:require(SERVER .. ".World.ZoneLayout")
	local MineLayout = rt:require(SERVER .. ".World.MineLayout")
	local behaviorsFolder = rt:find(SERVER .. ".Anomalies.Behaviors")

	local function behavior(name)
		return rt:requireModule(behaviorsFolder:FindFirstChild(name))
	end

	local function agent(def, state, extra)
		local a = {
			Def = def,
			State = state or "Idle",
			StateTime = 0,
			Position = Vector3.new(0, 0, -800),
			Home = Vector3.new(0, 0, -800),
			Target = nil,
			BeingCaptured = false,
			Data = {},
		}
		for k, v in extra or {} do
			a[k] = v
		end
		return a
	end

	local function perceive(players)
		table.sort(players, function(a, b)
			return a.Distance < b.Distance
		end)
		return { Players = players, Nearest = players[1] }
	end

	local function playerAt(key, position, from, observing)
		return {
			Key = key,
			Position = position,
			Distance = (position - from).Magnitude,
			Observing = observing == true,
		}
	end

	Test.describe("Anomaly definitions", function()
		Test.it("defines CTU-001 to CTU-003 with the required rarity and danger", function()
			local blob, watcher, void = Defs.get("CTU-001"), Defs.get("CTU-002"), Defs.get("CTU-003")
			Test.eq(blob.Rarity, "Common")
			Test.eq(watcher.Rarity, "Uncommon")
			Test.eq(void.Rarity, "Rare")
			Test.truthy(
				blob.DangerLevel < watcher.DangerLevel and watcher.DangerLevel < void.DangerLevel,
				"danger rises"
			)
			Test.truthy(
				blob.Capture.Difficulty < watcher.Capture.Difficulty
					and watcher.Capture.Difficulty < void.Capture.Difficulty,
				"difficulty rises"
			)
			Test.truthy(watcher.Capture.RequiresObservation, "Watcher needs observation")
		end)

		Test.it("has valid fields, a behaviour module and a model builder for every anomaly", function()
			-- Spawn tags per zone (Phase 7B: species may live in Blackwood, the
			-- Hollow Mines or both; each needs points in every zone it lists).
			-- Phase 7C: and Site Zero.
			local SiteZeroLayout = rt:require(SERVER .. ".World.SiteZeroLayout")
			local spawnTags = { Blackwood = {}, HollowMines = {}, SiteZero = {} }
			for name, layout in { Blackwood = ZoneLayout, HollowMines = MineLayout, SiteZero = SiteZeroLayout } do
				for _, point in layout.SpawnPoints do
					for _, tag in point.Tags do
						spawnTags[name][tag] = true
					end
				end
			end
			for _, def in Defs.List do
				Test.truthy(string.match(def.Id, "^CTU%-%d%d%d$"), def.Id .. " id format")
				Test.truthy(Defs.Rarities[def.Rarity], def.Id .. " rarity")
				Test.truthy(def.DangerLevel >= 1 and def.DangerLevel <= 5, def.Id .. " danger")
				Test.truthy(
					def.MoveSpeed > 0 and def.DetectionRange > 0 and def.ThinkInterval >= 0.1,
					def.Id .. " numbers"
				)
				Test.truthy(def.Capture.ChannelTime > 0, def.Id .. " channel time")
				Test.truthy(
					def.Capture.MaxRange < Equipment.Scanner.ScanRange,
					def.Id .. " capture range within scan range"
				)
				Test.truthy(table.find(def.States, "Idle") and table.find(def.States, "Captured"), def.Id .. " states")
				Test.truthy(def.Spawn.MaxActive >= 1 and def.Spawn.RespawnCooldown > 0, def.Id .. " spawn limits")
				Test.truthy(behaviorsFolder:FindFirstChild(def.Behavior), def.Id .. " behaviour module")
				Test.truthy(Models.Builders[def.Model.Builder], def.Id .. " model builder")
				Test.truthy(def.Containment.ChamberType ~= "", def.Id .. " containment requirements")
				Test.truthy(def.ResearchValue > 0, def.Id .. " research value")
				for _, zoneName in def.Spawn.Zones do
					local usable = false
					for _, tag in def.Spawn.SpawnTags do
						usable = usable or (spawnTags[zoneName] or {})[tag] == true
					end
					Test.truthy(usable, `{def.Id} has spawn points in {zoneName}`)
				end
			end
		end)
	end)

	Test.describe("Anomaly state machine", function()
		local blob = Defs.get("CTU-001")

		Test.it("starts Idle and follows allowed transitions", function()
			local m = StateMachine.new(blob.States, 0)
			Test.eq(m.State, "Idle")
			Test.truthy(m:Set("Roaming", 1))
			Test.truthy(m:Set("Alerted", 2))
			Test.truthy(m:Set("Fleeing", 3))
			Test.eq(m.Previous, "Alerted")
			Test.eq(m:TimeIn(5), 2)
			Test.truthy(m:Set("Stunned", 6))
			Test.truthy(m:Set("Roaming", 7))
		end)

		Test.it("refuses states the anomaly does not use and unknown states", function()
			local m = StateMachine.new(blob.States, 0)
			local ok, reason = m:Set("Hostile", 1)
			Test.falsy(ok, "Blob cannot be Hostile")
			Test.truthy(reason, "reason given")
			Test.falsy(m:Set("Dancing", 1), "unknown state")
			Test.eq(m.State, "Idle", "state unchanged")
			local w = StateMachine.new(Defs.get("CTU-002").States, 0)
			Test.falsy(w:Set("Fleeing", 1), "Watcher never flees")
		end)

		Test.it("makes Captured final", function()
			local m = StateMachine.new(blob.States, 0)
			Test.truthy(m:Set("Captured", 1))
			Test.truthy(m:IsFinal())
			Test.falsy(m:Set("Roaming", 2), "no way out of Captured")
			Test.eq(m.State, "Captured")
		end)

		Test.it("does not reset the timer when setting the same state", function()
			local m = StateMachine.new(blob.States, 0)
			m:Set("Roaming", 1)
			m:Set("Roaming", 5)
			Test.eq(m.Since, 1)
		end)
	end)

	Test.describe("Blob behaviour", function()
		local def = Defs.get("CTU-001")
		local Blob = behavior("Blob")
		local rng = Rng.new(1)

		Test.it("roams or idles when nobody is near", function()
			local d = Blob.decide(agent(def, "Idle"), perceive({}), 0, rng)
			Test.truthy(d.State == "Roaming" or d.State == "Idle", d.State)
		end)

		Test.it("is startled (Alerted) when a player comes close, then flees away", function()
			local a = agent(def, "Roaming")
			local p = playerAt("P", a.Position + Vector3.new(10, 0, 0), a.Position)
			local d1 = Blob.decide(a, perceive({ p }), 0, rng)
			Test.eq(d1.State, "Alerted")
			local a2 = agent(def, "Alerted", { StateTime = def.Tuning.AlertTime + 0.1 })
			local d2 = Blob.decide(a2, perceive({ p }), 1, rng)
			Test.eq(d2.State, "Fleeing")
			Test.truthy(d2.Target.X < a2.Position.X, "flees away from the player (player is at +X)")
			Test.truthy(d2.SpeedMultiplier > 1, "flees fast")
		end)

		Test.it("calms down when every player is far away", function()
			local a = agent(def, "Fleeing", { Target = Vector3.new(0, 0, -800) })
			local far = playerAt("P", a.Position + Vector3.new(def.Tuning.CalmDistance + 5, 0, 0), a.Position)
			local d = Blob.decide(a, perceive({ far }), 0, rng)
			Test.truthy(d.State == "Roaming" or d.State == "Idle", d.State)
		end)

		Test.it("is held still (Stunned) by a capture beam", function()
			local a = agent(def, "Fleeing", { BeingCaptured = true })
			local d = Blob.decide(a, perceive({ playerAt("P", a.Position + Vector3.new(5, 0, 0), a.Position) }), 0, rng)
			Test.eq(d.State, "Stunned")
			Test.truthy(d.Hold, "holds position")
		end)
	end)

	Test.describe("Watcher behaviour", function()
		local def = Defs.get("CTU-002")
		local Watcher = behavior("Watcher")
		local rng = Rng.new(2)

		Test.it("freezes while any player observes it", function()
			local a = agent(def, "Hostile")
			local d = Watcher.decide(
				a,
				perceive({ playerAt("P", a.Position + Vector3.new(30, 0, 0), a.Position, true) }),
				0,
				rng
			)
			Test.eq(d.State, "Stunned")
			Test.truthy(d.Hold, "does not move")
		end)

		Test.it("stalks the nearest player when unobserved", function()
			local a = agent(def, "Idle")
			local near = playerAt("Near", a.Position + Vector3.new(20, 0, 0), a.Position)
			local far = playerAt("Far", a.Position + Vector3.new(50, 0, 0), a.Position)
			local d = Watcher.decide(a, perceive({ far, near }), 0, rng)
			Test.eq(d.State, "Hostile")
			Test.eq(d.Target, near.Position, "heads for the nearest")
			Test.truthy(d.SpeedMultiplier > 1, "moves fast when unwatched")
		end)

		Test.it("one observer is enough even if another player is not looking", function()
			local a = agent(def, "Hostile")
			local d = Watcher.decide(
				a,
				perceive({
					playerAt("A", a.Position + Vector3.new(10, 0, 0), a.Position, false),
					playerAt("B", a.Position + Vector3.new(40, 0, 0), a.Position, true),
				}),
				0,
				rng
			)
			Test.eq(d.State, "Stunned")
		end)

		Test.it("disrupts a player it reaches, vanishes, then rests", function()
			local a = agent(def, "Hostile")
			local p = playerAt("P", a.Position + Vector3.new(2, 0, 0), a.Position)
			local d = Watcher.decide(a, perceive({ p }), 10, rng)
			Test.eq(d.State, "Alerted")
			Test.eq(d.Disrupt[1], "P", "disrupts that player")
			Test.truthy(d.Teleport, "relocates")
			local after = Watcher.decide(agent(def, "Alerted", { Data = a.Data }), perceive({ p }), 11, rng)
			Test.truthy(after.State ~= "Hostile", "rests before stalking again")
		end)
	end)

	Test.describe("Void behaviour", function()
		local def = Defs.get("CTU-003")
		local Void = behavior("Void")
		local rng = Rng.new(3)

		Test.it("drifts erratically when alone", function()
			local d = Void.decide(agent(def, "Idle"), perceive({}), 0, rng)
			Test.eq(d.State, "Roaming")
			Test.truthy(d.Target, "has a target")
		end)

		Test.it("turns Alerted then Hostile near players and pulses on a timer", function()
			local a = agent(def, "Roaming")
			local p = playerAt("P", a.Position + Vector3.new(15, 0, 0), a.Position)
			local d1 = Void.decide(a, perceive({ p }), 0, rng)
			Test.eq(d1.State, "Alerted")
			local pulseAt = a.Data.PulseAt
			Test.truthy(pulseAt >= def.Tuning.PulseIntervalMin, "pulse scheduled")
			local hostile = agent(def, "Alerted", { StateTime = def.Tuning.AlertTime + 0.1, Data = a.Data })
			local d2 = Void.decide(hostile, perceive({ p }), 1, rng)
			Test.eq(d2.State, "Hostile")
			Test.falsy(d2.Pulse, "no pulse before the timer")
			local d3 = Void.decide(agent(def, "Hostile", { Data = a.Data }), perceive({ p }), pulseAt + 0.01, rng)
			Test.truthy(d3.Pulse, "pulses when the timer is up")
			Test.truthy(a.Data.PulseAt > pulseAt, "next pulse scheduled")
		end)

		Test.it("is slowed, not stopped, by a capture beam", function()
			local a = agent(def, "Hostile", { BeingCaptured = true, Data = { PulseAt = 1e9 } })
			local d =
				Void.decide(a, perceive({ playerAt("P", a.Position + Vector3.new(10, 0, 0), a.Position) }), 0, rng)
			Test.eq(d.State, "Hostile")
			Test.eq(d.SpeedMultiplier, def.Capture.SpeedWhileCaptured)
		end)
	end)

	Test.describe("Observation rules", function()
		local eye = Vector3.new(0, 5, 0)
		Test.it("needs the target inside the view cone and range", function()
			local forward = Vector3.new(0, 0, -1)
			Test.truthy(Observation.inView(eye, forward, Vector3.new(0, 5, -30), 70, 38), "straight ahead")
			Test.truthy(Observation.inView(eye, forward, Vector3.new(10, 5, -30), 70, 38), "slightly off-centre")
			Test.falsy(Observation.inView(eye, forward, Vector3.new(30, 5, -10), 70, 38), "too far to the side")
			Test.falsy(Observation.inView(eye, forward, Vector3.new(0, 5, 30), 70, 38), "behind")
			Test.falsy(Observation.inView(eye, forward, Vector3.new(0, 5, -100), 70, 38), "out of range")
		end)

		Test.it("treats old or future-dated reports as not looking", function()
			local report = { Direction = Vector3.new(0, 0, -1), At = 10 }
			Test.truthy(Observation.isFresh(report, 10.5))
			Test.falsy(Observation.isFresh(report, 10 + Observation.REPORT_MAX_AGE + 0.1), "stale")
			Test.falsy(Observation.isFresh(report, 9), "from the future")
			Test.falsy(Observation.isFresh(nil, 10), "no report")
		end)
	end)

	Test.describe("Anomaly models", function()
		for _, def in Defs.List do
			Test.it(def.Id .. " model is cheap, physics-driven and tagged", function()
				local model = Models.build(def, CFrame.new(0, def.Model.HoverHeight, -800), "T1")
				local root = model.PrimaryPart
				Test.truthy(root and root.Name == "Root", "root part")
				Test.falsy(root.Anchored, "root unanchored (moved by AlignPosition)")
				Test.truthy(root:FindFirstChild("AlignPosition") and root:FindFirstChild("AlignOrientation"), "movers")
				local parts, lights = 0, 0
				for _, d in model:GetDescendants() do
					if d:IsA("BasePart") then
						parts += 1
						Test.falsy(d.CanTouch, d.Name .. " CanTouch")
						Test.falsy(d.CanCollide, d.Name .. " CanCollide")
						if d ~= root then
							Test.truthy(d.Massless, d.Name .. " massless")
							Test.falsy(d.CanQuery, d.Name .. " only the root is hit by raycasts")
						end
					elseif d:IsA("Light") then
						lights += 1
						Test.falsy(d.Shadows, "no shadows from anomaly lights")
					end
				end
				Test.lessOrEqual(parts, 20, "parts")
				Test.lessOrEqual(lights, 1, "lights")
				Test.eq(model:GetAttribute("AnomalyId"), def.Id)
				Test.eq(model:GetAttribute("AnomalyUid"), "T1")
				Test.eq(model:GetAttribute("AnomalyState"), "Idle")
				Test.eq(model:GetAttribute("CapturingUserId"), 0)
				Test.truthy(model:HasTag("Anomaly"), "tagged")
			end)
		end
	end)

	Test.describe("Containment Scanner tool", function()
		Test.it("has a handle, a beam origin and the scanner tag", function()
			local tool = ScannerTool.build()
			Test.eq(tool.Name, Equipment.Scanner.ToolName)
			Test.truthy(tool:FindFirstChild("Handle"), "handle")
			Test.truthy(tool:FindFirstChild("Emitter"):FindFirstChild("BeamOrigin"), "beam origin")
			Test.truthy(tool:HasTag("ContainmentScanner"), "tag")
			Test.falsy(tool.CanBeDropped, "cannot be dropped")
		end)
	end)
end
