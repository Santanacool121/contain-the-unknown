--!nonstrict
-- Phase 7E: private alpha store isolation, and smoke tests for the balance
-- simulations in tests/sim (they must keep running against the real modules).
-- Part 2 applied the approved balance pass (docs/BALANCE_REPORT.md).

local roblox = require("@lune/roblox")
local Rarity = require("../sim/Rarity")
local ProgressionSim = require("../sim/Progression")

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local DataConfig = rt:require(SERVER .. ".Data.DataConfig")
	local StoreChoice = rt:require(SERVER .. ".Data.StoreChoice")
	local env = {
		Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions"),
		EconomyConfig = rt:require("ReplicatedStorage.Shared.Economy.EconomyConfig"),
		ZoneAccess = rt:require("ReplicatedStorage.Shared.ZoneAccess"),
		EventDefinitions = rt:require("ReplicatedStorage.Shared.Events.EventDefinitions"),
		AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner"),
		AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig"),
		ContainmentConfig = rt:require(SERVER .. ".Containment.ContainmentConfig"),
		Ledger = rt:require(SERVER .. ".Economy.Ledger"),
		Progression = rt:require(SERVER .. ".Economy.Progression"),
		Upgrades = rt:require(SERVER .. ".Economy.Upgrades"),
		Income = rt:require(SERVER .. ".Economy.Income"),
		Rng = rt:require(SERVER .. ".Util.Rng"),
	}

	Test.describe("Private alpha data isolation", function()
		local names = DataConfig.StoreNames

		Test.it("keeps three distinct stores", function()
			Test.truthy(names.Development ~= names.Alpha, "DEV and ALPHA differ")
			Test.truthy(names.Alpha ~= names.Production, "ALPHA and PROD differ")
			Test.truthy(names.Development ~= names.Production, "DEV and PROD differ")
		end)

		Test.it("never enables production saves in the repository", function()
			Test.eq(#DataConfig.ProductionPlaceIds, 0, "ProductionPlaceIds stays empty until release")
		end)

		Test.it("uses DEV in Studio, ALPHA on live test servers, PROD only for listed places", function()
			Test.eq(StoreChoice.name(true, 123, names, {}), names.Development)
			Test.eq(StoreChoice.name(true, 123, names, { 123 }), names.Development, "Studio never uses PROD")
			Test.eq(StoreChoice.name(false, 123, names, {}), names.Alpha, "private alpha")
			Test.eq(StoreChoice.name(false, 123, names, { 999 }), names.Alpha, "another place")
			Test.eq(StoreChoice.name(false, 999, names, { 999 }), names.Production, "release place only")
		end)
	end)

	Test.describe("Balance simulations (tests/sim)", function()
		local points = rt:require(SERVER .. ".World.SiteZeroBuilder").build(roblox.Instance.new("Folder")).SpawnPoints

		Test.it("rarity: keeps the real spawn rules (zone cap, one Unknown, cooldowns)", function()
			local r = Rarity.run(env, { Zone = "SiteZero", Points = points, Players = 1, Hours = 2, Seed = 5 })
			local unknown = r.BySpecies.Unknown
			local cooldown = env.Defs.get("CTU-010").Spawn.RespawnCooldown
			Test.lessOrEqual(unknown.Spawns, math.ceil(2 * 3600 / cooldown), "bound by the cooldown")
			Test.truthy(r.BySpecies.Void.Spawns > 0, "other species spawn")
		end)

		Test.it("rarity: applies spawn overrides without changing the game data", function()
			local before = env.Defs.get("CTU-009").Spawn.RespawnCooldown
			local r = Rarity.run(env, {
				Zone = "SiteZero",
				Points = points,
				Players = 1,
				Hours = 2,
				Seed = 5,
				Overrides = { Eclipse = { RespawnCooldown = 7200 } },
			})
			Test.lessOrEqual(r.BySpecies.Eclipse.Spawns, 1, "two-hour cooldown")
			Test.eq(env.Defs.get("CTU-009").Spawn.RespawnCooldown, before, "definitions untouched")
		end)

		Test.it("progression: a fresh player starts at the starting balance and buys the first upgrade", function()
			local rates = { Blackwood = { Blob = 5, Shade = 5, Watcher = 2, Void = 2, Shard = 2, Mimic = 2 } }
			rates.HollowMines, rates.SiteZero = {}, {}
			local r = ProgressionSim.run(env, { Hours = 1, Seed = 1, Rates = rates, Label = "smoke" })
			local first = r.Checkpoints[1]
			Test.eq(first.Hours, 0.25)
			Test.truthy(#r.Purchases >= 1, "bought something within an hour")
			Test.eq(r.Purchases[1].Id, "ImprovedScanner")
		end)

		Test.it("the approved balance values are applied to the game", function()
			local income = env.EconomyConfig.Income
			Test.eq(income.Echo, 600)
			Test.eq(income.Colossus, 750)
			Test.eq(income.Eclipse, 1200)
			Test.eq(income.Unknown, 2000)
			Test.eq(env.EconomyConfig.DuplicateFactor, 0.5)
			Test.eq(env.Defs.get("CTU-009").Spawn.RespawnCooldown, 3600)
			Test.eq(env.Defs.get("CTU-010").Spawn.RespawnCooldown, 10800)
			Test.truthy(env.EconomyConfig.upgrade("QuantumScanner") ~= nil, "Quantum Scanner on sale")
			Test.truthy(env.AnomalyConfig.ActiveCooldown ~= nil, "active cooldowns on")
		end)
	end)
end
