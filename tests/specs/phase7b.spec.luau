--!nonstrict
-- Phase 7B: Hollow Mines access (shared rules and the server lift), the breach
-- alarm, debug hooks in published servers, and multi-zone spawning.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame = roblox.Instance, roblox.Vector3, roblox.CFrame

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local ZoneAccess = rt:require("ReplicatedStorage.Shared.ZoneAccess")

	-- A fake player with a live character standing at `at`.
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

	Test.describe("Hollow Mines access", function()
		local mines = ZoneAccess.get("HollowMines")

		Test.it("is built and needs Field Investigator, three species and the Improved Scanner", function()
			Test.truthy(mines.Built, "built")
			Test.eq(mines.Requires.Rank, 3)
			Test.eq(mines.Requires.Discoveries, 3)
			Test.eq(mines.Requires.Equipment, "ImprovedScanner")
			local EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig")
			Test.eq(EconomyConfig.Ranks[3].Name, "Field Investigator")
		end)

		Test.it("opens exactly when every requirement is met", function()
			local ready = { Rank = 3, Discovered = 3, Owned = { ImprovedScanner = true } }
			Test.truthy(ZoneAccess.canEnter("HollowMines", ready))
			local cases = {
				{ Rank = 2, Discovered = 3, Owned = { ImprovedScanner = true } },
				{ Rank = 3, Discovered = 2, Owned = { ImprovedScanner = true } },
				{ Rank = 3, Discovered = 3, Owned = {} },
			}
			for i, progress in cases do
				local ok, reason = ZoneAccess.canEnter("HollowMines", progress)
				Test.falsy(ok, "case " .. i)
				Test.eq(reason, "Requirements", "case " .. i)
				Test.eq(#ZoneAccess.missing(mines, progress), 1, "case " .. i .. " misses one thing")
			end
		end)

		Test.it("explains each missing requirement in plain words", function()
			local lines = ZoneAccess.describe(ZoneAccess.missing(mines, { Rank = 2, Discovered = 1, Owned = {} }))
			Test.eq(#lines, 3)
			Test.truthy(string.find(lines[1], "Field Investigator", 1, true), lines[1])
			Test.truthy(string.find(lines[1], "Junior Researcher", 1, true), lines[1])
			Test.truthy(string.find(lines[2], "3", 1, true) and string.find(lines[2], "1", 1, true), lines[2])
			Test.truthy(string.find(lines[3], "Improved Scanner", 1, true), lines[3])
		end)
	end)

	Test.describe("Mine lift (server)", function()
		local MineBuilder = rt:require(SERVER .. ".World.MineBuilder")
		local MineLayout = rt:require(SERVER .. ".World.MineLayout")
		local ZoneService = rt:require(SERVER .. ".Services.ZoneService")
		local sent = {}
		local progress = {}
		local research = {
			ZoneProgress = function(_, player)
				return progress[player]
			end,
			CanEnterZone = function(_, player, id)
				return ZoneAccess.canEnter(id, progress[player])
			end,
		}
		local net = {
			FireClient = function(_, name, player, kind, data)
				table.insert(sent, { Name = name, Player = player, Kind = kind, Data = data })
			end,
		}
		ZoneService:Init({
			WorldService = {
				GetZones = function()
					return {}
				end,
			},
			ResearchService = research,
			NetService = net,
		})
		local folder = Instance.new("Folder")
		local head = MineBuilder.buildHubLift(folder)
		local panel
		for _, d in head:GetDescendants() do
			if d.Name == "LiftCall" then
				panel = d
			end
		end
		local nearPanel = panel.CFrame.Position + Vector3.new(0, 0, 3)

		Test.it("refuses a player who is not ready and says what is missing", function()
			local p = fakePlayer("Rookie", nearPanel)
			progress[p] = { Rank = 1, Discovered = 0, Owned = {} }
			table.clear(sent)
			local ok, reason = ZoneService:RequestLift(p, panel)
			Test.falsy(ok)
			Test.eq(reason, "Denied")
			Test.eq(#sent, 1)
			Test.eq(sent[1].Name, "ZoneFeedback")
			Test.eq(sent[1].Kind, "Denied")
			Test.eq(sent[1].Data.Zone, "HollowMines")
			Test.eq(#sent[1].Data.Lines, 3)
		end)

		Test.it("sends a qualified player down, and only from beside the panel", function()
			local far = fakePlayer("Far", nearPanel + Vector3.new(40, 0, 0))
			progress[far] = { Rank = 3, Discovered = 3, Owned = { ImprovedScanner = true } }
			Test.eq(select(2, ZoneService:RequestLift(far, panel)), "TooFar")
			local p = fakePlayer("Ready", nearPanel)
			progress[p] = { Rank = 3, Discovered = 3, Owned = { ImprovedScanner = true } }
			table.clear(sent)
			Test.truthy(ZoneService:RequestLift(p, panel))
			Test.eq(sent[1].Kind, "Travel")
			Test.eq(select(2, ZoneService:RequestLift(p, panel)), "Cooldown", "no double rides")
		end)

		Test.it("refuses a player without a living character", function()
			local p = fakePlayer("Ghost", nearPanel)
			p.Character:FindFirstChildOfClass("Humanoid").Health = 0
			progress[p] = { Rank = 6, Discovered = 9, Owned = { ImprovedScanner = true } }
			Test.eq(select(2, ZoneService:RequestLift(p, panel)), "NotAlive")
		end)

		Test.it("lands arrivals on open floor: the mine checkpoint and the hub pad", function()
			local down = MineBuilder.arrival(nil, "Mine").Position
			local r = MineLayout.SafeZone
			Test.truthy(down.X > r.MinX and down.X < r.MaxX and down.Z > r.MinZ and down.Z < r.MaxZ, "mine safe zone")
			local up = MineBuilder.arrival(nil, "Hub").Position
			Test.truthy(math.abs(up.X) < 196 and up.Z > -636, "inside the hub")
		end)
	end)

	Test.describe("Breach alarm", function()
		Test.it("uses a sound file that ships with Roblox and has a visual fallback", function()
			local Audio = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyAudio")
			Test.truthy(string.match(Audio.Alarm.Id, "^rbxasset://sounds/"), Audio.Alarm.Id)
			Test.truthy(#Audio.Alarm.Beeps >= 2, "beep pattern")
			local client = fs.readFile("src/client/Controllers/AmbienceController.luau")
			Test.truthy(string.find(client, "CONTAINMENT BREACH", 1, true), "screen alarm text")
			Test.truthy(string.find(client, "AUDIO UNAVAILABLE", 1, true), "audio failure fallback")
			local server = fs.readFile("src/server/Services/BreachService.luau")
			Test.falsy(string.find(server, 'Instance.new("Sound")', 1, true), "server makes no sound itself")
		end)
	end)

	Test.describe("Debug hooks", function()
		Test.it("every CTU_*Debug hook is created behind DebugAccess.enabled(), in ServerStorage", function()
			local found = 0
			for _, name in fs.readDir("src/server/Services") do
				local source = fs.readFile("src/server/Services/" .. name)
				local start = 1
				while true do
					local at = string.find(source, 'hook.Name = "CTU_', start, true)
					if at == nil then
						break
					end
					found += 1
					-- The function that creates the hook must check DebugAccess first.
					local before = string.sub(source, 1, at)
					local fnStart = 0
					for pos in string.gmatch(before, "()function") do
						fnStart = pos
					end
					local body = string.sub(source, fnStart, at)
					Test.truthy(string.find(body, "if not DebugAccess.enabled() then", 1, true), name .. " guards")
					local after = string.sub(source, at, at + 4000)
					Test.truthy(string.find(after, "hook.Parent = ServerStorage", 1, true), name .. " ServerStorage")
					start = at + 1
				end
			end
			Test.truthy(found >= 4, "found " .. found .. " hooks")
			local DebugAccess = rt:require(SERVER .. ".Util.DebugAccess")
			Test.falsy(DebugAccess.allowed(false, true), "a published server never allows debug")
		end)
	end)
	Test.describe("CTU-007 The Echo", function()
		local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
		local Echo = rt:require(SERVER .. ".Anomalies.Behaviors.Echo")
		local Mimic = rt:require(SERVER .. ".Anomalies.Behaviors.Mimic")
		local Rng = rt:require(SERVER .. ".Util.Rng")
		local ECHO = Defs.get("CTU-007")
		local t = ECHO.Tuning
		local rng = Rng.new(5)

		local function agent(data)
			return {
				Def = ECHO,
				State = "Idle",
				StateTime = 0,
				Position = Vector3.zero,
				Home = Vector3.zero,
				Target = nil,
				BeingCaptured = false,
				Data = data or {},
			}
		end
		local function seen(scanning, distance)
			local v = {
				Key = "P",
				Position = Vector3.new(distance or 20, 0, 0),
				Distance = distance or 20,
				Observing = scanning,
				Scanning = scanning,
				Lit = scanning,
			}
			return { Players = { v }, Nearest = v, Lamps = {} }
		end

		Test.it("is an Epic, mine-only species that needs the Advanced Scanner and a reveal", function()
			Test.eq(ECHO.Key, "Echo")
			Test.eq(ECHO.Rarity, "Epic")
			Test.eq(ECHO.Capture.ScannerTier, 2)
			Test.truthy(ECHO.Capture.RequiresReveal, "must be identified first")
			Test.eq(#ECHO.Spawn.Zones, 1)
			Test.eq(ECHO.Spawn.Zones[1], "HollowMines")
			Test.truthy(t.MaxDecoys >= 1 and t.MaxDecoys <= 3, "a limited number of false signals")
		end)

		Test.it("projects false signals on a timer while concealed, never faster", function()
			local a = agent()
			local first = Echo.decide(a, seen(false), 0, rng)
			Test.truthy(first.Echo, "first call")
			local again = Echo.decide(a, seen(false), t.DecoyInterval - 0.1, rng)
			Test.falsy(again.Echo, "waits DecoyInterval")
			Test.truthy(Echo.decide(a, seen(false), t.DecoyInterval + 0.1, rng).Echo, "then calls again")
		end)

		Test.it("reveals the real Echo after RevealTime of scanning and collapses its false signals", function()
			local a = agent()
			Test.falsy(Echo.decide(a, seen(true), 0, rng).Disguised ~= nil, "not yet")
			local held = Echo.decide(a, seen(true), t.RevealTime - 0.1, rng)
			Test.truthy(held.Hold, "holds still under the beam")
			local revealed = Echo.decide(a, seen(true), t.RevealTime + 0.05, rng)
			Test.eq(revealed.Disguised, false)
			Test.truthy(revealed.Collapse, "false signals collapse")
			Test.truthy(a.Data.Revealed)
		end)

		Test.it("a break in scanning restarts the count", function()
			local a = agent()
			Echo.decide(a, seen(true), 0, rng)
			Echo.decide(a, seen(false), t.RevealTime * 0.8, rng)
			local d = Echo.decide(a, seen(true), t.RevealTime * 1.1, rng)
			Test.falsy(d.Disguised == false, "not revealed after an interrupted scan")
		end)

		Test.it("a false signal dissolves when verified and fades when ignored, and never projects more", function()
			local d = agent({ Decoy = true, ExpireAt = 100 })
			Test.falsy(Echo.decide(d, seen(false), 0, rng).Echo, "decoys never call")
			Echo.decide(d, seen(true), 1, rng)
			local exposed = Echo.decide(d, seen(true), 1 + t.RevealTime, rng)
			Test.truthy(exposed.Dissolve, "false signal exposed")
			Test.falsy(exposed.Disguised == false, "a decoy is never revealed as real")
			local idle = agent({ Decoy = true, ExpireAt = 10 })
			Test.truthy(Echo.decide(idle, seen(false), 11, rng).Fade, "fades after its lifetime")
		end)

		Test.it("real and false signals behave the same under the beam until verified", function()
			local real, fake = agent(), agent({ Decoy = true, ExpireAt = 100 })
			local a = Echo.decide(real, seen(true), 0, rng)
			local b = Echo.decide(fake, seen(true), 0, rng)
			Test.eq(a.State, b.State)
			Test.eq(a.Hold, b.Hold)
		end)

		Test.it("revealed and left alone, it conceals itself again", function()
			local a = agent({ Revealed = true })
			Echo.decide(a, { Players = {}, Nearest = nil, Lamps = {} }, 0, rng)
			local d = Echo.decide(a, { Players = {}, Nearest = nil, Lamps = {} }, t.RevealedFor + 0.1, rng)
			Test.eq(d.Disguised, true)
		end)

		Test.it("the Mimic still reveals through the shared scan timer", function()
			local mimic = Defs.get("CTU-006")
			local a = agent()
			a.Def = mimic
			Mimic.decide(a, seen(true), 0, rng)
			local d = Mimic.decide(a, seen(true), mimic.Tuning.RevealTime + 0.05, rng)
			Test.eq(d.Disguised, false)
		end)

		Test.it("capture: refused while unverified and without the Advanced Scanner", function()
			local CaptureManager = rt:require(SERVER .. ".Anomalies.CaptureManager")
			local CaptureInventory = rt:require(SERVER .. ".Anomalies.CaptureInventory")
			local Equipment = rt:require("ReplicatedStorage.Shared.Equipment")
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
			w.players[p] = { Position = Vector3.new(5, 0, 0), Alive = true, HasScanner = true, ScannerTier = 2 }
			w.anomalies.E1 = {
				Uid = "E1",
				AnomalyId = ECHO.Id,
				Position = Vector3.zero,
				Capturable = true,
				Concealed = true,
				Capture = ECHO.Capture,
			}
			Test.eq(select(2, m:CanStart(p, "E1", 0)), "Unidentified")
			w.anomalies.E1.Concealed = false
			w.players[p].ScannerTier = 1
			Test.eq(select(2, m:CanStart(p, "E1", 0)), "ScannerTooWeak")
			w.players[p].ScannerTier = 2
			Test.truthy(m:CanStart(p, "E1", 0), "advanced scanner, verified")
		end)

		Test.it("needs a sound-dampened chamber: a SoundSuppressor device that fits the row", function()
			local ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig")
			local ChamberLayout = rt:require(SERVER .. ".World.ChamberLayout")
			local req = ContainmentConfig.Requirements.Echo
			Test.eq(req.Need, "Acoustics")
			Test.eq(req.Device, "SoundSuppressor")
			Test.eq(ECHO.Containment.ChamberType, "Dampened")
			local xs = {}
			local found = false
			for _, d in ChamberLayout.Devices do
				found = found or d.Name == "SoundSuppressor"
				table.insert(xs, d.X)
				Test.truthy(math.abs(d.X) + 1.3 <= 12, d.Name .. " inside the 26-stud room")
			end
			Test.truthy(found, "device exists")
			table.sort(xs)
			for i = 2, #xs do
				Test.truthy(xs[i] - xs[i - 1] >= 2.6 + 0.5, "devices do not overlap")
			end
		end)

		Test.it("builds a small, original model with a light and no text", function()
			local Models = rt:require(SERVER .. ".Anomalies.AnomalyModels")
			local model = Models.build(ECHO, CFrame.new(0, 4, 0), "E-test")
			local parts, lights = 0, 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				elseif d:IsA("Light") then
					lights += 1
				end
				Test.falsy(d:IsA("TextLabel") or d:IsA("BillboardGui"), "no text")
			end
			Test.truthy(parts <= 20, parts .. " parts")
			Test.eq(lights, 1)
			Models.setDisguised(model, true)
			Test.eq(model:GetAttribute("Disguised"), true)
			Test.eq(model:FindFirstChild("Core"):FindFirstChildOfClass("PointLight").Enabled, true, "still glows")
			model:Destroy()
		end)

		Test.it("has sounds from bundled files, including a far-carrying call", function()
			local Audio = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyAudio")
			local set = Audio.Species.Echo
			Test.truthy(set and set.Call and set.Dissolve, "call and dissolve sounds")
			Test.truthy(set.Call.MaxDistance > Audio.MaxDistance, "the call carries")
			for _, sound in set do
				Test.truthy(string.match(sound.Id, "^rbxasset://sounds/"), sound.Id)
			end
		end)
	end)
end
