--!nonstrict
-- Phase 7A: anomaly expansion. Rarity tiers, spawn conditions, the Shade, Shard
-- and Mimic behaviours, capture gates (scanner tier, Mimic reveal), crystal
-- growths, archive statistics (saved), zone access and balance rules.

local Roblox = require("@lune/roblox")
local Vector3, CFrame = Roblox.Vector3, Roblox.CFrame

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local ZoneAccess = rt:require("ReplicatedStorage.Shared.ZoneAccess")
	local AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig")
	local Spawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
	local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
	local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local Shade = rt:require(SERVER .. ".Anomalies.Behaviors.Shade")
	local Shard = rt:require(SERVER .. ".Anomalies.Behaviors.Shard")
	local Mimic = rt:require(SERVER .. ".Anomalies.Behaviors.Mimic")
	local CrystalGrowths = rt:require(SERVER .. ".Containment.CrystalGrowths")
	local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local Progression = rt:require(SERVER .. ".Economy.Progression")
	local Ledger = rt:require(SERVER .. ".Economy.Ledger")
	local Schema = rt:require(SERVER .. ".Data.ProfileSchema")
	local ZoneBuilder = rt:require(SERVER .. ".World.ZoneBuilder")
	local Rng = rt:require(SERVER .. ".Util.Rng")

	local SHADE, SHARD, MIMIC = Defs.get("CTU-004"), Defs.get("CTU-005"), Defs.get("CTU-006")
	local zone = ZoneBuilder.build(rt.game:GetService("Workspace"))
	local mine = rt:require(SERVER .. ".World.MineBuilder").build(rt.game:GetService("Workspace"))

	local function agent(def, state, position)
		return {
			Def = def,
			State = state or "Idle",
			StateTime = 0,
			Position = position or Vector3.new(0, 0, 0),
			Home = Vector3.new(0, 0, 0),
			Target = nil,
			BeingCaptured = false,
			Data = {},
		}
	end
	local function view(distance, flags)
		local f = flags or {}
		return {
			Key = "P",
			Position = Vector3.new(distance, 0, 0),
			Distance = distance,
			Observing = f.Observing or false,
			Scanning = f.Scanning or false,
			Lit = f.Lit or false,
		}
	end
	local function perception(views, lamps)
		return { Players = views, Nearest = views[1], Lamps = lamps }
	end

	Test.describe("Anomaly architecture (Phase 7A)", function()
		Test.it("has six ordered rarity tiers and keeps the saved ids of CTU-001 to CTU-003", function()
			Test.eq(#Defs.RarityOrder, 6)
			for i, name in Defs.RarityOrder do
				Test.eq(Defs.Rarities[name].Order, i, name)
			end
			Test.eq(Defs.get("CTU-001").Key, "Blob")
			Test.eq(Defs.get("CTU-002").Key, "Watcher")
			Test.eq(Defs.get("CTU-003").Key, "Void")
			Test.eq(SHADE.Rarity, "Uncommon")
			Test.eq(SHARD.Rarity, "Rare")
			Test.eq(MIMIC.Rarity, "Rare")
		end)

		Test.it("gives every species its income, XP, upkeep, damage and archive instructions", function()
			for _, def in Defs.List do
				Test.truthy(EconomyConfig.Income[def.Key], def.Key .. " income")
				Test.truthy(EconomyConfig.Experience.Capture[def.Key], def.Key .. " capture XP")
				Test.truthy(ContainmentConfig.Requirements[def.Key], def.Key .. " containment requirement")
				Test.truthy(ContainmentConfig.Damage.Amount[def.Key] ~= nil, def.Key .. " damage amount")
				Test.truthy(#def.Containment.Instructions >= 2, def.Key .. " instructions")
				local tier = def.Capture.ScannerTier or 0
				Test.truthy(Equipment.ScannerTierNames[tier], def.Key .. " scanner tier")
			end
			Test.eq(EconomyConfig.Income.Shade, 120)
			Test.eq(EconomyConfig.Income.Shard, 300)
			Test.eq(EconomyConfig.Income.Mimic, 450)
		end)

		-- Phase 7B: each species is checked in every zone it lists (the Echo lives only
		-- in the Hollow Mines), not only in Blackwood.
		Test.it("every species can spawn in each of its zones under its own conditions", function()
			local state = { ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {} }
			local lines = {}
			for _, built in { zone, mine } do
				local defs = {}
				for _, def in Defs.List do
					if table.find(def.Spawn.Zones, built.Name) then
						table.insert(defs, def)
					end
				end
				local spawner = Spawner.new({
					Zone = built.Name,
					MaxActive = 50,
					RarityWeights = AnomalyConfig.RarityWeights,
					PointCooldown = 0,
				}, defs, built.SpawnPoints, Rng.new(3))
				for _, def in defs do
					local ok = 0
					for _, point in built.SpawnPoints do
						if spawner:Validate(def.Id, point.Id, 0, state) then
							ok += 1
						end
					end
					table.insert(lines, `{built.Name}:{def.Key} {ok}`)
					Test.truthy(ok >= 1, `{def.Key} has a valid spawn point in {built.Name}`)
				end
			end
			for _, def in Defs.List do
				Test.truthy(#def.Spawn.Zones >= 1, def.Key .. " lives somewhere")
			end
			local light = {}
			for _, p in zone.SpawnPoints do
				table.insert(light, string.format("%s L%.2f D%d", p.Id, p.Light, p.Depth))
			end
			print("        spawn points: " .. table.concat(light, ", "))
			print("        valid points per species: " .. table.concat(lines, ", "))
		end)

		Test.it("refuses spawn points that break a species' light or depth rule", function()
			local points = {
				{
					Id = "LIT",
					Zone = "Blackwood",
					Position = Vector3.new(0, 0, -800),
					Tags = { "Forest", "Outpost", "Ruins" },
					Light = 0.9,
					Depth = 50,
				},
				{
					Id = "DARK",
					Zone = "Blackwood",
					Position = Vector3.new(0, 0, -900),
					Tags = { "Forest", "Outpost", "Ruins" },
					Light = 0,
					Depth = 300,
				},
				{
					Id = "BARE",
					Zone = "Blackwood",
					Position = Vector3.new(0, 0, -950),
					Tags = { "Forest", "Ruins", "Outpost" },
				},
			}
			local s = Spawner.new(
				{ Zone = "Blackwood", MaxActive = 9, RarityWeights = AnomalyConfig.RarityWeights, PointCooldown = 0 },
				Defs.List,
				points,
				Rng.new(1)
			)
			local state = { ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {} }
			Test.eq(select(2, s:Validate(SHADE.Id, "LIT", 0, state)), "too bright")
			Test.truthy(s:Validate(SHADE.Id, "DARK", 0, state), "shade in the dark")
			Test.eq(select(2, s:Validate(MIMIC.Id, "DARK", 0, state)), "too dark")
			Test.truthy(s:Validate(MIMIC.Id, "LIT", 0, state), "mimic at a lit outpost")
			Test.eq(select(2, s:Validate(SHARD.Id, "LIT", 0, state)), "not deep enough")
			Test.truthy(s:Validate(SHARD.Id, "DARK", 0, state), "shard deep in")
			Test.eq(
				select(2, s:Validate(SHARD.Id, "BARE", 0, state)),
				"not deep enough",
				"no measurement fails the rule"
			)
			Test.truthy(s:Validate("CTU-001", "BARE", 0, state), "species without rules unaffected")
		end)

		Test.it("shares a tier's weight between its species, so Commons stay about 70%", function()
			local s = Spawner.new({
				Zone = "Blackwood",
				MaxActive = 6,
				RarityWeights = { Common = 70, Uncommon = 22, Rare = 8 },
				PointCooldown = 30,
			}, Defs.List, zone.SpawnPoints, Rng.new(21))
			local counts = {}
			for _ = 1, 3000 do
				local d = s:Choose(0, { ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {} })
				counts[d.Key] = (counts[d.Key] or 0) + 1
			end
			Test.truthy(math.abs(counts.Blob / 3000 - 0.7) < 0.04, `Blob {counts.Blob}`)
			local rare = (counts.Void or 0) + (counts.Shard or 0) + (counts.Mimic or 0)
			Test.truthy(math.abs(rare / 3000 - 0.08) < 0.03, `Rare tier {rare}`)
			Test.truthy((counts.Shade or 0) > 0 and (counts.Watcher or 0) > 0, "both Uncommons appear")
		end)
	end)

	Test.describe("The Shade", function()
		Test.it("retreats fast when a scanner lamp shines on it", function()
			local a = agent(SHADE, "Roaming", Vector3.new(0, 0, 0))
			local d = Shade.decide(
				a,
				perception({ view(12, { Observing = true, Scanning = true, Lit = true }) }),
				0,
				Rng.new(1)
			)
			Test.eq(d.State, "Fleeing")
			Test.truthy(d.Target.X < 0, "moves away from the player at +X")
			Test.eq(d.SpeedMultiplier, SHADE.Tuning.RetreatSpeedMultiplier)
		end)

		Test.it("creeps closer in the dark but keeps its distance", function()
			local a = agent(SHADE, "Roaming", Vector3.new(0, 0, 0))
			local far = Shade.decide(a, perception({ view(30) }), 0, Rng.new(1))
			Test.eq(far.State, "Roaming")
			Test.truthy(far.Target and far.Target.X > 0 and far.Target.X < 30, "towards the player, stopping short")
			local near = Shade.decide(a, perception({ view(SHADE.Tuning.LingerDistance - 1) }), 0, Rng.new(1))
			Test.truthy(near.Hold, "holds at linger distance")
		end)

		Test.it("never roams up to a lamp", function()
			local rng = Rng.new(5)
			local lamps = { Vector3.new(10, 0, 0), Vector3.new(-15, 0, 10), Vector3.new(0, 0, -20) }
			for i = 1, 60 do
				local a = agent(SHADE, "Idle")
				a.StateTime = 99
				local d = Shade.decide(a, perception({}, lamps), i, rng)
				if d.Target then
					for _, lamp in lamps do
						Test.truthy(
							(d.Target - lamp).Magnitude >= SHADE.Tuning.LightAvoidRadius,
							"roam target clear of lamps"
						)
					end
				end
			end
		end)
	end)

	Test.describe("The Shard", function()
		Test.it("grows crystals while idle, at most once per interval", function()
			local a = agent(SHARD, "Idle")
			a.Data.IdleFor = 100 -- keep it idle
			local first = Shard.decide(a, perception({}), 0, Rng.new(1))
			Test.truthy(first.Grow, "grows")
			local again = Shard.decide(a, perception({}), 5, Rng.new(1))
			Test.falsy(again.Grow, "not again before GrowInterval")
			local later = Shard.decide(a, perception({}), SHARD.Tuning.GrowInterval + 1, Rng.new(1))
			Test.truthy(later.Grow, "grows again later")
		end)

		Test.it("braces, then fires splinter pulses at players; held still by a capture beam", function()
			local a = agent(SHARD, "Roaming")
			local d1 = Shard.decide(a, perception({ view(10) }), 0, Rng.new(1))
			Test.eq(d1.State, "Alerted")
			a.State, a.StateTime = "Hostile", 5
			local pulsed = false
			for t = 1, 30 do
				local d = Shard.decide(a, perception({ view(10) }), t, Rng.new(t))
				pulsed = pulsed or d.Pulse == true
			end
			Test.truthy(pulsed, "pulses while hostile")
			a.BeingCaptured = true
			Test.eq(Shard.decide(a, perception({ view(10) }), 40, Rng.new(1)).State, "Stunned")
		end)
	end)

	Test.describe("The Mimic", function()
		Test.it("stays disguised until scanned continuously for RevealTime", function()
			local a = agent(MIMIC, "Idle")
			local rng = Rng.new(1)
			local scanning = { view(10, { Observing = true, Scanning = true, Lit = true }) }
			Test.falsy(Mimic.decide(a, perception({ view(10) }), 0, rng).Disguised == false, "ignored without a scan")
			Mimic.decide(a, perception(scanning), 1, rng)
			Mimic.decide(a, perception({ view(10) }), 2, rng) -- scan interrupted: start over
			Mimic.decide(a, perception(scanning), 3, rng)
			local early = Mimic.decide(a, perception(scanning), 3 + MIMIC.Tuning.RevealTime - 0.5, rng)
			Test.falsy(early.Disguised == false, "not yet revealed")
			local reveal = Mimic.decide(a, perception(scanning), 3 + MIMIC.Tuning.RevealTime, rng)
			Test.eq(reveal.Disguised, false, "revealed")
			Test.truthy(a.Data.Revealed)
		end)

		Test.it("flees once revealed and puts the disguise back on when left alone", function()
			local a = agent(MIMIC, "Alerted")
			a.Data.Revealed = true
			a.StateTime = 2
			local d = Mimic.decide(a, perception({ view(10, { Observing = true, Scanning = true }) }), 100, Rng.new(1))
			Test.eq(d.State, "Fleeing")
			Mimic.decide(a, perception({}), 200, Rng.new(1))
			local hidden = Mimic.decide(a, perception({}), 200 + MIMIC.Tuning.RevealedFor, Rng.new(1))
			Test.eq(hidden.Disguised, true)
			Test.falsy(a.Data.Revealed)
		end)

		Test.it("model has two forms and never shows a name or player text", function()
			local model = Models.build(MIMIC, CFrame.new(0, 3, -800), "M1")
			Models.setDisguised(model, true)
			Test.eq(model:GetAttribute("Disguised"), true)
			local disguise, trueForm = 0, 0
			for _, d in model:GetDescendants() do
				Test.falsy(d:IsA("TextLabel") or d:IsA("BillboardGui") or d:IsA("SurfaceGui"), "no text on the Mimic")
				if d:IsA("BasePart") then
					local form = d:GetAttribute("Form")
					if form == "Disguise" then
						disguise += 1
						Test.truthy(d.Transparency < 1, d.Name .. " visible in disguise")
					elseif form == "True" then
						trueForm += 1
						Test.eq(d.Transparency, 1, d.Name .. " hidden in disguise")
					end
				end
			end
			Test.truthy(disguise >= 5 and trueForm >= 4, "both forms built")
			Models.setDisguised(model, false)
			Test.eq(model:GetAttribute("Disguised"), nil)
		end)
	end)

	Test.describe("Capture gates", function()
		local function setup()
			local w = { players = {}, anomalies = {} }
			local world = {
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
			}
			local m = CaptureManager.new(world, CaptureInventory.new(5), Equipment.Scanner)
			return m, w
		end

		Test.it("needs the right scanner for a wild capture, but anyone may help recapture", function()
			local m, w = setup()
			local p = {}
			w.players[p] = { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 0 }
			w.anomalies.S1 = {
				Uid = "S1",
				AnomalyId = SHARD.Id,
				Position = Vector3.zero,
				Capturable = true,
				Capture = SHARD.Capture,
			}
			Test.eq(select(2, m:CanStart(p, "S1", 0)), "ScannerTooWeak")
			w.players[p].ScannerTier = 1
			Test.truthy(m:CanStart(p, "S1", 0), "improved scanner is enough")
			w.players[p].ScannerTier = 0
			w.anomalies.S1.Recapture = true
			Test.truthy(m:CanStart(p, "S1", 0), "recapture ignores the tier")
			w.anomalies.SH = {
				Uid = "SH",
				AnomalyId = SHADE.Id,
				Position = Vector3.zero,
				Capturable = true,
				Capture = SHADE.Capture,
			}
			Test.truthy(m:CanStart(p, "SH", 0), "the Shade needs no upgrade (beginner friendly)")
		end)

		Test.it("refuses a disguised Mimic until it is revealed", function()
			local m, w = setup()
			local p = {}
			w.players[p] = { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 1 }
			w.anomalies.M1 = {
				Uid = "M1",
				AnomalyId = MIMIC.Id,
				Position = Vector3.zero,
				Capturable = true,
				Concealed = true,
				Capture = MIMIC.Capture,
			}
			Test.eq(select(2, m:CanStart(p, "M1", 0)), "Unidentified")
			w.anomalies.M1.Concealed = false
			Test.truthy(m:CanStart(p, "M1", 0))
		end)
	end)

	Test.describe("Crystal growths", function()
		Test.it("each growth is removed once; the need is met only by the last", function()
			local g = CrystalGrowths.new()
			local ids = g:Start("1:A", ContainmentConfig.Requirements.Shard.Growths)
			Test.eq(#ids, 3)
			local ok, left = g:Remove("1:A", ids[1])
			Test.truthy(ok)
			Test.eq(left, 2)
			Test.falsy((g:Remove("1:A", ids[1])), "second removal of the same crystal does nothing")
			Test.falsy((g:Remove("1:A", "G999")), "unknown id")
			Test.falsy((g:Remove("1:B", ids[2])), "other chamber")
			g:Remove("1:A", ids[2])
			local last, remaining = g:Remove("1:A", ids[3])
			Test.truthy(last)
			Test.eq(remaining, 0, "need met")
			Test.falsy((g:Remove("1:A", ids[3])), "no repeat after completion")
		end)

		Test.it("a new set replaces the old one; counts are bounded", function()
			local g = CrystalGrowths.new()
			local old = g:Start("1:A", 3)
			local new = g:Start("1:A", 99)
			Test.eq(#new, 8, "clamped")
			Test.falsy((g:Remove("1:A", old[1])), "old ids are gone")
			g:Clear("1:A")
			Test.eq(g:Remaining("1:A"), 0)
		end)
	end)

	Test.describe("Archive statistics", function()
		local function setup()
			local l = Ledger.new({ MaxEntries = 10 })
			local prog = Progression.new(EconomyConfig, l)
			local p = {}
			l:Open(p, 0)
			prog:Open(p)
			return prog, p
		end

		Test.it("counts encounters once per individual and records the first sighting", function()
			local prog, p = setup()
			Test.truthy(prog:RecordStat(p, SHADE.Id, "Encounters", "U1", 1000))
			Test.falsy(prog:RecordStat(p, SHADE.Id, "Encounters", "U1", 1001), "same individual")
			prog:RecordStat(p, SHADE.Id, "Encounters", "U2", 2000)
			prog:RecordStat(p, SHADE.Id, "Captures", "U2", 2000)
			Test.falsy(prog:RecordStat(p, SHADE.Id, "Gold", "U3"), "unknown field")
			local s = prog:Stats(p)[SHADE.Id]
			Test.eq(s.Encounters, 2)
			Test.eq(s.Captures, 1)
			Test.eq(s.FirstSeen, 1000)
		end)

		Test.it("are saved and restored with the profile", function()
			local prog, p = setup()
			prog:RecordStat(p, MIMIC.Id, "Contained", "M1", 50)
			local saved = prog:Export(p)
			local clean = Schema.reconcile({ Version = 1, Research = saved }, Schema.catalog())
			Test.eq(clean.Research.Stats[MIMIC.Id].Contained, 1)
			local prog2 = Progression.new(EconomyConfig, Ledger.new({ MaxEntries = 10 }))
			local q = {}
			prog2:Open(q, clean.Research)
			Test.eq(prog2:Stats(q)[MIMIC.Id].Contained, 1)
		end)

		Test.it("loads Version 1 profiles without stats, and drops bad stats safely", function()
			local old =
				Schema.reconcile({ Version = 1, Research = { Xp = 10, Discovered = { "CTU-001" } } }, Schema.catalog())
			Test.eq(old.Version, 1)
			Test.eq(next(old.Research.Stats), nil)
			Test.eq(old.Research.Discovered[1], "CTU-001", "saved ids unchanged")
			local clean, fixes = Schema.reconcile({
				Version = 1,
				Research = {
					Stats = {
						["CTU-999"] = { Encounters = 5 },
						["CTU-004"] = { Encounters = -3, Captures = 1e12, Contained = "x", FirstSeen = 5 },
					},
				},
			}, Schema.catalog())
			Test.eq(clean.Research.Stats["CTU-999"], nil)
			local s = clean.Research.Stats["CTU-004"]
			Test.eq(s.Encounters, 0)
			Test.eq(s.Captures, 1e6)
			Test.eq(s.Contained, 0)
			Test.truthy(#fixes >= 1, "logged")
		end)
	end)

	Test.describe("Zone access", function()
		Test.it("keeps Blackwood open to every beginner", function()
			Test.truthy(ZoneAccess.canEnter("Blackwood", { Rank = 1, Discovered = 0, Owned = {} }))
		end)

		-- Phase 7B: the Hollow Mines are built now, so the "not built" check moved to
		-- Site Zero (the mines' own access rules are tested in phase7b.spec).
		-- Phase 7C: Site Zero is built too and also needs Reinforced Containment, so
		-- this player (who lacks it) is refused for Requirements; the full Site Zero
		-- rules are tested in phase7c.spec. No zone is "not built" any more.
		Test.it("lists what is missing for the Hollow Mines and Site Zero", function()
			local fresh = { Rank = 1, Discovered = 0, Owned = {} }
			local mines = ZoneAccess.get("HollowMines")
			Test.eq(#ZoneAccess.missing(mines, fresh), 3)
			Test.eq(select(2, ZoneAccess.canEnter("HollowMines", fresh)), "Requirements")
			local ready = { Rank = 5, Discovered = 6, Owned = { ImprovedScanner = true, AdvancedScanner = true } }
			Test.eq(#ZoneAccess.missing(mines, ready), 0)
			Test.eq(select(2, ZoneAccess.canEnter("SiteZero", ready)), "Requirements", "needs Reinforced Containment")
			Test.eq(select(2, ZoneAccess.canEnter("Nowhere", ready)), "UnknownZone")
			for _, z in ZoneAccess.Zones do
				local eq = z.Requires.Equipment
				Test.truthy(eq == nil or EconomyConfig.upgrade(eq), z.Id .. " equipment exists")
				for _, id in z.Requires.Upgrades or {} do
					Test.truthy(EconomyConfig.upgrade(id), z.Id .. " upgrade " .. id .. " exists")
				end
				Test.truthy(z.Requires.Rank == nil or EconomyConfig.Ranks[z.Requires.Rank], z.Id .. " rank exists")
			end
		end)
	end)

	Test.describe("Anomaly audio", function()
		Test.it("uses only sound files that ship with Roblox, for real species", function()
			local Audio = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyAudio")
			local builtIn = {
				"action_falling.ogg",
				"action_footsteps_plastic.mp3",
				"action_get_up.mp3",
				"action_jump.mp3",
				"action_jump_land.mp3",
				"action_swim.mp3",
				"impact_explosion_03.mp3",
				"impact_water.mp3",
				"oof.ogg",
				"ouch.ogg",
				"volume_slider.ogg",
			}
			local keys = {}
			for _, def in Defs.List do
				keys[def.Key] = true
			end
			for key, set in Audio.Species do
				Test.truthy(keys[key], key .. " is a species")
				for kind, sound in set do
					local file = string.match(sound.Id, "^rbxasset://sounds/(.+)$")
					Test.truthy(file and table.find(builtIn, file), `{key}.{kind} uses a built-in file`)
					Test.truthy(sound.Volume > 0 and sound.Volume <= 1, `{key}.{kind} volume`)
					Test.truthy(sound.Pitch[1] <= sound.Pitch[2], `{key}.{kind} pitch range`)
				end
			end
		end)
	end)

	Test.describe("Balance (Phase 7A)", function()
		Test.it("rarer anomalies pay more but are harder to capture or keep", function()
			local function avg(rarity, field)
				local total, n = 0, 0
				for _, def in Defs.List do
					if def.Rarity == rarity then
						total += field(def)
						n += 1
					end
				end
				return total / math.max(1, n)
			end
			local income = function(def)
				return EconomyConfig.Income[def.Key]
			end
			local channel = function(def)
				return def.Capture.ChannelTime
			end
			local drain = function(def)
				return ContainmentConfig.Requirements[def.Key].DecayPerSecond
			end
			Test.truthy(avg("Common", income) < avg("Uncommon", income), "income Common < Uncommon")
			Test.truthy(avg("Uncommon", income) < avg("Rare", income), "income Uncommon < Rare")
			Test.truthy(avg("Common", channel) < avg("Rare", channel), "rare captures take longer")
			Test.truthy(avg("Common", drain) < avg("Rare", drain), "rare chambers drain faster")
			for _, def in Defs.List do
				if def.Rarity == "Rare" and def.Key ~= "Void" then
					Test.truthy((def.Capture.ScannerTier or 0) >= 1, def.Key .. " needs an upgraded scanner")
				end
			end
		end)

		Test.it("keeps the beginner path: the Blob needs nothing and the old anomalies still pay", function()
			local blob = Defs.get("CTU-001")
			Test.eq(blob.Capture.ScannerTier or 0, 0)
			Test.eq(EconomyConfig.Income.Blob, 60)
			Test.eq(EconomyConfig.Income.Watcher, 150)
			Test.eq(EconomyConfig.Income.Void, 350)
			Test.eq(AnomalyConfig.RarityWeights.Common, 70)
		end)
	end)
end
