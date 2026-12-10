--!nonstrict
-- Phase 7F: sprinting. Stamina rules (Shared/Movement/Stamina), the server's
-- per-player manager (Server/Movement/SprintManager), where sprint is unlimited,
-- the remote and the client/server wiring.

local SERVER = "ServerScriptService.Server"
local Vector3 = require("@lune/roblox").Vector3

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Config = rt:require("ReplicatedStorage.Shared.Movement.MovementConfig")
	local Stamina = rt:require("ReplicatedStorage.Shared.Movement.Stamina")
	local ZoneInfo = rt:require("ReplicatedStorage.Shared.ZoneInfo")
	local Remotes = rt:require("ReplicatedStorage.Shared.Net.Remotes")
	local Validate = rt:require("ReplicatedStorage.Shared.Net.Validate")
	local SprintManager = rt:require(SERVER .. ".Movement.SprintManager")
	local fs = require("@lune/fs")

	local DT = 0.1
	local FIELD = { Wants = true, Eligible = true, Moving = true, Unlimited = false }
	local function input(over)
		local t = table.clone(FIELD)
		for k, v in over or {} do
			t[k] = v
		end
		return t
	end
	-- Seconds of `step` until `done(state, speed)` is true (or nil after `limit`).
	local function timeUntil(state, inp, done, limit)
		local t = 0
		while t < (limit or 60) do
			local speed = Stamina.step(state, Config, DT, inp)
			t += DT
			if done(state, speed) then
				return t
			end
		end
		return nil
	end
	local function near(a, b, tol)
		return a ~= nil and math.abs(a - b) <= (tol or DT + 1e-6)
	end

	local blackwood = ZoneInfo.Zones.Blackwood
	local function centre(r)
		return Vector3.new((r.MinX + r.MaxX) / 2, 0, (r.MinZ + r.MaxZ) / 2)
	end
	-- A point inside the zone but outside its safe area.
	local deepBlackwood = Vector3.new(0, 0, -950)

	Test.describe("Movement config", function()
		Test.it("uses the approved values", function()
			Test.eq(Config.WalkSpeed, 16)
			Test.eq(Config.SprintSpeed, 25)
			Test.eq(Config.StaminaSeconds, 12)
			Test.eq(Config.RecoverSeconds, 8)
			Test.truthy(Config.SprintSpeed > Config.WalkSpeed)
			Test.truthy(Config.RestartFraction > 0 and Config.RestartFraction < 1)
		end)
	end)

	Test.describe("Stamina rules", function()
		Test.it("gives 12 seconds of continuous sprint at sprint speed", function()
			local s = Stamina.new(Config)
			Test.eq(Stamina.step(s, Config, DT, input()), 25, "sprinting")
			local t = timeUntil(s, input(), function(_, speed)
				return speed == Config.WalkSpeed
			end)
			Test.truthy(near((t or 0) + DT, 12), `ran out after {t}`)
			Test.truthy(s.Exhausted)
		end)

		Test.it("recovers from empty to full in 8 seconds", function()
			local s = Stamina.new(Config)
			s.Stamina = 0
			s.Exhausted = true
			local t = timeUntil(s, input({ Wants = false }), function(st)
				return st.Stamina >= Config.StaminaSeconds - 1e-9
			end)
			Test.truthy(near(t, 8), `recovered in {t}`)
		end)

		Test.it("waits for the restart fraction after running out", function()
			local s = Stamina.new(Config)
			s.Stamina = 0
			s.Exhausted = true
			local t = timeUntil(s, input(), function(_, speed)
				return speed == Config.SprintSpeed
			end)
			-- 20% of 12 s = 2.4 s of stamina, recovered at 1.5 per second = 1.6 s.
			Test.truthy(near(t, 1.6, 0.25), `sprint again after {t}`)
		end)

		Test.it("never drains when standing still or not eligible", function()
			local s = Stamina.new(Config)
			s.Stamina = 5
			Test.eq(Stamina.step(s, Config, DT, input({ Moving = false })), 16)
			Test.truthy(s.Stamina > 5, "recovers while standing")
			local before = s.Stamina
			Test.eq(Stamina.step(s, Config, DT, input({ Eligible = false })), 16, "dead or seated: walk")
			Test.truthy(s.Stamina >= before)
		end)

		Test.it("is unlimited in safe places, and recovers there", function()
			local s = Stamina.new(Config)
			s.Stamina = 3
			for _ = 1, 600 do -- 60 s of sprinting
				Test.eq(Stamina.step(s, Config, DT, input({ Unlimited = true })), 25)
			end
			Test.eq(s.Stamina, Config.StaminaSeconds, "full again, never spent")
		end)

		Test.it("keeps partial stamina across a zone boundary", function()
			local s = Stamina.new(Config)
			for _ = 1, 50 do -- 5 s in the zone
				Stamina.step(s, Config, DT, input())
			end
			Test.truthy(near(s.Stamina, 7, 1e-6))
			Stamina.step(s, Config, DT, input({ Unlimited = true })) -- into the safe area
			Test.truthy(s.Stamina > 7, "recovering while sprinting for free")
			Stamina.step(s, Config, DT, input()) -- back into the zone: draining again
			Test.truthy(s.Stamina < 7.2)
		end)
	end)

	Test.describe("Where sprint is unlimited", function()
		Test.it("in the hub, HQ, the avenue and every facility plot", function()
			Test.truthy(Stamina.isUnlimited(Vector3.new(0, 0, 14)), "spawn")
			Test.truthy(Stamina.isUnlimited(Vector3.new(0, 0, 76)), "HQ")
			Test.truthy(Stamina.isUnlimited(Vector3.new(0, 0, -600)), "avenue by the gate")
			for _, x in { -90, 90 } do
				for _, z in { -70, -210, -350, -490 } do
					Test.truthy(Stamina.isUnlimited(Vector3.new(x, 0, z)), `facility at {x},{z}`)
				end
			end
		end)

		Test.it("in every zone's safe area, not deeper in", function()
			for name, zone in ZoneInfo.Zones do
				Test.truthy(Stamina.isUnlimited(centre(zone.SafeZone)), name .. " safe area")
			end
			Test.falsy(Stamina.isUnlimited(deepBlackwood), "deep in Blackwood")
			Test.falsy(Stamina.isUnlimited(centre(ZoneInfo.Zones.HollowMines.Bounds)), "Hollow Mines")
			Test.falsy(Stamina.isUnlimited(centre(ZoneInfo.Zones.SiteZero.Bounds)), "Site Zero")
			Test.truthy(blackwood ~= nil)
		end)
	end)

	Test.describe("Server sprint manager", function()
		local function probe(pos, over)
			local p = { Eligible = true, Moving = true, Position = pos }
			for k, v in over or {} do
				p[k] = v
			end
			return p
		end

		Test.it("sprints only after the client asks, and stops when it lets go", function()
			local m = SprintManager.new(Config)
			Test.eq(m:Step("A", DT, probe(deepBlackwood)).Speed, 16, "no request")
			m:SetWants("A", true)
			local r = m:Step("A", DT, probe(deepBlackwood))
			Test.eq(r.Speed, 25)
			Test.truthy(r.Active)
			Test.falsy(r.Unlimited)
			m:SetWants("A", false)
			Test.eq(m:Step("A", DT, probe(deepBlackwood)).Speed, 16)
		end)

		Test.it("keeps each player's stamina separate (multiplayer)", function()
			local m = SprintManager.new(Config)
			m:SetWants("A", true)
			for _ = 1, 60 do
				m:Step("A", DT, probe(deepBlackwood))
				m:Step("B", DT, probe(deepBlackwood))
			end
			Test.truthy(m:Step("A", DT, probe(deepBlackwood)).Fraction < 0.55, "A spent stamina")
			Test.eq(m:Step("B", DT, probe(deepBlackwood)).Fraction, 1, "B untouched")
			m:SetWants("B", true)
			Test.eq(m:Step("B", DT, probe(deepBlackwood)).Speed, 25)
		end)

		Test.it("cannot be refilled by spamming the request", function()
			local m = SprintManager.new(Config)
			for _ = 1, 125 do -- just over 12 s with the request flipping every tick
				m:SetWants("A", true)
				m:Step("A", DT, probe(deepBlackwood))
				m:SetWants("A", true)
			end
			local r = m:Step("A", DT, probe(deepBlackwood))
			Test.eq(r.Speed, 16, "out of stamina")
			Test.truthy(r.Fraction < Config.RestartFraction)
		end)

		Test.it("refills, walks and clears the request on respawn", function()
			local m = SprintManager.new(Config)
			m:SetWants("A", true)
			for _ = 1, 80 do
				m:Step("A", DT, probe(deepBlackwood))
			end
			m:Reset("A")
			local r = m:Step("A", DT, probe(deepBlackwood))
			Test.eq(r.Fraction, 1)
			Test.eq(r.Speed, 16, "a new character does not keep sprinting")
		end)

		Test.it("walks a dead or seated player, and forgets players who leave", function()
			local m = SprintManager.new(Config)
			m:SetWants("A", true)
			Test.eq(m:Step("A", DT, probe(deepBlackwood, { Eligible = false })).Speed, 16)
			m:Remove("A")
			Test.eq(m:StateOf("A"), nil)
		end)
	end)

	Test.describe("Sprint wiring", function()
		Test.it("has a rate-limited, boolean-only SetSprint remote", function()
			local spec = Remotes.Events.SetSprint
			Test.eq(spec.Direction, "ClientToServer")
			Test.truthy(spec.RateLimit and spec.RateLimit.Max <= 20)
			local check = Validate.Args(Validate.Boolean())
			Test.truthy(check(true))
			Test.falsy(check("yes"))
			Test.falsy(check(1))
		end)

		Test.it("the server sets speed; the client only asks", function()
			local server = fs.readFile("src/server/Services/SprintService.luau")
			Test.truthy(string.find(server, "Validate.Args(Validate.Boolean())", 1, true))
			Test.truthy(string.find(server, "humanoid.WalkSpeed = report.Speed", 1, true))
			Test.truthy(string.find(server, "CharacterAdded", 1, true), "respawn resets")
			local client = fs.readFile("src/client/Controllers/SprintController.luau")
			Test.falsy(string.find(client, "WalkSpeed", 1, true), "client never sets speed")
			Test.truthy(string.find(client, "Enum.KeyCode.LeftShift", 1, true))
			Test.truthy(string.find(client, "Enum.KeyCode.ButtonL3", 1, true))
			Test.truthy(
				string.find(client, "BindActionAtPriority(\n\t\tACTION,\n\t\tonAction,\n\t\ttrue", 1, true),
				"touch button"
			)
			Test.truthy(string.find(client, "ReduceMotion", 1, true))
		end)
	end)
end
