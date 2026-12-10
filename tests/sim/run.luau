--!nonstrict
-- Phase 7E balance simulations. From the repository root:
--   lune run tests/sim/run rarity        spawn and encounter rates, 1 and 8 players
--   lune run tests/sim/run progression   fresh-player progression to 25 hours
--   lune run tests/sim/run all
-- Read-only: uses the game's real modules and data, changes nothing. Proposed
-- values are evaluated through overrides (tests/sim/Proposal.luau).

local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Runtime = require("../harness/Runtime")
local Rarity = require("./Rarity")
local ProgressionSim = require("./Progression")
local Proposal = require("./Proposal")

local what = process.args[1] or "all"
local SERVER = "ServerScriptService.Server"

print("Building place with Rojo...")
Runtime.buildPlace()
local rt = Runtime.new()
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
	Rng = rt:require(SERVER .. ".Util.Rng"),
}

local function zonePoints()
	local Folder = function()
		return roblox.Instance.new("Folder")
	end
	return {
		Blackwood = rt:require(SERVER .. ".World.ZoneBuilder").build(Folder()).SpawnPoints,
		HollowMines = rt:require(SERVER .. ".World.MineBuilder").build(Folder()).SpawnPoints,
		SiteZero = rt:require(SERVER .. ".World.SiteZeroBuilder").build(Folder()).SpawnPoints,
	}
end

local ORDER = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
local function rank(r)
	return table.find(ORDER, r) or 99
end

local function rarityTable(title, results)
	print(`\n### {title}`)
	print("| Species | Rarity | Spawns / zone hour | Meetings / player hour | One meeting every |")
	print("| --- | --- | --- | --- | --- |")
	local keys = {}
	for key in results do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local ra, rb = rank(results[a].Rarity), rank(results[b].Rarity)
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	for _, key in keys do
		local r = results[key]
		local every = if r.PerPlayerPerHour > 0 then 60 / r.PerPlayerPerHour else math.huge
		local everyText = if every == math.huge
			then "never"
			elseif every >= 60 then string.format("%.1f h", every / 60)
			else string.format("%.0f min", every)
		print(
			string.format(
				"| %s | %s | %.2f | %.2f | %s |",
				key,
				r.Rarity,
				r.SpawnsPerHour,
				r.PerPlayerPerHour,
				everyText
			)
		)
	end
	return results
end

local function rarity()
	local points = zonePoints()
	local seeds = { 11, 22, 33 }
	local out = {}
	for _, zone in { "Blackwood", "HollowMines", "SiteZero" } do
		for _, players in { 1, 8 } do
			local hours = if players == 1 then 10 else 4
			local opts = { Zone = zone, Points = points[zone], Players = players, Hours = hours }
			out[`{zone}:{players}:current`] =
				rarityTable(`{zone}, {players} player(s), current rules`, Rarity.average(env, opts, seeds))
			if Proposal.SpawnOverrides[zone] then
				opts.Overrides = Proposal.SpawnOverrides[zone]
				out[`{zone}:{players}:proposed`] =
					rarityTable(`{zone}, {players} player(s), proposed rules`, Rarity.average(env, opts, seeds))
			end
		end
	end
	-- Sensitivity: players who capture everything they meet (no skipped Commons).
	local all = { Common = 1, Uncommon = 1, Rare = 1, Epic = 1, Legendary = 1, Mythic = 1 }
	out["Blackwood:1:captureAll"] = rarityTable(
		"Blackwood, 1 player, current rules, every anomaly captured",
		Rarity.average(
			env,
			{ Zone = "Blackwood", Points = points.Blackwood, Players = 1, Hours = 10, CaptureChance = all },
			seeds
		)
	)
	return out
end

if what == "rarity" or what == "all" then
	rarity()
end
if what == "progression" or what == "all" then
	local points = zonePoints()
	ProgressionSim.report(env, points, Rarity, Proposal)
end
