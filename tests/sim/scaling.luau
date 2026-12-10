--!nonstrict
-- Phase 7E: proposed Site Zero cooldowns with player-count scaling, 1-8 players.
-- From the repository root:  lune run tests/sim/scaling
-- Proposal: cooldown / min(4, 1 + 0.5 x (players in the zone - 1)); "cap 1" = no scaling.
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
local points = rt:require(SERVER .. ".World.SiteZeroBuilder").build(roblox.Instance.new("Folder")).SpawnPoints
local function scaled(players, cap)
	local f = math.min(cap, 1 + 0.5 * (players - 1))
	return { Eclipse = { RespawnCooldown = 3600 / f }, Unknown = { RespawnCooldown = 14400 / f } }
end
for _, n in { 1, 2, 4, 8 } do
	for _, cap in { 1, 4 } do
		local r = Rarity.average(
			env,
			{ Zone = "SiteZero", Points = points, Players = n, Hours = 40, Overrides = scaled(n, cap) },
			{ 1, 2, 3 }
		)
		print(
			string.format(
				"players %d cap %d: Eclipse zone every %.0f min, per player every %.1f h | Unknown zone every %.1f h, per player every %.1f h",
				n,
				cap,
				60 / r.Eclipse.SpawnsPerHour,
				1 / r.Eclipse.PerPlayerPerHour,
				1 / r.Unknown.SpawnsPerHour,
				1 / r.Unknown.PerPlayerPerHour
			)
		)
	end
end
