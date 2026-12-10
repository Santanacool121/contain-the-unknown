--!nonstrict
-- Phase 7E: Legendary and Mythic encounter intervals in Site Zero with the live
-- active-cooldown rules (AnomalyConfig.ActiveCooldown), 1-8 players.
-- From the repository root:  lune run tests/sim/scaling [hours]
-- Targets (approved brief): Legendary every 45-120 eligible minutes and Mythic every
-- 3-6 eligible hours, for each player.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Runtime = require("../harness/Runtime")
local Rarity = require("./Rarity")
local SERVER = "ServerScriptService.Server"
Runtime.buildPlace()
local rt = Runtime.new()
local env = {
	Defs = rt:require("ReplicatedStorage.Shared.Anomalies.AnomalyDefinitions"),
	AnomalySpawner = rt:require(SERVER .. ".Anomalies.AnomalySpawner"),
	AnomalyConfig = rt:require(SERVER .. ".Anomalies.AnomalyConfig"),
	Rng = rt:require(SERVER .. ".Util.Rng"),
}
local hours = tonumber(process.args[1]) or 40
local points = rt:require(SERVER .. ".World.SiteZeroBuilder").build(roblox.Instance.new("Folder")).SpawnPoints
print(
	"| Players | Eclipse spawns: zone every | Eclipse: each player every | Unknown spawns: zone every | Unknown: each player every |"
)
print("| --- | --- | --- | --- | --- |")
for _, n in { 1, 2, 4, 8 } do
	local r = Rarity.average(env, { Zone = "SiteZero", Points = points, Players = n, Hours = hours }, { 1, 2, 3 })
	print(
		string.format(
			"| %d | %.0f min | %.0f min | %.1f h | %.1f h |",
			n,
			60 / r.Eclipse.SpawnsPerHour,
			60 / r.Eclipse.PerPlayerPerHour,
			1 / r.Unknown.SpawnsPerHour,
			1 / r.Unknown.PerPlayerPerHour
		)
	)
end
