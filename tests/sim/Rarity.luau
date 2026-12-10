--!nonstrict
-- Phase 7E balance tool: natural spawn and encounter frequency per zone.
--
-- Runs the real AnomalySpawner with the real spawn points of a built zone and an
-- agent model of the players around it:
--   * each player walks (10 studs/s) from spawn point to spawn point at random
--   * an anomaly within SeenRange of a player counts as encountered by that player
--   * a free player who meets an anomaly may capture it (CaptureChance by rarity):
--     busy for the walk-in, the channel (Advanced Scanner, x0.7) and a short pause,
--     then the anomaly is removed (starting its species' RespawnCooldown)
--   * an anomaly with no player within ActivationRange is dormant; dormant for
--     IdleDespawnAfter it is removed (as AnomalyService does)
-- Spawn checks every SpawnInterval, exactly as the server.
--
-- `overrides` change spawn rules per species Key without touching the game data:
--   { Eclipse = { RespawnCooldown = 3600, Chance = 0.5 } }  (Chance goes into Conditions)

local Rarity = {}

Rarity.SeenRange = 50
Rarity.WalkSpeed = 10
Rarity.CaptureOverhead = 8
Rarity.CaptureChance = { Common = 0.3, Uncommon = 0.5, Rare = 1, Epic = 1, Legendary = 1, Mythic = 1 }

-- Definitions living in `zone`, with `overrides` applied to copies.
function Rarity.residents(Defs, zone, overrides)
	local out = {}
	for _, d in Defs.List do
		if table.find(d.Spawn.Zones, zone) then
			local o = overrides and overrides[d.Key]
			if o then
				local def = table.clone(d)
				local spawn = table.clone(d.Spawn)
				local conditions = table.clone(d.Spawn.Conditions or {})
				for k, v in o do
					if k == "Chance" or k == "MinDepth" or k == "MinZonePlayers" then
						conditions[k] = v
					else
						spawn[k] = v
					end
				end
				spawn.Conditions = conditions
				def.Spawn = spawn
				d = def
			end
			table.insert(out, d)
		end
	end
	return out
end

-- opts: { Zone, Points, Players, Hours, Seed, Overrides, RarityWeights? }
-- Returns { Hours, PlayerHours, BySpecies = { [Key] = { Spawns, Seen, PerPlayerSeen, Captures, Rarity } } }
function Rarity.run(env, opts)
	local Defs, AnomalySpawner, AnomalyConfig, Rng = env.Defs, env.AnomalySpawner, env.AnomalyConfig, env.Rng
	local zone, points = opts.Zone, opts.Points
	local defs = Rarity.residents(Defs, zone, opts.Overrides)
	local rng = Rng.new(opts.Seed)
	local spawner = AnomalySpawner.new({
		Zone = zone,
		MaxActive = AnomalyConfig.ZoneMaxActive[zone] or AnomalyConfig.MaxActive,
		RarityWeights = opts.RarityWeights or AnomalyConfig.RarityWeights,
		PointCooldown = AnomalyConfig.PointCooldown,
		-- Phase 7E active cooldowns (opts.ActiveCooldown = false turns them off). The
		-- simulated players keep walking, so every one of them is eligible.
		ActiveCooldown = if opts.ActiveCooldown == false
			then nil
			else opts.ActiveCooldown or AnomalyConfig.ActiveCooldown,
	}, defs, points, Rng.new(opts.Seed + 7919))
	local defById = {}
	for _, d in defs do
		defById[d.Id] = d
	end

	-- Players start at the entrance (the shallowest point).
	local entrance = points[1]
	for _, p in points do
		if (p.Depth or 0) < (entrance.Depth or 0) then
			entrance = p
		end
	end
	local players = {}
	for i = 1, opts.Players do
		players[i] = { Pos = entrance.Position, Target = rng:pick(points).Position, BusyUntil = 0 }
	end

	local stats = {}
	for _, d in defs do
		stats[d.Key] = { Spawns = 0, Seen = 0, PerPlayerSeen = 0, Captures = 0, Rarity = d.Rarity }
	end
	local alive = {}
	local function remove(index, t, captured)
		local a = alive[index]
		spawner:MarkRemoved(a.Def.Id, t)
		if captured then
			stats[a.Def.Key].Captures += 1
		end
		table.remove(alive, index)
	end

	local seconds = math.floor(opts.Hours * 3600)
	local interval = AnomalyConfig.SpawnInterval
	for t = 1, seconds do
		-- Players walk.
		for _, pl in players do
			if t >= pl.BusyUntil then
				local delta = pl.Target - pl.Pos
				local dist = delta.Magnitude
				if dist <= Rarity.WalkSpeed then
					pl.Pos = pl.Target
					pl.Target = rng:pick(points).Position
				else
					pl.Pos += delta.Unit * Rarity.WalkSpeed
				end
			end
		end
		-- Anomalies: seen, captured or dormant.
		for i = #alive, 1, -1 do
			local a = alive[i]
			if a.CapturedAt then
				if t >= a.CapturedAt then
					remove(i, t, true)
				end
				continue
			end
			local awake = false
			for k, pl in players do
				local d = (pl.Pos - a.Pos).Magnitude
				if d <= AnomalyConfig.ActivationRange then
					awake = true
				end
				if d <= Rarity.SeenRange and not a.SeenBy[k] then
					a.SeenBy[k] = true
					local s = stats[a.Def.Key]
					s.PerPlayerSeen += 1
					if not a.Seen then
						a.Seen = true
						s.Seen += 1
					end
					local chances = opts.CaptureChance or Rarity.CaptureChance
					if t >= pl.BusyUntil and not a.CapturedAt and rng:chance(chances[a.Def.Rarity] or 1) then
						local busy = d / Rarity.WalkSpeed + a.Def.Capture.ChannelTime * 0.7 + Rarity.CaptureOverhead
						pl.BusyUntil = t + busy
						a.CapturedAt = t + busy
					end
				end
			end
			if awake then
				a.DormantSince = nil
			elseif a.DormantSince == nil then
				a.DormantSince = t
			elseif t - a.DormantSince >= AnomalyConfig.IdleDespawnAfter then
				remove(i, t, false)
			end
		end
		-- Spawn check.
		if t % interval == 0 then
			local byDef, occupied, positions = {}, {}, {}
			for _, a in alive do
				byDef[a.Def.Id] = (byDef[a.Def.Id] or 0) + 1
				occupied[a.Point] = true
			end
			for _, pl in players do
				table.insert(positions, pl.Pos)
			end
			local state = {
				ActiveByDef = byDef,
				ActiveTotal = #alive,
				OccupiedPoints = occupied,
				PlayerPositions = positions,
				ZonePlayers = #players,
				EligiblePlayers = #players,
			}
			local d, point = spawner:Choose(t, state)
			if d then
				spawner:MarkSpawned(point.Id, t)
				table.insert(alive, { Def = defById[d.Id], Point = point.Id, Pos = point.Position, SeenBy = {} })
				stats[d.Key].Spawns += 1
			end
		end
	end
	return { Hours = opts.Hours, PlayerHours = opts.Hours * opts.Players, BySpecies = stats }
end

-- Averages several seeds. Returns per-species rates per hour of zone time and,
-- for encounters, per player-hour.
function Rarity.average(env, opts, seeds)
	local total = {}
	for _, seed in seeds do
		local o = table.clone(opts)
		o.Seed = seed
		local r = Rarity.run(env, o)
		for key, s in r.BySpecies do
			local t = total[key] or { Spawns = 0, Seen = 0, PerPlayerSeen = 0, Captures = 0, Rarity = s.Rarity }
			t.Spawns += s.Spawns
			t.Seen += s.Seen
			t.PerPlayerSeen += s.PerPlayerSeen
			t.Captures += s.Captures
			total[key] = t
		end
	end
	local hours = opts.Hours * #seeds
	local out = {}
	for key, t in total do
		out[key] = {
			Rarity = t.Rarity,
			SpawnsPerHour = t.Spawns / hours,
			SeenPerHour = t.Seen / hours,
			-- How often one player meets this species (per hour that player spends in the zone).
			PerPlayerPerHour = t.PerPlayerSeen / (hours * opts.Players),
			CapturesPerHour = t.Captures / hours,
		}
	end
	return out
end

return Rarity
