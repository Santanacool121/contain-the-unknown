--!nonstrict
-- When escaped anomalies may hurt players (server/Containment/DamageRules).

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Config = rt:require(SERVER .. ".Containment.ContainmentConfig")
	local DamageRules = rt:require(SERVER .. ".Containment.DamageRules")

	local D = Config.Damage
	local HERE = Vector3.new(500, 0, 500)
	local AREAS = {
		{ Rect = { MinX = -40, MaxX = 40, MinZ = -702, MaxZ = -643 } }, -- checkpoint
		{ Circle = { Center = Vector3.new(100, 0, 0), Radius = D.SpawnSafeRadius } }, -- a facility spawn
	}

	Test.describe("Anomaly damage", function()
		Test.it("depends on the anomaly: the Blob never attacks", function()
			local rules = DamageRules.new(D)
			local p = {}
			Test.eq(select(2, rules:TryHit(p, "U1", "Blob", 100, HERE, AREAS)), "NoDamage")
			Test.eq(rules:TryHit(p, "U2", "Watcher", 100, HERE, AREAS), D.Amount.Watcher)
			Test.eq(rules:TryHit({}, "U3", "Void", 100, HERE, AREAS), D.Amount.Void)
			Test.truthy(D.Amount.Watcher > 0 and D.Amount.Void > 0 and D.Amount.Watcher < 100, "non-lethal hits")
		end)

		Test.it("has per-attacker and per-player cooldowns", function()
			local rules = DamageRules.new(D)
			local p = {}
			Test.truthy(rules:TryHit(p, "U1", "Watcher", 100, HERE, AREAS) > 0)
			Test.eq(select(2, rules:TryHit(p, "U1", "Watcher", 100.5, HERE, AREAS)), "Cooldown", "same attacker")
			Test.eq(select(2, rules:TryHit(p, "U2", "Void", 100.5, HERE, AREAS)), "Cooldown", "any attacker, too soon")
			Test.truthy(
				rules:TryHit(p, "U2", "Void", 100 + D.PerPlayerCooldown, HERE, AREAS) > 0,
				"other attacker later"
			)
			Test.eq(
				select(2, rules:TryHit(p, "U1", "Watcher", 100 + D.PerAttackerCooldown - 0.1, HERE, AREAS)),
				"Cooldown",
				"same attacker before its cooldown"
			)
			Test.truthy(rules:TryHit(p, "U1", "Watcher", 100 + D.PerAttackerCooldown + 2, HERE, AREAS) > 0)
		end)

		Test.it("protects players for a while after every respawn", function()
			local rules = DamageRules.new(D)
			local p = {}
			rules:MarkSpawned(p, 50)
			Test.eq(
				select(2, rules:TryHit(p, "U1", "Watcher", 50 + D.SpawnProtection - 0.1, HERE, AREAS)),
				"SpawnProtected"
			)
			Test.truthy(rules:TryHit(p, "U1", "Watcher", 50 + D.SpawnProtection, HERE, AREAS) > 0)
			rules:MarkSpawned(p, 200) -- died and respawned
			Test.eq(select(2, rules:TryHit(p, "U1", "Watcher", 201, HERE, AREAS)), "SpawnProtected", "again")
		end)

		Test.it("never hurts players in safe areas or at spawn points", function()
			local rules = DamageRules.new(D)
			local p = {}
			Test.eq(
				select(2, rules:TryHit(p, "U1", "Void", 100, Vector3.new(0, 0, -670), AREAS)),
				"SafeArea",
				"checkpoint"
			)
			Test.eq(select(2, rules:TryHit(p, "U1", "Void", 100, Vector3.new(105, 3, 4), AREAS)), "SafeArea", "spawn")
			Test.truthy(rules:TryHit(p, "U1", "Void", 100, Vector3.new(130, 0, 0), AREAS) > 0, "outside")
		end)

		Test.it("forgets a player who left", function()
			local rules = DamageRules.new(D)
			local p = {}
			rules:TryHit(p, "U1", "Watcher", 100, HERE, AREAS)
			rules:RemovePlayer(p)
			Test.truthy(rules:TryHit(p, "U1", "Watcher", 100.1, HERE, AREAS) > 0)
		end)
	end)
end
