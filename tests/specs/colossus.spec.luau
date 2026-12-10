--!nonstrict
-- Phase 7B (final part): CTU-008 The Colossus (slams, capture, reinforced storage,
-- integrity maintenance, model, sounds), the Echo during breaches and its income,
-- the Hollow Mines contracts, and the mine performance pass.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local Rng = rt:require(SERVER .. ".Util.Rng")
	local Colossus = rt:require(SERVER .. ".Anomalies.Behaviors.Colossus")
	local Echo = rt:require(SERVER .. ".Anomalies.Behaviors.Echo")
	local rng = Rng.new(7)

	local COLOSSUS = Defs.get("CTU-008")
	local ECHO = Defs.get("CTU-007")
	local t = COLOSSUS.Tuning
	local WALK_SPEED = 16 -- default Roblox character speed

	local function agent(def, data, state)
		return {
			Def = def,
			State = state or "Hostile",
			StateTime = 10,
			Position = Vector3.zero,
			Home = Vector3.zero,
			Target = nil,
			BeingCaptured = false,
			Data = data or {},
		}
	end
	local function near(distance)
		local v = {
			Key = "P",
			Position = Vector3.new(distance, 0, 0),
			Distance = distance,
			Observing = false,
			Scanning = false,
			Lit = false,
		}
		return { Players = { v }, Nearest = v, Lamps = {} }
	end
	local NOBODY = { Players = {}, Nearest = nil, Lamps = {} }

	Test.describe("CTU-008 The Colossus", function()
		Test.it("is an Epic native of the Hollow Mines that needs the Advanced Scanner", function()
			Test.eq(COLOSSUS.Key, "Colossus")
			Test.eq(COLOSSUS.Rarity, "Epic")
			Test.eq(#COLOSSUS.Spawn.Zones, 1)
			Test.eq(COLOSSUS.Spawn.Zones[1], "HollowMines")
			Test.eq(COLOSSUS.Capture.ScannerTier, 2)
			Test.eq(EconomyConfig.Income.Colossus, 750) -- Phase 7E approved rate (was 1,000)
			Test.truthy(COLOSSUS.MoveSpeed * t.ChaseSpeed < WALK_SPEED * 0.5, "slower than half a walking player")
		end)

		Test.it("winds up before every slam and lands it where the wind-up began", function()
			local a = agent(COLOSSUS)
			local w = Colossus.decide(a, near(8), 100, rng)
			Test.truthy(w.Windup, "telegraphs first")
			Test.falsy(w.Slam, "no instant hit")
			Test.truthy(w.Hold, "plants its feet")
			Test.eq(w.WindupTime, t.WindupTime)
			-- It may not move or slam early during the wind-up.
			a.Position = Vector3.new(3, 0, 0)
			local mid = Colossus.decide(a, near(2), 100 + t.WindupTime - 0.1, rng)
			Test.falsy(mid.Slam, "not before the wind-up ends")
			Test.truthy(mid.Hold, "stands still")
			local hit = Colossus.decide(a, near(2), 100 + t.WindupTime + 0.01, rng)
			Test.truthy(hit.Slam, "then lands")
			Test.eq(hit.Slam, Vector3.zero, "on the spot shown by the ring")
			Test.eq(hit.SlamRadius, t.SlamRadius)
		end)

		Test.it("every slam can be avoided by walking out of the ring during the wind-up", function()
			-- Worst case: standing on the centre. Walking out takes radius / speed.
			Test.truthy(t.SlamRadius / WALK_SPEED < t.WindupTime * 0.75, "normal slam")
			Test.truthy(t.BreachRadius / WALK_SPEED < t.WindupTime * 0.75, "breach slam")
			Test.truthy(COLOSSUS.Capture.MaxRange > t.BreachRadius + 4, "can be captured from outside the ring")
		end)

		Test.it("waits SlamCooldown between slams and slams faster and wider when escaped", function()
			local a = agent(COLOSSUS)
			Colossus.decide(a, near(8), 0, rng)
			Colossus.decide(a, near(8), t.WindupTime + 0.01, rng)
			local soon = Colossus.decide(a, near(8), t.WindupTime + t.SlamCooldown - 0.2, rng)
			Test.falsy(soon.Windup, "cooling down")
			local later = Colossus.decide(a, near(8), t.WindupTime + t.SlamCooldown + 0.1, rng)
			Test.truthy(later.Windup, "ready again")

			local e = agent(COLOSSUS, { Escaped = true })
			local ew = Colossus.decide(e, near(8), 0, rng)
			Test.eq(ew.SlamRadius, t.BreachRadius)
			Test.truthy(t.BreachRadius > t.SlamRadius and t.BreachCooldown < t.SlamCooldown, "breach is harsher")
		end)

		Test.it("approaches slowly, stays rooted under a capture beam but keeps slamming", function()
			local a = agent(COLOSSUS)
			local chase = Colossus.decide(a, near(25), 0, rng)
			Test.truthy(chase.Target, "closes in")
			Test.eq(chase.SpeedMultiplier, t.ChaseSpeed)
			a.BeingCaptured = true
			local held = Colossus.decide(a, near(22), 1, rng)
			Test.truthy(held.Hold, "rooted by the beam")
			local slam = Colossus.decide(a, near(5), 2, rng)
			Test.truthy(slam.Windup, "still slams anyone who comes close")
		end)

		Test.it("calms down and wanders when nobody is near", function()
			local a = agent(COLOSSUS, nil, "Roaming")
			local d = Colossus.decide(a, NOBODY, 0, rng)
			Test.falsy(d.Windup or d.Slam, "no attack")
			Test.truthy(d.State == "Roaming" or d.State == "Idle", d.State)
		end)

		Test.it("builds a large original model that fits the chamber cell", function()
			local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
			local ChamberLayout = rt:require(SERVER .. ".World.ChamberLayout")
			local model = Models.build(COLOSSUS, CFrame.new(0, COLOSSUS.Model.HoverHeight, 0), "C-test")
			local parts, lights, joints, glow = 0, 0, 0, 0
			local minY, maxY, maxX = math.huge, -math.huge, 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
					if d.Name ~= "Root" then
						local p, s = d.CFrame.Position, d.Size
						local r = math.max(s.X, s.Y, s.Z) / 2
						minY, maxY = math.min(minY, p.Y - s.Y / 2), math.max(maxY, p.Y + s.Y / 2)
						maxX = math.max(maxX, math.abs(p.X) + r)
					end
					if d.Name == "Core" or d.Name == "Brow" or string.find(d.Name, "Seam") then
						glow += 1
					end
				elseif d:IsA("Light") then
					lights += 1
				elseif d:IsA("Motor6D") then
					joints += 1
				end
				Test.falsy(d:IsA("TextLabel") or d:IsA("BillboardGui"), "no text")
			end
			Test.truthy(parts <= 20, parts .. " parts")
			Test.eq(lights, 1)
			Test.truthy(joints >= 5, "arms, legs and head animate")
			Test.truthy(glow >= 3, "glowing cracks")
			Test.truthy(maxY - minY >= 8, "large: " .. (maxY - minY))
			Test.truthy(maxY <= ChamberLayout.Cell.Height, "fits under the cell roof")
			Test.truthy(maxX <= ChamberLayout.Cell.HalfWidth, "fits between the cell walls")
			model:Destroy()
		end)

		Test.it("has wind-up and slam sounds from bundled files", function()
			local Audio = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyAudio")
			local set = Audio.Species.Colossus
			Test.truthy(set and set.Windup and set.Slam and set.Idle, "idle, wind-up and slam")
			Test.truthy(set.Slam.MaxDistance > Audio.MaxDistance, "the slam carries")
			for _, sound in set do
				Test.truthy(string.match(sound.Id, "^rbxasset://sounds/"), sound.Id)
			end
		end)

		Test.it("does damage only during breaches, through the usual damage rules", function()
			local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
			local d = ContainmentConfig.Damage
			Test.truthy(d.Amount.Colossus > 0, "escaped slams hurt")
			Test.eq(d.InWild, false, "wild slams knock out scanners but do not hurt")
			Test.truthy(d.Amount.Colossus < 50, "never close to a one-hit knockout")
		end)
	end)

	Test.describe("Colossus containment", function()
		local Config = rt:require(SERVER .. ".Containment.ContainmentConfig")
		local Manager = rt:require(SERVER .. ".Containment.ContainmentManager")
		local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
		local ChamberLayout = rt:require(SERVER .. ".World.ChamberLayout")
		local req = Config.Requirements.Colossus

		local function setup()
			local owner = { Name = "Owner" }
			local world = {
				isOwner = function(key, id)
					return id == 1 and key == owner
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
			local inv = CaptureInventory.new(5)
			local m = Manager.new(world, inv, Config)
			m:AddFacility(1, { "A", "B" })
			assert(inv:Add(owner, { Uid = "C1", AnomalyId = "CTU-008", CapturedAt = 0 }))
			return m, inv, owner
		end

		Test.it("needs Reinforced Containment before it can be stored", function()
			local m, inv, owner = setup()
			local chamber, reason = m:Store(owner, 1, "A", "C1", 0)
			Test.eq(chamber, nil)
			Test.eq(reason, "NeedsReinforced")
			Test.truthy(inv:Has(owner, "C1"), "stays in the player's cells")
			m:SetModifiers(1, { Reinforced = true })
			Test.truthy(m:Store(owner, 1, "A", "C1", 0), "stored with the upgrade")
		end)

		Test.it("other species do not need the upgrade", function()
			local m, inv, owner = setup()
			assert(inv:Add(owner, { Uid = "E1", AnomalyId = "CTU-007", CapturedAt = 0 }))
			Test.truthy(m:Store(owner, 1, "B", "E1", 0), "the Echo stores without it")
		end)

		Test.it("maintenance is an integrity check, then repairing every crack", function()
			Test.eq(req.Need, "Integrity")
			Test.eq(req.CheckDevice, "IntegrityPanel")
			Test.eq(req.Device, ChamberLayout.CrackName)
			Test.truthy(req.Cracks >= 2, "several cracks")
			Test.truthy(ChamberLayout.isConsole("IntegrityPanel"), "console in the chamber")
			Test.falsy(ChamberLayout.isConsole("FeedingHatch"))
			local m, _, owner = setup()
			m:SetModifiers(1, { Reinforced = true })
			m:Store(owner, 1, "A", "C1", 0)
			-- The check console itself does not meet the need...
			Test.eq(select(2, m:Maintain(owner, 1, "A", "IntegrityPanel", 1)), "WrongDevice")
			local t0 = req.IntervalMin + 2
			for s = 1, t0 do
				m:Tick(1, s)
			end
			local c = m:Get(1, "A")
			Test.truthy(c.NeedActive, "stress builds up")
			-- ...repairing (the last crack) does.
			Test.truthy(m:Maintain(owner, 1, "A", ChamberLayout.CrackName, t0 + 1), "repaired")
			Test.falsy(m:Get(1, "A").NeedActive)
		end)

		Test.it("the console stands clear of the cell, the crack area and the device row", function()
			local cell = ChamberLayout.Cell
			for _, c in ChamberLayout.Consoles do
				Test.truthy(c.Z < cell.Front - 0.5, c.Name .. " in front of the glass")
				Test.truthy(c.Z > ChamberLayout.GrowthArea.MaxZ, c.Name .. " behind the crack area")
				Test.truthy(math.abs(c.X) + 0.9 < 12, c.Name .. " inside the room")
				for _, d in ChamberLayout.Devices do
					Test.falsy(d.Name == c.Name, "not also a wall device")
				end
			end
		end)

		Test.it("a crack is scenery: anchored, no collision, no value", function()
			local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
			local crack = Models.structuralCrack(CFrame.new(0, 0, 0), 1)
			Test.truthy(crack.PrimaryPart, "has a prompt anchor")
			for _, d in crack:GetDescendants() do
				if d:IsA("BasePart") then
					Test.truthy(d.Anchored)
					Test.falsy(d.CanCollide)
				end
				Test.falsy(d:HasTag("Anomaly"), "never an anomaly")
			end
			crack:Destroy()
		end)
	end)

	Test.describe("The Echo, final part", function()
		local et = ECHO.Tuning

		Test.it("earns 600 CR/min (Phase 7E approved rate, was 750)", function()
			Test.eq(EconomyConfig.Income.Echo, 600)
		end)

		Test.it("escaped, it keeps throwing false signals and never hides again", function()
			local a = agent(ECHO, { Revealed = true, Escaped = true }, "Fleeing")
			local first = Echo.decide(a, near(30), 0, rng)
			Test.truthy(first.Echo, "a false signal during the breach")
			Test.falsy(Echo.decide(a, near(30), et.DecoyInterval - 0.5, rng).Echo, "on its timer")
			Test.truthy(Echo.decide(a, near(30), et.DecoyInterval + 0.1, rng).Echo, "and again")
			-- Left alone it would normally conceal itself; escaped it never does.
			local alone = agent(ECHO, { Revealed = true, Escaped = true }, "Roaming")
			Echo.decide(alone, NOBODY, 0, rng)
			local d = Echo.decide(alone, NOBODY, et.RevealedFor + 1, rng)
			Test.falsy(d.Disguised == true, "stays known")
		end)

		Test.it("a wild Echo that is revealed does not throw breach signals", function()
			local a = agent(ECHO, { Revealed = true }, "Fleeing")
			Test.falsy(Echo.decide(a, near(30), 0, rng).Echo)
		end)

		Test.it("a false signal can never be captured, whatever it looks like", function()
			local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
			local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
			local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
			local inv = CaptureInventory.new(5)
			local anomalies = {
				F1 = {
					Uid = "F1",
					AnomalyId = ECHO.Id,
					Position = Vector3.zero,
					Capturable = true, -- even if something claimed it was
					Concealed = false, -- and it looks revealed (breach copy)
					FalseSignal = true,
					Recapture = true,
					Capture = ECHO.Capture,
				},
			}
			local p = {}
			local m = CaptureManager.new({
				getPlayer = function()
					return { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 2 }
				end,
				getAnomaly = function(uid)
					return anomalies[uid]
				end,
				hasLineOfSight = function()
					return true
				end,
				isObserving = function()
					return true
				end,
			}, inv, Equipment.Scanner)
			Test.eq(select(2, m:CanStart(p, "F1", 0)), "FalseSignal")
			Test.eq(inv:Count(p), 0, "no item")
		end)

		Test.it("the server reports false signals concealed, so they are never discovered or rewarded", function()
			local src = fs.readFile("src/server/Services/AnomalyService.luau")
			Test.truthy(string.find(src, "Concealed = record.Disguised or record.Decoy", 1, true), "concealed")
			Test.truthy(string.find(src, "FalseSignal = record.Decoy", 1, true), "flagged")
			Test.truthy(
				string.find(src, 'Capturable = record.Machine.State ~= "Captured" and not record.Decoy', 1, true),
				"not capturable"
			)
			local research = fs.readFile("src/server/Services/ResearchService.luau")
			Test.truthy(string.find(research, "info == nil or info.Concealed", 1, true), "discovery refuses it")
			-- Breach copies never become recapturable: only the escaped Uid is reopened.
			local breach = fs.readFile("src/server/Services/BreachService.luau")
			Test.truthy(string.find(breach, "CaptureService:ReopenForRecapture(uid)", 1, true))
		end)
	end)

	Test.describe("Hollow Mines contracts", function()
		local Ledger = rt:require(SERVER .. ".Economy.Ledger")
		local Progression = rt:require(SERVER .. ".Economy.Progression")
		local rarityOf = {}
		for _, def in Defs.List do
			rarityOf[def.Key] = def.Rarity
		end
		local function setup()
			local l = Ledger.new({ StartingBalance = 0, TransactionLogSize = 10 })
			local prog = Progression.new(EconomyConfig, l, rarityOf)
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
		local function paid(results, id)
			for _, r in results do
				if r.Kind == "ContractComplete" and r.Id == id then
					return r.Reward
				end
			end
			return nil
		end

		Test.it("exist for entering the mines, the Echo, the Colossus, any Epic and specialist upkeep", function()
			for _, id in { "EnterMines", "DiscoverEcho", "CaptureColossus", "ContainEpic", "SpecialistUpkeep" } do
				local c = EconomyConfig.contract(id)
				Test.truthy(c, id)
				Test.truthy(c.Reward > 0 and c.Xp > 0, id .. " pays")
			end
		end)

		Test.it("entering the mines pays once, however often you ride the lift", function()
			local prog, l, p = setup()
			local first = prog:EnteredZone(p, "HollowMines", 0)
			Test.eq(paid(first, "EnterMines"), EconomyConfig.contract("EnterMines").Reward)
			Test.eq(#prog:EnteredZone(p, "HollowMines", 1), 0, "nothing the second time")
			Test.eq(#prog:EnteredZone(p, "Blackwood", 2), 0, "other zones do not count")
			Test.eq(l:Balance(p), EconomyConfig.contract("EnterMines").Reward)
		end)

		Test.it("containing an Epic counts the Echo and the Colossus, not a Void, and only once", function()
			local prog, l, p = setup()
			local void = prog:Contained(p, "Void", "V1", 0)
			Test.eq(paid(void, "ContainEpic"), nil)
			local echo = prog:Contained(p, "Echo", "E1", 1)
			Test.eq(paid(echo, "ContainEpic"), EconomyConfig.contract("ContainEpic").Reward)
			Test.truthy(paid(echo, "ContainEcho"), "and the Echo's own contract")
			local before = l:Balance(p)
			prog:Contained(p, "Colossus", "C1", 2)
			prog:Contained(p, "Echo", "E1", 3)
			Test.eq(l:Balance(p), before, "no second payout")
		end)

		Test.it("specialist upkeep needs three maintenance tasks on Epic anomalies", function()
			local prog, _, p = setup()
			prog:Maintained(p, "Blob", 0)
			prog:Maintained(p, "Void", 1)
			Test.eq(contract(prog, p, "SpecialistUpkeep").Progress, 0, "ordinary upkeep does not count")
			prog:Maintained(p, "Echo", 2)
			prog:Maintained(p, "Colossus", 3)
			local last = prog:Maintained(p, "Colossus", 4)
			Test.truthy(paid(last, "SpecialistUpkeep"), "complete")
			Test.eq(paid(prog:Maintained(p, "Echo", 5), "SpecialistUpkeep"), nil, "paid once")
		end)

		Test.it("discovering the Echo and capturing a Colossus pay once each", function()
			local prog, l, p = setup()
			Test.truthy(paid(prog:Discovered(p, "CTU-007", "Echo", 0), "DiscoverEcho"))
			Test.eq(#prog:Discovered(p, "CTU-007", "Echo", 1), 0, "known already")
			Test.truthy(paid(prog:Captured(p, "Colossus", "C1", 2), "CaptureColossus"))
			local before = l:Balance(p)
			prog:Captured(p, "Colossus", "C2", 3)
			Test.eq(l:Balance(p), before, "a second Colossus pays no contract again")
		end)

		Test.it("contract progress survives a save and load", function()
			local prog, _, p = setup()
			prog:EnteredZone(p, "HollowMines", 0)
			prog:Maintained(p, "Echo", 1)
			local saved = prog:Export(p)
			local prog2 =
				Progression.new(EconomyConfig, Ledger.new({ StartingBalance = 0, TransactionLogSize = 10 }), rarityOf)
			local q = {}
			prog2:Open(q, saved)
			Test.truthy(contract(prog2, q, "EnterMines").Done)
			Test.eq(contract(prog2, q, "SpecialistUpkeep").Progress, 1)
			Test.eq(#prog2:EnteredZone(q, "HollowMines", 2), 0, "no repeat after loading")
		end)

		Test.it("the Advanced Scanner price is unchanged", function()
			Test.eq(EconomyConfig.upgrade("AdvancedScanner").Price, 15000)
			Test.eq(EconomyConfig.upgrade("ReinforcedContainment").Price, 3500)
		end)
	end)

	Test.describe("Mine performance pass", function()
		Test.it("hub players do not render the mine's lights", function()
			local ZoneInfo = rt:require("ReplicatedStorage.Shared.ZoneInfo")
			local mines = ZoneInfo.Zones.HollowMines
			Test.truthy(mines.Enclosed, "enclosed")
			Test.eq(mines.ModelName, "HollowMinesZone")
			local effects = fs.readFile("src/client/Controllers/AnomalyEffectsController.luau")
			Test.truthy(string.find(effects, "setZoneLights", 1, true), "client switches them")
		end)

		Test.it("the slam camera shake respects Reduce Motion", function()
			local effects = fs.readFile("src/client/Controllers/AnomalyEffectsController.luau")
			local s = string.find(effects, "local function shake", 1, true)
			Test.truthy(s, "shake exists")
			local body = string.sub(effects, s, s + 200)
			Test.truthy(string.find(body, "ReduceMotion", 1, true), "checked first")
		end)
	end)
end
