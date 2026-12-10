--!nonstrict
-- Phase 7C: facility part headroom, Site Zero (layout, access, elevator, budget),
-- CTU-009 The Eclipse, CTU-010 The Unknown (attacks, spawning, storage, multi-stage
-- maintenance), attack shapes, contracts, the economy and saved data.

local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame = roblox.Instance, roblox.Vector3, roblox.CFrame

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local AttackShapes = rt:require("ReplicatedStorage.Shared.Anomalies.AttackShapes")
	local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
	local ZoneAccess = rt:require("ReplicatedStorage.Shared.ZoneAccess")
	local ZoneInfo = rt:require("ReplicatedStorage.Shared.ZoneInfo")
	local Rng = rt:require(SERVER .. ".Util.Rng")
	local Eclipse = rt:require(SERVER .. ".Anomalies.Behaviors.Eclipse")
	local Unknown = rt:require(SERVER .. ".Anomalies.Behaviors.Unknown")
	local Config = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local Manager = rt:require(SERVER .. ".Containment.ContainmentManager")
	local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
	local ChamberLayout = rt:require(SERVER .. ".World.ChamberLayout")
	local SiteZeroLayout = rt:require(SERVER .. ".World.SiteZeroLayout")
	local SiteZeroBuilder = rt:require(SERVER .. ".World.SiteZeroBuilder")
	local LayoutValidator = rt:require(SERVER .. ".World.LayoutValidator")
	local rng = Rng.new(11)

	local ECLIPSE = Defs.get("CTU-009")
	local UNKNOWN = Defs.get("CTU-010")
	local et, ut = ECLIPSE.Tuning, UNKNOWN.Tuning
	local WALK = AttackShapes.WALK_SPEED
	-- Reaction allowance: the warning must leave this much of the wind-up spare after
	-- walking out of the worst spot (network delay, noticing the warning).
	local REACTION = 0.35

	local function agent(def, data, state, position)
		return {
			Def = def,
			State = state or "Hostile",
			StateTime = 10,
			Position = position or Vector3.zero,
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

	local function countParts(root)
		local parts, lights, shadows = 0, 0, 0
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
			elseif d:IsA("Light") then
				lights += 1
				if d.Shadows then
					shadows += 1
				end
			end
		end
		return parts, lights, shadows
	end

	---------------------------------------------------------------------------
	Test.describe("Facility headroom (Phase 7C)", function()
		Test.it("leaves at least 25 parts of headroom under the 340-part facility budget", function()
			local WorldBuilder = rt:require(SERVER .. ".World.WorldBuilder")
			local FacilityBuilder = rt:require(SERVER .. ".World.FacilityBuilder")
			local FacilityLayout = rt:require(SERVER .. ".World.FacilityLayout")
			local world = WorldBuilder.build(FacilityLayout.PlotSize.X)
			local plot = world.Plots[1]
			local f = FacilityBuilder.build(plot.Id, plot.CFrame, world.Facilities)
			local parts, lights = countParts(f.Model)
			print(`        facility: {parts} parts, {lights} lights (Phase 7B: 339 parts, 21 lights)`)
			Test.truthy(parts <= 315, `{parts} parts`)
			Test.eq(lights, 21, "no light was lost")
			-- Every fixture the containment rig looks for is still there.
			local found = {}
			for _, d in f.Model:GetDescendants() do
				if d:GetAttribute(ChamberLayout.DeviceAttribute) then
					found[d:GetAttribute(ChamberLayout.DeviceAttribute)] = (
						found[d:GetAttribute(ChamberLayout.DeviceAttribute)] or 0
					) + 1
				end
			end
			for _, list in { ChamberLayout.Devices, ChamberLayout.Consoles } do
				for _, d in list do
					Test.eq(found[d.Name], 2, d.Name .. " in both chambers")
				end
			end
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Site Zero", function()
		local folder = Instance.new("Folder")
		local built = SiteZeroBuilder.build(folder)

		Test.it("passes the shared zone layout checks", function()
			local problems = LayoutValidator.checkMine(SiteZeroLayout)
			Test.eq(#problems, 0, table.concat(problems, "; "))
		end)

		Test.it("has every area the brief asks for", function()
			local kinds = {}
			for _, site in SiteZeroLayout.Sites do
				kinds[site.Kind] = (kinds[site.Kind] or 0) + 1
			end
			Test.truthy(kinds.Lab >= 2, "damaged laboratories")
			Test.truthy(kinds.Checkpoint >= 2, "security checkpoints")
			Test.truthy(kinds.DestroyedChamber >= 3, "destroyed chambers")
			Test.eq(kinds.Reactor, 1, "a central reactor")
			Test.truthy(kinds.HiddenPanel >= 2, "hidden passages")
			Test.eq(kinds.SafeEntry, 1, "safe entry")
			Test.truthy(#SiteZeroLayout.EmergencyLights >= 8, "emergency lighting")
			Test.truthy(#SiteZeroLayout.Notes >= 8, "story notes")
			-- The reactor hall is in the middle of the map.
			local rows, cols = #SiteZeroLayout.Map, #SiteZeroLayout.Map[1]
			for _, site in SiteZeroLayout.Sites do
				if site.Kind == "Reactor" then
					Test.truthy(
						math.abs(site.Cell[1] - rows / 2) <= 2 and math.abs(site.Cell[2] - cols / 2) <= 2,
						"central"
					)
				end
			end
		end)

		Test.it("hides its passages: vents behind non-solid false walls, a sealed records room", function()
			local panels = 0
			for _, d in built.Model:GetDescendants() do
				if d.Name == "FalsePanel" then
					panels += 1
					Test.falsy(d.CanCollide, "walk through it")
					Test.falsy(d.CanQuery, "does not block sight or capture")
				end
			end
			Test.eq(panels, 3)
			Test.truthy(SiteZeroLayout.Heights.v >= 7, "a character fits through a vent")
			-- The records room is only reachable through a vent.
			local MineBuilder = rt:require(SERVER .. ".World.MineBuilder")
			local reached = 0
			for r = 0, #SiteZeroLayout.Map - 1 do
				for c = 0, #SiteZeroLayout.Map[1] - 1 do
					if MineBuilder.kindAt(SiteZeroLayout, r, c) == "R" then
						for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
							local k = MineBuilder.kindAt(SiteZeroLayout, r + d[1], c + d[2])
							if k ~= "#" and k ~= "R" then
								Test.eq(k, "v", "the records room opens only onto the vent")
								reached += 1
							end
						end
					end
				end
			end
			Test.truthy(reached >= 1, "it has a way in")
		end)

		Test.it("stays within its budget: 1,000 parts, 48 lights, none with shadows", function()
			local parts, lights, shadows = countParts(built.Model)
			print(`        Site Zero: {parts} parts, {lights} lights ({shadows} with shadows)`)
			Test.truthy(parts <= 1000, `{parts} parts`)
			Test.truthy(lights <= 48, `{lights} lights`)
			Test.eq(shadows, 0)
		end)

		Test.it("keeps anomalies out of the safe entry, which holds the elevator", function()
			local safe, roam = SiteZeroLayout.SafeZone, SiteZeroLayout.AnomalyBounds
			Test.truthy(roam.MinZ > safe.MaxZ, "anomaly bounds end before the safe entry")
			for _, p in built.SpawnPoints do
				Test.falsy(ZoneInfo.inRect(p.Position, safe), p.Id)
			end
			local down = SiteZeroBuilder.arrival("Zone").Position
			Test.truthy(ZoneInfo.inRect(down, safe), "arrivals land in the safe entry")
			Test.truthy(ZoneInfo.inRect(down, ZoneInfo.Zones.SiteZero.Bounds), "inside Site Zero")
			local up = SiteZeroBuilder.arrival("Hub").Position
			Test.truthy(math.abs(up.X) < 196 and up.Z > -636 and up.Z < 0, "the hub arrival is inside the hub")
			Test.eq(ZoneInfo.at(up), nil, "the hub is not a zone")
		end)

		Test.it("does not overlap the hub or the other zones", function()
			local sz = ZoneInfo.Zones.SiteZero.Bounds
			for name, z in ZoneInfo.Zones do
				if name ~= "SiteZero" then
					local b = z.Bounds
					local apart = sz.MaxX < b.MinX or sz.MinX > b.MaxX or sz.MaxZ < b.MinZ or sz.MinZ > b.MaxZ
					Test.truthy(apart, "apart from " .. name)
				end
			end
			Test.truthy(sz.MaxX < -200, "outside the hub perimeter")
		end)

		Test.it("lets every resident species spawn under its own rules", function()
			local AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
			local AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig")
			local defs = {}
			for _, def in Defs.List do
				if table.find(def.Spawn.Zones, "SiteZero") then
					table.insert(defs, def)
				end
			end
			Test.truthy(#defs >= 6, "a mix of species")
			local spawner = AnomalySpawner.new({
				Zone = "SiteZero",
				MaxActive = 50,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = 0,
			}, defs, built.SpawnPoints, Rng.new(3))
			local state =
				{ ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {}, ZonePlayers = 1 }
			for _, def in defs do
				local valid = 0
				for _, p in built.SpawnPoints do
					if spawner:Validate(def.Id, p.Id, 0, state) then
						valid += 1
					end
				end
				Test.truthy(valid >= 1, def.Key .. " has a valid point in Site Zero")
			end
			Test.eq(AnomalyConfig.ZoneMaxActive.SiteZero, 5)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Site Zero access", function()
		local zone = ZoneAccess.get("SiteZero")
		local ready = {
			Rank = 5,
			Discovered = 6,
			Owned = { AdvancedScanner = true, ReinforcedContainment = true },
		}

		Test.it("is built and needs rank 5, six species, the Advanced Scanner and Reinforced Containment", function()
			Test.truthy(zone.Built)
			Test.eq(zone.Requires.Rank, 5)
			Test.eq(EconomyConfig.Ranks[5].Name, "Senior Researcher")
			Test.eq(zone.Requires.Discoveries, 6)
			Test.eq(zone.Requires.Equipment, "AdvancedScanner")
			Test.truthy(table.find(zone.Requires.Upgrades, "ReinforcedContainment"))
			Test.truthy(ZoneAccess.canEnter("SiteZero", ready))
		end)

		Test.it("refuses anyone missing any one requirement, and says which", function()
			local cases = {
				{ Rank = 4, Discovered = 6, Owned = { AdvancedScanner = true, ReinforcedContainment = true } },
				{ Rank = 5, Discovered = 5, Owned = { AdvancedScanner = true, ReinforcedContainment = true } },
				{ Rank = 5, Discovered = 6, Owned = { ReinforcedContainment = true } },
				{ Rank = 5, Discovered = 6, Owned = { AdvancedScanner = true } },
			}
			for i, progress in cases do
				local ok, reason = ZoneAccess.canEnter("SiteZero", progress)
				Test.falsy(ok, "case " .. i)
				Test.eq(reason, "Requirements")
				Test.eq(#ZoneAccess.missing(zone, progress), 1, "case " .. i)
			end
			local lines = ZoneAccess.describe(ZoneAccess.missing(zone, { Rank = 1, Discovered = 0, Owned = {} }))
			Test.eq(#lines, 4)
			Test.truthy(string.find(lines[4], "Reinforced Containment", 1, true), lines[4])
		end)

		Test.it("keeps beginners' zones unchanged", function()
			Test.eq(next(ZoneAccess.get("Blackwood").Requires), nil, "Blackwood open to all")
			local mines = ZoneAccess.get("HollowMines").Requires
			Test.eq(mines.Rank, 3)
			Test.eq(mines.Discoveries, 3)
			Test.eq(mines.Equipment, "ImprovedScanner")
			Test.eq(mines.Upgrades, nil)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Site Zero elevator (server)", function()
		local MineBuilder = rt:require(SERVER .. ".World.MineBuilder")
		local ZoneService = rt:require(SERVER .. ".Services.ZoneService")
		local sent, progress = {}, {}
		ZoneService:Init({
			WorldService = {
				GetZones = function()
					return {
						{ Name = "HollowMines", Bounds = ZoneInfo.Zones.HollowMines.Bounds },
						{ Name = "SiteZero", Bounds = ZoneInfo.Zones.SiteZero.Bounds },
					}
				end,
			},
			ResearchService = {
				ZoneProgress = function(_, player)
					return progress[player]
				end,
				CanEnterZone = function(_, player, id)
					return ZoneAccess.canEnter(id, progress[player])
				end,
			},
			NetService = {
				FireClient = function(_, name, player, kind, data)
					table.insert(sent, { Name = name, Player = player, Kind = kind, Data = data })
				end,
			},
		})
		local function fakePlayer(name, at)
			local character = Instance.new("Model")
			local humanoid = Instance.new("Humanoid")
			humanoid.Health = 100
			humanoid.Parent = character
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.CFrame = CFrame.new(at)
			root.Parent = character
			character.PrimaryPart = root
			character.Parent = rt.workspace
			return { Name = name, UserId = 1, Character = character, Parent = nil }
		end
		local function panelOf(model)
			for _, d in model:GetDescendants() do
				if d.Name == "LiftCall" then
					return d
				end
			end
		end
		local head = SiteZeroBuilder.buildHubLift(Instance.new("Folder"))
		local panel = panelOf(head)

		Test.it("goes to Site Zero from the hub and back up from inside", function()
			Test.eq(panel:GetAttribute(MineBuilder.LiftAttribute), "SiteZero")
			Test.eq(panel:GetAttribute("LiftObject"), "Service elevator")
			local bottom = panelOf(SiteZeroBuilder.build(Instance.new("Folder")).Model)
			Test.eq(bottom:GetAttribute(MineBuilder.LiftAttribute), "Hub")
			Test.truthy(
				ZoneInfo.inRect(bottom.CFrame.Position, SiteZeroLayout.SafeZone),
				"the way out is in the safe entry"
			)
		end)

		Test.it("refuses a Hollow Mines regular and lists all that is missing", function()
			local p = fakePlayer("Miner", panel.CFrame.Position + Vector3.new(0, 0, 3))
			progress[p] = { Rank = 3, Discovered = 4, Owned = { ImprovedScanner = true } }
			table.clear(sent)
			Test.eq(select(2, ZoneService:RequestLift(p, panel)), "Denied")
			Test.eq(sent[1].Data.Zone, "SiteZero")
			Test.eq(#sent[1].Data.Lines, 4)
		end)

		Test.it("sends a qualified senior researcher down", function()
			local p = fakePlayer("Senior", panel.CFrame.Position + Vector3.new(0, 0, 3))
			progress[p] = { Rank = 5, Discovered = 6, Owned = { AdvancedScanner = true, ReinforcedContainment = true } }
			table.clear(sent)
			Test.truthy(ZoneService:RequestLift(p, panel))
			Test.eq(sent[1].Kind, "Travel")
			Test.eq(sent[1].Data.Zone, "SiteZero")
		end)

		Test.it("lands each zone's riders at that zone's own hub entrance", function()
			local a = ZoneService.Arrivals
			Test.truthy(a.SiteZero.Up.Position.X < 0, "Site Zero riders come up in the west corner")
			Test.truthy(a.HollowMines.Up.Position.X > 0, "mine riders still come up in the east corner")
			Test.eq(a.HollowMines.Down, MineBuilder.arrival(nil, "Mine"), "mine arrivals unchanged")
			Test.eq(a.SiteZero.Down, SiteZeroBuilder.arrival("Zone"))
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("Attack shapes", function()
		Test.it("finds who is inside a circle and inside lanes", function()
			local circle = { Shape = "Circle", Center = Vector3.zero, Radius = 10 }
			Test.truthy(AttackShapes.contains(circle, Vector3.new(9, 5, 0)), "height does not matter")
			Test.falsy(AttackShapes.contains(circle, Vector3.new(11, 0, 0)))
			local lanes = { Shape = "Lanes", Center = Vector3.zero, Angles = { 0 }, Width = 6, Length = 30 }
			Test.truthy(AttackShapes.contains(lanes, Vector3.new(20, 0, 2.9)), "in the band")
			Test.falsy(AttackShapes.contains(lanes, Vector3.new(20, 0, 3.2)), "beside it")
			Test.falsy(AttackShapes.contains(lanes, Vector3.new(31, 0, 0)), "past its end")
			Test.falsy(AttackShapes.contains(lanes, Vector3.new(-10, 0, 0)), "not behind the source")
			local turned = { Shape = "Lanes", Center = Vector3.zero, Angles = { math.pi / 2 }, Width = 6, Length = 30 }
			Test.truthy(AttackShapes.contains(turned, Vector3.new(0, 0, 20)), "angles turn towards +Z")
		end)

		Test.it("sends lane angles through one attribute", function()
			local back = AttackShapes.decodeAngles(AttackShapes.encodeAngles({ 0, 2.0944, 4.18879 }))
			Test.eq(#back, 3)
			Test.truthy(math.abs(back[3] - 4.189) < 0.001)
			Test.eq(#AttackShapes.decodeAngles(nil), 0)
			Test.eq(#AttackShapes.decodeAngles(""), 0)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("CTU-009 The Eclipse", function()
		Test.it("is a Legendary Site Zero exclusive that needs the Advanced Scanner", function()
			Test.eq(ECLIPSE.Key, "Eclipse")
			Test.eq(ECLIPSE.Rarity, "Legendary")
			Test.eq(#ECLIPSE.Spawn.Zones, 1)
			Test.eq(ECLIPSE.Spawn.Zones[1], "SiteZero")
			Test.eq(ECLIPSE.Capture.ScannerTier, 2)
			Test.eq(EconomyConfig.Income.Eclipse, 1200) -- Phase 7E approved rate (was 2,500)
			Test.truthy(ECLIPSE.Model.HoverHeight >= 4, "floats")
		end)

		Test.it("dims its corona before every blackout, and a blackout never damages", function()
			local a = agent(ECLIPSE, { NextFlare = math.huge, NextBlackout = 0 })
			local warn = Eclipse.decide(a, near(20), 50, rng)
			Test.truthy(warn.BlackoutWarn, "warning first")
			Test.falsy(warn.Blackout, "not at once")
			Test.falsy(Eclipse.decide(a, near(20), 50 + et.BlackoutWarnTime - 0.1, rng).Blackout, "waits")
			local out = Eclipse.decide(a, near(20), 50 + et.BlackoutWarnTime + 0.01, rng)
			Test.truthy(out.Blackout)
			Test.eq(out.BlackoutRadius, et.BlackoutRadius)
			Test.eq(out.DisruptDuration, et.ScannerDisrupt, "scanners are disrupted for a while")
			-- Studio play-test regression: with a 10 s breach cooldown the scanner was back
			-- for only ~8 s between blackouts, shorter than the capture channel.
			local channel = Defs.get("CTU-009").Capture.ChannelTime
			for _, cooldown in { et.BlackoutCooldown, et.BreachBlackoutCooldown } do
				local window = cooldown + et.BlackoutWarnTime - et.ScannerDisrupt
				Test.truthy(window >= channel + 2, `a full capture fits between blackouts ({window} s)`)
			end
			-- An emergency recapture is longer (shared progress); a blackout must only
			-- pause it: the scanner is back before the shared progress is dropped.
			Test.truthy(et.ScannerDisrupt < Config.Recapture.ProgressResetAfter, "a blackout pauses a recapture")
			Test.falsy(out.Slam or out.Pulse or out.Disrupt, "nothing that can hurt")
			Test.eq(Config.Damage.Amount.Eclipse > 0, true, "flares (only) hurt during a breach")
		end)

		Test.it("telegraphs every flare and lands it where the ring was shown", function()
			local a = agent(ECLIPSE, { NextBlackout = math.huge })
			local w = Eclipse.decide(a, near(8), 10, rng)
			Test.truthy(w.Windup, "wind-up first")
			Test.eq(w.AttackKind, "Flare")
			Test.falsy(w.Slam)
			a.Position = Vector3.new(4, 0, 0)
			Test.falsy(Eclipse.decide(a, near(1), 10 + et.FlareWindup - 0.05, rng).Slam, "not early")
			local hit = Eclipse.decide(a, near(1), 10 + et.FlareWindup + 0.01, rng)
			Test.truthy(hit.Slam)
			Test.eq(hit.Slam, Vector3.zero, "at the announced spot")
			Test.eq(hit.SlamRadius, et.FlareRadius)
			Test.eq(hit.AttackKind, "Flare")
		end)

		Test.it("every flare can be walked out of", function()
			Test.truthy(et.FlareRadius <= WALK * (et.FlareWindup - REACTION), "flare radius vs wind-up")
			Test.truthy(ECLIPSE.Capture.MaxRange > et.FlareRadius + 4, "capture from outside the ring")
		end)

		Test.it("keeps its distance instead of chasing, and calms down when left alone", function()
			local a = agent(ECLIPSE, { NextFlare = math.huge, NextBlackout = math.huge })
			local d = Eclipse.decide(a, near(30), 0, rng)
			Test.truthy(d.Target, "repositions")
			Test.truthy((d.Target - Vector3.new(30, 0, 0)).Magnitude >= et.KeepDistance - 0.1, "keeps away")
			local calm = Eclipse.decide(agent(ECLIPSE, {}, "Hostile"), NOBODY, 0, rng)
			Test.truthy(calm.State == "Roaming" or calm.State == "Idle")
		end)

		Test.it("blacks out more often when it has escaped", function()
			Test.truthy(et.BreachBlackoutCooldown < et.BlackoutCooldown)
			local a = agent(ECLIPSE, { Escaped = true, NextFlare = math.huge, NextBlackout = 0 })
			Eclipse.decide(a, near(20), 0, rng)
			Eclipse.decide(a, near(20), et.BlackoutWarnTime + 0.1, rng)
			Test.truthy(math.abs(a.Data.NextBlackout - (et.BlackoutWarnTime + 0.1 + et.BreachBlackoutCooldown)) < 0.01)
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("CTU-010 The Unknown", function()
		Test.it("is a Mythic Site Zero exclusive that needs the Advanced Scanner", function()
			Test.eq(UNKNOWN.Key, "Unknown")
			Test.eq(UNKNOWN.Rarity, "Mythic")
			Test.eq(#UNKNOWN.Spawn.Zones, 1)
			Test.eq(UNKNOWN.Spawn.Zones[1], "SiteZero")
			Test.eq(UNKNOWN.Capture.ScannerTier, 2)
			Test.eq(EconomyConfig.Income.Unknown, 2000) -- Phase 7E approved rate (was 5,000)
		end)

		Test.it("has three distinct attacks, each telegraphed and walkable out of", function()
			local a = agent(UNKNOWN)
			local target = Vector3.new(10, 0, 0)
			local kinds = {}
			for _, p in Unknown.Patterns do
				local d = Unknown.attack(a, p, target)
				Test.truthy(d.Windup and (d.WindupTime or 0) > 0, p .. " is telegraphed")
				Test.falsy(d.Slam, p .. " never hits at once")
				kinds[d.AttackKind] = true
				local shape = if d.Lanes
					then {
						Shape = "Lanes",
						Center = d.Windup,
						Angles = d.Lanes,
						Width = d.LaneWidth,
						Length = d.LaneLength,
					}
					else { Shape = "Circle", Center = d.Windup, Radius = d.SlamRadius }
				Test.truthy(
					AttackShapes.escapeDistance(shape) <= WALK * (d.WindupTime - REACTION),
					`{p}: {AttackShapes.escapeDistance(shape)} studs in {d.WindupTime}s`
				)
			end
			Test.truthy(kinds.Rift and kinds.Fold and kinds.Collapse, "three different kinds")
			-- Different shapes and centres: under the player, bands from itself, around itself.
			local rift = Unknown.attack(a, "Rift", target)
			Test.eq(rift.Windup, target, "Rift opens under the player")
			local fold = Unknown.attack(a, "Fold", target)
			Test.eq(#fold.Lanes, ut.FoldLanes)
			Test.truthy(math.abs(fold.Lanes[1]) < 0.01, "the first band is aimed at the player")
			Test.eq(fold.Windup, a.Position, "bands start at the Unknown")
			local collapse = Unknown.attack(a, "Collapse", target)
			Test.eq(collapse.Windup, a.Position, "Collapse is around itself")
		end)

		Test.it("never repeats an attack twice in a row, and saves Collapse for close range", function()
			local a = agent(UNKNOWN)
			local last = nil
			local seen = {}
			for i = 1, 60 do
				local p = Unknown.choose(a, if i % 2 == 0 then 6 else 25, rng)
				Test.truthy(p ~= last, "no repeat at " .. i)
				if i % 2 == 1 then
					Test.truthy(p ~= "Collapse", "no Collapse from far away")
				end
				a.Data.LastPattern = p
				last = p
				seen[p] = true
			end
			Test.truthy(seen.Rift and seen.Fold and seen.Collapse, "uses all three")
		end)

		Test.it("lands each attack exactly where and how it was announced", function()
			local a = agent(UNKNOWN, { NextAttack = 0 })
			local w = Unknown.decide(a, near(10), 5, rng)
			Test.truthy(w.Windup, "announces")
			a.Position = Vector3.new(2, 0, 2) -- it may drift; the strike may not
			Test.falsy(Unknown.decide(a, near(10), 5 + w.WindupTime - 0.05, rng).Slam, "not early")
			local s = Unknown.decide(a, near(10), 5 + w.WindupTime + 0.01, rng)
			Test.eq(s.Slam, w.Windup)
			Test.eq(s.AttackKind, w.AttackKind)
			Test.eq(s.SlamRadius, w.SlamRadius)
			Test.eq(s.Lanes, w.Lanes)
		end)

		Test.it("keeps attacking while a beam holds it, but never slips away", function()
			Test.truthy(UNKNOWN.Capture.HoldsTarget, "the beam pins it")
			local a = agent(UNKNOWN, { NextAttack = 0, LastPattern = "Fold" })
			a.BeingCaptured = true
			local w = Unknown.decide(a, near(6), 0, rng)
			Test.truthy(w.Windup, "still attacks")
			local s = Unknown.decide(a, near(6), w.WindupTime + 0.1, rng)
			Test.truthy(s.Slam)
			Test.falsy(Unknown.decide(a, near(6), w.WindupTime + 1, rng).Teleport, "no slip while held")
		end)

		Test.it("spawns extremely rarely, under configurable conditions", function()
			local rules = UNKNOWN.Spawn.Conditions
			Test.truthy(rules.Chance > 0 and rules.Chance < 1, "Chance")
			Test.truthy(rules.MinZonePlayers >= 1, "MinZonePlayers")
			Test.truthy(rules.MinDepth >= 100, "MinDepth")
			Test.truthy(UNKNOWN.Spawn.RespawnCooldown >= 1200, "long cooldown")
			local AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
			local AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig")
			local points = {
				{
					Id = "Deep",
					Zone = "SiteZero",
					Position = Vector3.new(0, 0, 0),
					Tags = { "Sealed" },
					Depth = 300,
					Light = 0,
				},
				{
					Id = "Shallow",
					Zone = "SiteZero",
					Position = Vector3.new(50, 0, 0),
					Tags = { "Sealed" },
					Depth = 40,
					Light = 0,
				},
			}
			local spawner = AnomalySpawner.new({
				Zone = "SiteZero",
				MaxActive = 5,
				RarityWeights = AnomalyConfig.RarityWeights,
				PointCooldown = 0,
			}, { UNKNOWN }, points, Rng.new(5))
			local state =
				{ ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {}, ZonePlayers = 0 }
			Test.eq(select(2, spawner:Validate("CTU-010", "Deep", 0, state)), "not enough players in the zone")
			state.ZonePlayers = 1
			Test.truthy(spawner:Validate("CTU-010", "Deep", 0, state))
			Test.eq(select(2, spawner:Validate("CTU-010", "Shallow", 0, state)), "not deep enough")
			-- Chance: only that share of spawn checks even consider it.
			local hits = 0
			for _ = 1, 2000 do
				if spawner:Choose(0, state) then
					hits += 1
				end
			end
			local share = hits / 2000
			Test.truthy(math.abs(share - rules.Chance) < 0.05, `considered on {share} of checks`)
			-- And among other species it is the rarest tier there is.
			local weights = AnomalyConfig.RarityWeights
			for tier, w in weights do
				if tier ~= "Mythic" then
					Test.truthy(weights.Mythic < w, "Mythic rarer than " .. tier)
				end
			end
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("High-tier containment", function()
		local function setup(id, uid)
			local owner = { Name = "Owner" }
			local world = {
				isOwner = function(key, fid)
					return fid == 1 and key == owner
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
			assert(inv:Add(owner, { Uid = uid, AnomalyId = id, CapturedAt = 0 }))
			return m, inv, owner
		end
		local function needNow(m, key)
			local req = Config.Requirements[key]
			local t0 = req.IntervalMin + 2
			for s = 1, t0 do
				m:Tick(1, s)
			end
			return t0
		end

		Test.it("the Eclipse needs Backup Power to be stored", function()
			local m, inv, owner = setup("CTU-009", "E9")
			Test.eq(select(2, m:Store(owner, 1, "A", "E9", 0)), "NeedsBackupPower")
			Test.truthy(inv:Has(owner, "E9"), "kept safe in the player's cells")
			m:SetModifiers(1, { BackupPower = true })
			Test.truthy(m:Store(owner, 1, "A", "E9", 0))
		end)

		Test.it("the Unknown needs Reinforced Containment and Backup Power", function()
			local m, _, owner = setup("CTU-010", "U1")
			Test.eq(select(2, m:Store(owner, 1, "A", "U1", 0)), "NeedsReinforced")
			m:SetModifiers(1, { BackupPower = true })
			Test.eq(select(2, m:Store(owner, 1, "A", "U1", 0)), "NeedsReinforced")
			m:SetModifiers(1, { Reinforced = true })
			Test.eq(select(2, m:Store(owner, 1, "A", "U1", 0)), "NeedsBackupPower")
			m:SetModifiers(1, { Reinforced = true, BackupPower = true })
			Test.truthy(m:Store(owner, 1, "A", "U1", 0))
		end)

		Test.it("Eclipse maintenance is energy recalibration at the energy console", function()
			local req = Config.Requirements.Eclipse
			Test.eq(req.Need, "Energy")
			Test.eq(req.Device, "EnergyConsole")
			Test.truthy(ChamberLayout.isConsole("EnergyConsole"))
			local m, _, owner = setup("CTU-009", "E9")
			m:SetModifiers(1, { BackupPower = true })
			m:Store(owner, 1, "A", "E9", 0)
			Test.eq(select(2, m:Maintain(owner, 1, "A", "EnergyConsole", 1)), "NotNeeded")
			local t0 = needNow(m, "Eclipse")
			Test.truthy(m:Get(1, "A").NeedActive)
			Test.eq(select(2, m:Maintain(owner, 1, "A", "IntegrityPanel", t0)), "WrongDevice")
			Test.truthy(m:Maintain(owner, 1, "A", "EnergyConsole", t0 + 1))
			Test.falsy(m:Get(1, "A").NeedActive)
		end)

		Test.it("every removable floor mark is range-checked from where the last one was", function()
			-- Studio play-test regression: the last reality tear was measured against a
			-- missing device part and refused as TooFar.
			for _, req in Config.Requirements do
				local spawnsMarks = req.Need == "Crystals" or req.Need == "Integrity" or req.Need == "Reality"
				if spawnsMarks then
					Test.truthy(ChamberLayout.isMark(req.Device), `{req.Device} is a mark`)
				end
			end
			Test.truthy(ChamberLayout.isMark(ChamberLayout.TearName))
			Test.falsy(ChamberLayout.isMark("EnergyConsole"))
			Test.falsy(ChamberLayout.isMark("IntegrityPanel"))
		end)

		Test.it("the Unknown's maintenance runs in three stages, strictly in order", function()
			local req = Config.Requirements.Unknown
			Test.eq(#req.Steps, 2)
			Test.eq(req.Steps[1].Device, "IntegrityPanel")
			Test.eq(req.Steps[2].Device, "EnergyConsole")
			Test.eq(req.Device, ChamberLayout.TearName)
			Test.truthy(req.Marks >= 2, "several tears to seal")
			local m, _, owner = setup("CTU-010", "U1")
			m:SetModifiers(1, { Reinforced = true, BackupPower = true })
			m:Store(owner, 1, "A", "U1", 0)
			Test.eq(select(2, m:Step(owner, 1, "A", "IntegrityPanel", 1)), "NotNeeded")
			local t0 = needNow(m, "Unknown")
			local tear = ChamberLayout.TearName
			Test.eq(select(2, m:Maintain(owner, 1, "A", tear, t0)), "StepsPending", "no skipping to the end")
			Test.eq(select(2, m:Step(owner, 1, "A", "EnergyConsole", t0)), "OutOfOrder", "stage 2 before stage 1")
			Test.truthy(m:Step(owner, 1, "A", "IntegrityPanel", t0), "stage 1")
			Test.eq(select(2, m:Step(owner, 1, "A", "IntegrityPanel", t0)), "AlreadyDone")
			Test.eq(select(2, m:Maintain(owner, 1, "A", tear, t0)), "StepsPending", "still one to go")
			Test.falsy(m:StepsComplete(m:Get(1, "A")))
			Test.truthy(m:Step(owner, 1, "A", "EnergyConsole", t0), "stage 2")
			Test.truthy(m:StepsComplete(m:Get(1, "A")))
			local before = m:Get(1, "A").Stability
			Test.truthy(m:Maintain(owner, 1, "A", tear, t0 + 1), "stage 3 meets the need")
			local c = m:Get(1, "A")
			Test.falsy(c.NeedActive)
			Test.truthy(c.Stability >= before, "restored")
			-- The next need starts again from stage 1.
			local t1 = t0 + 1 + req.IntervalMin + 2
			for s = t0 + 2, t1 do
				m:Tick(1, s)
			end
			Test.truthy(m:Get(1, "A").NeedActive)
			Test.eq(m:StepsDone(m:Get(1, "A")), 0, "stages reset for a new need")
			Test.eq(select(2, m:Step(owner, 1, "A", "EnergyConsole", t1)), "OutOfOrder")
		end)

		Test.it("other owners cannot run the stages", function()
			local m, _, owner = setup("CTU-010", "U1")
			m:SetModifiers(1, { Reinforced = true, BackupPower = true })
			m:Store(owner, 1, "A", "U1", 0)
			local t0 = needNow(m, "Unknown")
			Test.eq(select(2, m:Step({ Name = "Other" }, 1, "A", "IntegrityPanel", t0)), "NotOwner")
		end)

		Test.it("the Colossus keeps its one-step integrity check", function()
			local steps = Manager.stepsOf(Config.Requirements.Colossus)
			Test.eq(#steps, 1)
			Test.eq(steps[1].Device, "IntegrityPanel")
			Test.eq(Config.Requirements.Colossus.Steps, nil, "the Colossus order is unchanged")
		end)

		Test.it("a reality tear is scenery: anchored, no collision, no value", function()
			local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
			local tear = Models.realityTear(CFrame.new(0, 0, 0), 1)
			Test.truthy(tear.PrimaryPart)
			for _, d in tear:GetDescendants() do
				if d:IsA("BasePart") then
					Test.truthy(d.Anchored)
					Test.falsy(d.CanCollide)
				end
			end
			Test.falsy(tear:HasTag("Anomaly"))
			tear:Destroy()
		end)
	end)

	---------------------------------------------------------------------------
	Test.describe("High-tier integration", function()
		Test.it("adds Site Zero contracts that each pay once", function()
			local ids = {
				EnterSiteZero = "EnteredZone",
				DiscoverEclipse = "Discovered",
				CaptureEclipse = "Captured",
				ContainLegendary = "Contained",
				DiscoverUnknown = "Discovered",
				ContainMythic = "Contained",
			}
			for id, event in ids do
				local c = EconomyConfig.contract(id)
				Test.truthy(c, id)
				Test.eq(c.Event, event, id)
				Test.truthy(c.Unique, id .. " counts each anomaly once")
				Test.truthy(c.Reward > 0 and c.Xp > 0, id)
			end
			Test.eq(EconomyConfig.contract("EnterSiteZero").Zone, "SiteZero")
			Test.eq(EconomyConfig.contract("ContainLegendary").Rarity, "Legendary")
			Test.eq(EconomyConfig.contract("ContainMythic").Rarity, "Mythic")
		end)

		Test.it("does not change any existing price, income or reward", function()
			local prices = {
				ImprovedScanner = 1500,
				InventoryExpansion = 2500,
				AdvancedScanner = 15000,
				ReinforcedContainment = 3500,
				AutomaticFeeder = 5000,
				BackupPower = 7500,
				ThirdChamber = 10000,
				FourthChamber = 25000,
			}
			for id, price in prices do
				Test.eq(EconomyConfig.upgrade(id).Price, price, id)
			end
			local income = {
				Blob = 60,
				Watcher = 150,
				Void = 350,
				Shade = 120,
				Shard = 300,
				Mimic = 450,
				Echo = 600, -- Phase 7E approved rate (was 750)
				Colossus = 750, -- Phase 7E approved rate (was 1,000)
			}
			for key, rate in income do
				Test.eq(EconomyConfig.Income[key], rate, key)
			end
			Test.eq(EconomyConfig.StartingBalance, 500)
			Test.eq(EconomyConfig.contract("CaptureBlobs").Reward, 400)
			Test.eq(EconomyConfig.contract("ContainEcho").Reward, 4000)
		end)

		Test.it("keeps beginner progression: nothing new is in Blackwood", function()
			for _, def in Defs.List do
				if def.Rarity == "Legendary" or def.Rarity == "Mythic" then
					Test.falsy(table.find(def.Spawn.Zones, "Blackwood"), def.Key)
					Test.falsy(table.find(def.Spawn.Zones, "HollowMines"), def.Key)
				end
			end
		end)

		Test.it("saved profiles keep Eclipse and Unknown items, chambers and stats", function()
			local ProfileSchema = rt:require(SERVER .. ".Data.ProfileSchema")
			local data = ProfileSchema.default()
			table.insert(data.Inventory.Items, { Uid = "U-eclipse-1", AnomalyId = "CTU-009", CapturedAt = 10 })
			data.Chambers.A = {
				Uid = "U-unknown-1",
				AnomalyId = "CTU-010",
				State = "Contained",
				Stability = 80,
				NeedActive = false,
			}
			table.insert(data.Research.Discovered, "CTU-009")
			table.insert(data.Research.Discovered, "CTU-010")
			data.Economy.Owned = { "BackupPower", "ReinforcedContainment" }
			local clean = ProfileSchema.reconcile(data, ProfileSchema.catalog())
			Test.eq(#clean.Inventory.Items, 1)
			Test.eq(clean.Inventory.Items[1].AnomalyId, "CTU-009")
			Test.eq(clean.Chambers.A.AnomalyId, "CTU-010")
			Test.truthy(table.find(clean.Research.Discovered, "CTU-010"))
			-- A Phase 7B profile (no new species, no new contracts) still loads unchanged.
			local old = ProfileSchema.default()
			old.Research.Contracts.EnterMines = { Progress = 1, Done = true, Counted = {} }
			local again = ProfileSchema.reconcile(old, ProfileSchema.catalog())
			Test.truthy(again.Research.Contracts.EnterMines.Done)
			Test.eq(again.Version, ProfileSchema.Version, "no version bump needed")
		end)

		Test.it("gives both species sounds from shipped files and client poses", function()
			local Audio = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyAudio")
			Test.truthy(Audio.Species.Eclipse.Windup and Audio.Species.Eclipse.Slam and Audio.Species.Eclipse.Blackout)
			Test.truthy(Audio.Species.Unknown.Windup and Audio.Species.Unknown.Slam)
			local fs = require("@lune/fs")
			local src = fs.readFile("src/client/Controllers/AnomalyAnimationController.luau")
			Test.truthy(string.find(src, "poses.Eclipse", 1, true), "Eclipse pose")
			Test.truthy(string.find(src, "poses.Unknown", 1, true), "Unknown pose")
			-- Reduce Motion: the Unknown's glitch jumps are skipped when calm.
			Test.truthy(string.find(src, "if not calm and twitch", 1, true), "glitches respect Reduce Motion")
		end)
	end)
end
