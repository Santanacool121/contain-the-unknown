--!nonstrict
-- Anomaly spawning rules (server/Anomalies/AnomalySpawner): limits, cooldowns,
-- spawn-point validation and rarity weights.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions")
	local Spawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner")
	local Rng = rt:require(SERVER .. ".Util.Rng")
	local ZoneLayout = rt:require(SERVER .. ".World.ZoneLayout")

	local function points()
		local list = {}
		for _, p in ZoneLayout.SpawnPoints do
			table.insert(list, { Id = p.Id, Zone = "Blackwood", Position = p.Position, Tags = p.Tags })
		end
		return list
	end

	local function config(overrides)
		local c = {
			Zone = "Blackwood",
			MaxActive = 6,
			RarityWeights = { Common = 70, Uncommon = 22, Rare = 8 },
			PointCooldown = 30,
		}
		for k, v in overrides or {} do
			c[k] = v
		end
		return c
	end

	local function emptyState()
		return { ActiveByDef = {}, ActiveTotal = 0, OccupiedPoints = {}, PlayerPositions = {} }
	end

	-- Keeps spawning until Choose refuses, recording each spawn like AnomalyService does.
	-- Phase 7E: a check whose rarity roll lands on a tier with nothing eligible spawns
	-- nothing (fixed tier shares), so "refuses" means 60 refusals in a row.
	local function fill(spawner, state, now)
		local spawned, refusals = 0, 0
		for _ = 1, 1000 do
			local def, point = spawner:Choose(now, state)
			if def == nil then
				refusals += 1
				if refusals >= 60 then
					break
				end
				continue
			end
			refusals = 0
			Test.truthy(spawner:Validate(def.Id, point.Id, now, state), "choice passes validation")
			spawner:MarkSpawned(point.Id, now)
			state.ActiveByDef[def.Id] = (state.ActiveByDef[def.Id] or 0) + 1
			state.ActiveTotal += 1
			state.OccupiedPoints[point.Id] = true
			spawned += 1
		end
		return spawned
	end

	Test.describe("Anomaly spawner", function()
		Test.it("never exceeds the zone limit (no unlimited spawning)", function()
			local s = Spawner.new(config({ MaxActive = 4 }), Defs.List, points(), Rng.new(10))
			local state = emptyState()
			Test.eq(fill(s, state, 0), 4, "stops at MaxActive")
			Test.eq(s:Choose(0, state), nil, "refuses more")
		end)

		Test.it("respects each type's own limit", function()
			local s = Spawner.new(config({ MaxActive = 50 }), Defs.List, points(), Rng.new(11))
			local state = emptyState()
			fill(s, state, 0)
			for _, def in Defs.List do
				Test.lessOrEqual(state.ActiveByDef[def.Id] or 0, def.Spawn.MaxActive, def.Id .. " count")
			end
		end)

		Test.it("explains why a spawn is refused", function()
			local s = Spawner.new(config(), Defs.List, points(), Rng.new(12))
			local state = emptyState()
			Test.truthy(s:Validate("CTU-001", "BW01", 0, state), "valid spawn")
			local _, reason = s:Validate("CTU-003", "BW01", 0, state)
			Test.eq(reason, "spawn point tags do not match", "Void needs Ruins/Clearing")
			Test.eq(select(2, s:Validate("CTU-999", "BW01", 0, state)), "unknown anomaly")
			Test.eq(select(2, s:Validate("CTU-001", "NOPE", 0, state)), "unknown spawn point")
			state.OccupiedPoints.BW01 = true
			Test.eq(select(2, s:Validate("CTU-001", "BW01", 0, state)), "spawn point occupied")
		end)

		Test.it("keeps spawns hidden: never close to a player", function()
			local s = Spawner.new(config(), Defs.List, points(), Rng.new(13))
			local state = emptyState()
			local p = ZoneLayout.SpawnPoints[1].Position
			state.PlayerPositions = { p + Vector3.new(10, 0, 0) }
			Test.eq(select(2, s:Validate("CTU-001", ZoneLayout.SpawnPoints[1].Id, 0, state)), "player too close")
		end)

		Test.it("rests a spawn point after use and a type after removal", function()
			local s = Spawner.new(config({ PointCooldown = 30 }), Defs.List, points(), Rng.new(14))
			local state = emptyState()
			s:MarkSpawned("BW01", 0)
			Test.eq(select(2, s:Validate("CTU-001", "BW01", 10, state)), "spawn point on cooldown")
			Test.truthy(s:Validate("CTU-001", "BW01", 31, state), "point ready again")

			local blob = Defs.get("CTU-001")
			s:MarkRemoved("CTU-001", 100)
			Test.eq(
				select(2, s:Validate("CTU-001", "BW02", 100 + blob.Spawn.RespawnCooldown - 1, state)),
				"type on cooldown"
			)
			Test.truthy(s:Validate("CTU-001", "BW02", 100 + blob.Spawn.RespawnCooldown + 1, state), "type ready again")
		end)

		Test.it("follows rarity weights", function()
			-- Only Rare weighted: always the Void.
			local onlyRare = Spawner.new(config({ RarityWeights = { Rare = 1 } }), Defs.List, points(), Rng.new(15))
			local def = onlyRare:Choose(0, emptyState())
			Test.eq(def.Id, "CTU-003")

			-- Default weights over many independent choices: Common most, Rare least.
			local s = Spawner.new(config(), Defs.List, points(), Rng.new(16))
			local counts = { Common = 0, Uncommon = 0, Rare = 0 }
			for _ = 1, 2000 do
				local d = s:Choose(0, emptyState())
				counts[d.Rarity] += 1
			end
			Test.truthy(counts.Common > counts.Uncommon and counts.Uncommon > counts.Rare, "ordering")
			Test.truthy(math.abs(counts.Common / 2000 - 0.7) < 0.05, "Common about 70% (" .. counts.Common .. ")")
			Test.truthy(math.abs(counts.Rare / 2000 - 0.08) < 0.03, "Rare about 8% (" .. counts.Rare .. ")")
		end)

		Test.it("only uses spawn points of its own zone", function()
			local list = points()
			table.insert(
				list,
				{ Id = "OTHER", Zone = "Elsewhere", Position = Vector3.new(0, 0, -900), Tags = { "Forest" } }
			)
			local s = Spawner.new(config(), Defs.List, list, Rng.new(17))
			Test.eq(select(2, s:Validate("CTU-001", "OTHER", 0, emptyState())), "wrong zone")
		end)

		Test.it("rejects duplicate spawn point ids", function()
			Test.errors(function()
				Spawner.new(config(), Defs.List, { points()[1], points()[1] }, Rng.new(1))
			end)
		end)
	end)
end
