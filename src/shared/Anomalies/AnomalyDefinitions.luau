--!strict
-- Every anomaly type in the game, as data. The server reads these to spawn, move and
-- capture anomalies; clients read them to show names, rarity and danger on the scanner.
-- Everything here is visible to clients, so nothing secret belongs here.
--
-- Adding an anomaly (Phase 7A: one definition plus two modules, no other code):
--   1. a definition below (ids are permanent: they are saved in player profiles,
--      so never rename or reuse one)
--   2. a behaviour module in Server/Anomalies/Behaviors (named by `Behavior`)
--   3. a model builder in Server/Anomalies/AnomalyModels (named by `Model.Builder`)
--   4. its numbers in the config tables keyed by Key: EconomyConfig.Income and
--      Experience.Capture, ContainmentConfig.Requirements and Damage.Amount
-- Tests check that all of these exist and that every field is valid.

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
export type State = "Idle" | "Roaming" | "Alerted" | "Fleeing" | "Hostile" | "Stunned" | "Captured"

export type SpawnConditions = {
	Zones: { string }, -- exploration zones it can appear in
	SpawnTags: { string }, -- spawn points it may use (any tag matches)
	MaxActive: number, -- at most this many alive at once (per zone)
	RespawnCooldown: number, -- seconds before this type can spawn again after one is removed
	MinPlayerDistance: number, -- never spawn closer than this to a player (spawns stay hidden)
	-- Optional extra rules on the spawn point (see AnomalySpawner). A point without
	-- the measured value fails a rule that needs it.
	Conditions: SpawnRules?,
}

export type SpawnRules = {
	MaxLight: number?, -- only at points at most this bright (0 dark - 1 lit)
	MinLight: number?, -- only at points at least this bright
	MinDepth: number?, -- only at points at least this far (studs) into the zone
}

export type CaptureSpec = {
	ChannelTime: number, -- seconds the capture beam must be held
	MaxRange: number, -- studs from player to anomaly
	RequiresLineOfSight: boolean,
	RequiresObservation: boolean, -- the capturer must keep looking at it
	HoldsTarget: boolean, -- the beam stops the anomaly moving
	SpeedWhileCaptured: number, -- multiplier on MoveSpeed while being captured
	Difficulty: number, -- 1 (easy) to 5 (very hard); shown on the scanner
	-- Scanner needed to capture it: 0 standard, 1 Improved, 2 Advanced (see
	-- Equipment.ScannerTiers). Scanning and discovering never need an upgrade.
	ScannerTier: number?,
	-- It hides its nature until a scanner holds on it (the Mimic, the Echo). It cannot
	-- be captured or discovered until revealed; see Tuning.Reveal*.
	RequiresReveal: boolean?,
	-- What the scanner calls it while concealed (default "????").
	ConcealedLabel: string?,
}

export type ContainmentRequirements = {
	ChamberType: string,
	Notes: string,
	-- Shown in the archive once discovered. The rules themselves (which device,
	-- how often, how fast it drains) are in Server/Containment/ContainmentConfig.
	Instructions: { string },
}

export type ModelSpec = {
	Builder: string, -- function name in Server/Anomalies/AnomalyModels
	HoverHeight: number, -- height of the model's root above the ground
	Color: Color3,
	Scale: number,
}

export type Definition = {
	Id: string, -- "CTU-001"
	Key: string, -- short code name, also the behaviour module name
	DisplayName: string,
	Description: string,
	Rarity: Rarity,
	DangerLevel: number, -- 1 to 5
	Behavior: string, -- module name in Server/Anomalies/Behaviors
	States: { State }, -- states this anomaly can be in
	MoveSpeed: number, -- studs per second at normal pace
	DetectionRange: number, -- studs at which it notices players
	ThinkInterval: number, -- seconds between AI decisions while players are near
	Spawn: SpawnConditions,
	Capture: CaptureSpec,
	Containment: ContainmentRequirements,
	Model: ModelSpec,
	ResearchValue: number, -- archive "research value" score (income is in EconomyConfig.Income)
	Tuning: { [string]: number }, -- behaviour-specific numbers (see the behaviour module)
}

local rgb = Color3.fromRGB

local AnomalyDefinitions = {}

-- Six rarity tiers. Spawn weights per tier are in Server/Anomalies/AnomalyConfig
-- (shared out among the eligible species of that tier).
AnomalyDefinitions.Rarities = table.freeze({
	Common = { Order = 1, Color = rgb(170, 190, 170), Label = "COMMON" },
	Uncommon = { Order = 2, Color = rgb(110, 190, 230), Label = "UNCOMMON" },
	Rare = { Order = 3, Color = rgb(190, 120, 255), Label = "RARE" },
	Epic = { Order = 4, Color = rgb(255, 150, 60), Label = "EPIC" },
	Legendary = { Order = 5, Color = rgb(255, 214, 80), Label = "LEGENDARY" },
	Mythic = { Order = 6, Color = rgb(255, 80, 110), Label = "MYTHIC" },
})

-- Rarity names in tier order (Common first).
AnomalyDefinitions.RarityOrder = table.freeze({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" })

AnomalyDefinitions.DangerLabels = table.freeze({ "MINIMAL", "LOW", "MODERATE", "HIGH", "EXTREME" })

local list: { Definition } = {
	{
		Id = "CTU-001",
		Key = "Blob",
		DisplayName = "The Blob",
		Description = "Glowing gelatinous mass. Timid; flees from people. Leaves residue.",
		Rarity = "Common",
		DangerLevel = 2,
		Behavior = "Blob",
		States = { "Idle", "Roaming", "Alerted", "Fleeing", "Stunned", "Captured" },
		MoveSpeed = 9,
		DetectionRange = 28,
		ThinkInterval = 0.3,
		Spawn = {
			Zones = { "Blackwood", "HollowMines" },
			SpawnTags = { "Forest", "Clearing", "Outpost", "Tunnel" },
			MaxActive = 4,
			RespawnCooldown = 20,
			MinPlayerDistance = 40,
		},
		Capture = {
			ChannelTime = 3,
			MaxRange = 20,
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = true,
			SpeedWhileCaptured = 0,
			Difficulty = 1,
		},
		Containment = {
			ChamberType = "Standard",
			Notes = "Sealed floor drains. Keep humidity high.",
			Instructions = {
				"Feed through the FEEDING HATCH when it becomes hungry.",
				"Stability drains while it is hungry.",
			},
		},
		Model = { Builder = "Blob", HoverHeight = 2, Color = rgb(90, 255, 60), Scale = 1 },
		ResearchValue = 10,
		Tuning = {
			FleeDistance = 26, -- studs it runs per flee decision
			FleeSpeedMultiplier = 1.6,
			CalmDistance = 46, -- stops fleeing when every player is this far
			AlertTime = 0.6, -- startle before fleeing
			RoamRadius = 36, -- around its spawn point
			IdleChance = 0.35,
		},
	},
	{
		Id = "CTU-002",
		Key = "Watcher",
		DisplayName = "The Watcher",
		Description = "Gaunt shrouded figure with a lens for a face. Cannot move while watched.",
		Rarity = "Uncommon",
		DangerLevel = 3,
		Behavior = "Watcher",
		States = { "Idle", "Roaming", "Alerted", "Hostile", "Stunned", "Captured" },
		MoveSpeed = 7,
		DetectionRange = 70,
		ThinkInterval = 0.2,
		Spawn = {
			Zones = { "Blackwood", "HollowMines" },
			SpawnTags = { "Forest", "Outpost", "Machinery", "Research" },
			MaxActive = 1,
			RespawnCooldown = 45,
			MinPlayerDistance = 60,
		},
		Capture = {
			ChannelTime = 5,
			MaxRange = 16,
			RequiresLineOfSight = true,
			RequiresObservation = true,
			HoldsTarget = false,
			SpeedWhileCaptured = 1,
			Difficulty = 3,
		},
		Containment = {
			ChamberType = "Observed",
			Notes = "Requires constant camera coverage.",
			Instructions = {
				"Restore the cameras at the SURVEILLANCE PANEL when they fail.",
				"Unobserved, it hunts. Never turn your back on an escaped Watcher.",
			},
		},
		Model = { Builder = "Watcher", HoverHeight = 4.6, Color = rgb(150, 148, 140), Scale = 1 },
		ResearchValue = 35,
		Tuning = {
			StalkSpeed = 20, -- speed while unobserved and hunting
			ReachDistance = 4.5, -- reaching a player disrupts their scanner
			DisruptDuration = 2.5,
			RelocateDistance = 60, -- after reaching someone it vanishes this far away
			ObserveRange = 70, -- how far a player's gaze freezes it
			ObserveAngle = 38, -- degrees from the player's look direction
			RoamRadius = 40,
		},
	},
	{
		Id = "CTU-003",
		Key = "Void",
		DisplayName = "The Void",
		Description = "Floating sphere of absolute dark wrapped in violet discharge. Erratic.",
		Rarity = "Rare",
		DangerLevel = 4,
		Behavior = "Void",
		States = { "Idle", "Roaming", "Alerted", "Hostile", "Stunned", "Captured" },
		MoveSpeed = 12,
		DetectionRange = 45,
		ThinkInterval = 0.25,
		Spawn = {
			Zones = { "Blackwood" },
			SpawnTags = { "Ruins", "Clearing" },
			MaxActive = 1,
			RespawnCooldown = 90,
			MinPlayerDistance = 60,
		},
		Capture = {
			ChannelTime = 6,
			MaxRange = 18,
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = false,
			SpeedWhileCaptured = 0.45,
			Difficulty = 4,
		},
		Containment = {
			ChamberType = "Shielded",
			Notes = "Electromagnetic shielding; no electronics inside.",
			Instructions = {
				"Stabilise power at the STABILIZER TERMINAL when it fluctuates.",
				"Its pulses knock out nearby scanners and chamber equipment.",
			},
		},
		Model = { Builder = "Void", HoverHeight = 5, Color = rgb(150, 70, 255), Scale = 1 },
		ResearchValue = 80,
		Tuning = {
			JitterMin = 0.8, -- seconds between erratic course changes
			JitterMax = 2.2,
			JitterRadius = 16,
			PulseIntervalMin = 9, -- seconds between disruption pulses while hostile
			PulseIntervalMax = 14,
			PulseRadius = 26,
			DisruptDuration = 3,
			AlertTime = 0.8,
			RoamRadius = 45,
			CalmDistance = 70,
		},
	},
	{
		Id = "CTU-004",
		Key = "Shade",
		DisplayName = "The Shade",
		Description = "A thin figure of drifting smoke with two pale eyes. Lives in the dark and recoils from strong light.",
		Rarity = "Uncommon",
		DangerLevel = 2,
		Behavior = "Shade",
		States = { "Idle", "Roaming", "Alerted", "Fleeing", "Stunned", "Captured" },
		MoveSpeed = 8,
		DetectionRange = 40,
		ThinkInterval = 0.25,
		Spawn = {
			Zones = { "Blackwood", "HollowMines" },
			SpawnTags = { "Forest", "Tunnel" },
			MaxActive = 2,
			RespawnCooldown = 40,
			MinPlayerDistance = 50,
			Conditions = { MaxLight = 0.3 }, -- only in the dark parts of the forest
		},
		Capture = {
			ChannelTime = 4,
			MaxRange = 18,
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = false,
			SpeedWhileCaptured = 0.35,
			Difficulty = 2,
			ScannerTier = 0,
		},
		Containment = {
			ChamberType = "Lit",
			Notes = "Keep the cell lighting working at all times.",
			Instructions = {
				"Repair the cell lights at the LIGHTING PANEL when they fail.",
				"While the lights are out it grows restless and stability drains.",
				"Point your scanner light at it to drive it back.",
			},
		},
		Model = { Builder = "Shade", HoverHeight = 3.6, Color = rgb(20, 22, 30), Scale = 1 },
		ResearchValue = 25,
		Tuning = {
			ObserveRange = 34, -- a scanner light this close and aimed at it counts as "lit"
			ObserveAngle = 22,
			LightAvoidRadius = 26, -- it never roams this close to a lamp in the zone
			RetreatDistance = 30, -- studs it backs off when lit
			RetreatSpeedMultiplier = 2.1,
			LingerDistance = 14, -- unlit, it creeps up to this distance from a player
			CreepSpeedMultiplier = 0.55,
			RoamRadius = 40,
			IdleChance = 0.3,
			AlertTime = 0.5,
		},
	},
	{
		Id = "CTU-005",
		Key = "Shard",
		DisplayName = "The Shard",
		Description = "Hunched creature of red crystal plates. Grows new crystals wherever it rests and fires splinters when threatened.",
		Rarity = "Rare",
		DangerLevel = 4,
		Behavior = "Shard",
		States = { "Idle", "Roaming", "Alerted", "Hostile", "Stunned", "Captured" },
		MoveSpeed = 6,
		DetectionRange = 32,
		ThinkInterval = 0.3,
		Spawn = {
			Zones = { "Blackwood", "HollowMines" },
			SpawnTags = { "Ruins", "Clearing", "Crystal", "Cavern" },
			MaxActive = 1,
			RespawnCooldown = 120,
			MinPlayerDistance = 60,
			Conditions = { MinDepth = 250 }, -- deep in the zone only
		},
		Capture = {
			ChannelTime = 7,
			MaxRange = 16,
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = true,
			SpeedWhileCaptured = 0,
			Difficulty = 4,
			ScannerTier = 1, -- needs the Improved Scanner
		},
		Containment = {
			ChamberType = "Reinforced",
			Notes = "Crystal growth must be cut back before it cracks the cell.",
			Instructions = {
				"It grows crystals on the chamber floor every few minutes.",
				"Remove every growth (hold E on each) to keep it stable.",
				"Removed crystal is waste: it has no value and is never collected.",
			},
		},
		Model = { Builder = "Shard", HoverHeight = 3, Color = rgb(230, 60, 40), Scale = 1 },
		ResearchValue = 60,
		Tuning = {
			GrowInterval = 18, -- seconds between crystal growths in the wild
			MaxGrowths = 3, -- growths alive per Shard at once
			GrowthLifetime = 45, -- seconds before a wild growth crumbles
			PulseIntervalMin = 7, -- splinter bursts while threatened
			PulseIntervalMax = 11,
			PulseRadius = 18,
			DisruptDuration = 2,
			AlertTime = 1.2,
			RoamRadius = 24,
			IdleChance = 0.5,
			CalmDistance = 50,
		},
	},
	{
		Id = "CTU-006",
		Key = "Mimic",
		DisplayName = "The Mimic",
		Description = "Looks like ordinary research staff until scanned. Small mistakes give it away: a head turned too far, arms a little too long, eyes that catch the light.",
		Rarity = "Rare",
		DangerLevel = 3,
		Behavior = "Mimic",
		States = { "Idle", "Roaming", "Alerted", "Fleeing", "Hostile", "Stunned", "Captured" },
		MoveSpeed = 7,
		DetectionRange = 30,
		ThinkInterval = 0.25,
		Spawn = {
			Zones = { "Blackwood" },
			SpawnTags = { "Outpost" },
			MaxActive = 1,
			RespawnCooldown = 150,
			MinPlayerDistance = 55,
			Conditions = { MinLight = 0.6 }, -- near the lit outposts, pretending to work
		},
		Capture = {
			ChannelTime = 6,
			MaxRange = 18,
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = false,
			SpeedWhileCaptured = 0.4,
			Difficulty = 4,
			ScannerTier = 1, -- needs the Improved Scanner
			RequiresReveal = true,
		},
		Containment = {
			ChamberType = "Verified",
			Notes = "Confirm what is in the cell on a schedule. It will try to look like someone else.",
			Instructions = {
				"When the cell shows a person, verify identity at the IDENTITY SCANNER.",
				"An unverified Mimic loses stability quickly.",
				"Scan suspicious staff in the zone for a few seconds to reveal a Mimic.",
			},
		},
		Model = { Builder = "Mimic", HoverHeight = 3, Color = rgb(225, 225, 220), Scale = 1 },
		ResearchValue = 90,
		Tuning = {
			ObserveRange = 30, -- a scanner aimed this close counts towards revealing it
			ObserveAngle = 14,
			RevealTime = 2.5, -- seconds of continuous scanning to reveal it
			RevealedFor = 75, -- seconds it stays revealed when nobody is near
			FleeDistance = 30,
			FleeSpeedMultiplier = 2.2,
			BlinkInterval = 9, -- revealed: teleports a short way this often while unobserved
			BlinkDistance = 18,
			WanderRadius = 22, -- disguised: walks between nearby spots like a worker
			IdleChance = 0.55,
			CalmDistance = 60,
		},
	},
	{
		Id = "CTU-007",
		Key = "Echo",
		DisplayName = "The Echo",
		Description = "A floating spectral figure that throws its voice. It projects false copies of itself onto scanners and calls from places it is not. Only one signal is real.",
		Rarity = "Epic",
		DangerLevel = 3,
		Behavior = "Echo",
		States = { "Idle", "Roaming", "Alerted", "Fleeing", "Stunned", "Captured" },
		MoveSpeed = 8,
		DetectionRange = 40,
		ThinkInterval = 0.3,
		Spawn = {
			Zones = { "HollowMines" },
			SpawnTags = { "Cavern", "Crystal" },
			MaxActive = 1,
			RespawnCooldown = 240,
			MinPlayerDistance = 60,
		},
		Capture = {
			ChannelTime = 7,
			MaxRange = 20,
			RequiresLineOfSight = true,
			RequiresObservation = true,
			HoldsTarget = false,
			SpeedWhileCaptured = 0.35,
			Difficulty = 5,
			ScannerTier = 2, -- needs the Advanced Scanner
			RequiresReveal = true,
			ConcealedLabel = "UNVERIFIED SIGNAL",
		},
		Containment = {
			ChamberType = "Dampened",
			Notes = "Sound-dampened cell. It grows restless as the suppression field drifts out of tune.",
			Instructions = {
				"Keep the SOUND SUPPRESSOR calibrated: recalibrate it when the cell asks.",
				"An Echo in a noisy cell loses stability fast.",
				"In the field, hold the scanner on each signal: false ones dissolve, the real one is revealed.",
			},
		},
		Model = { Builder = "Echo", HoverHeight = 4, Color = rgb(120, 200, 255), Scale = 1 },
		ResearchValue = 140,
		Tuning = {
			ObserveRange = 34, -- a scanner aimed this close counts towards verifying a signal
			ObserveAngle = 14,
			RevealTime = 2, -- seconds of scanning to verify one signal (real or false)
			MaxDecoys = 2, -- false signals alive at once
			DecoyInterval = 7, -- seconds between projecting false signals / throwing its voice
			DecoyDistance = 30, -- false signals appear this far away (studs)
			DecoyLifetime = 40, -- an unverified false signal fades after this long
			RevealedFor = 60, -- revealed and left alone this long, it hides again
			WanderRadius = 26,
			IdleChance = 0.35,
			DriftSpeed = 0.7, -- times MoveSpeed while concealed
			FleeDistance = 26,
			FleeSpeedMultiplier = 1.6,
			CalmDistance = 55,
		},
	},
	{
		Id = "CTU-008",
		Key = "Colossus",
		DisplayName = "The Colossus",
		Description = "A hulking creature of layered mine rock, held together by seams of molten light. Slow and patient, it raises both arms before it brings them down on the ground.",
		Rarity = "Epic",
		DangerLevel = 5,
		Behavior = "Colossus",
		States = { "Idle", "Roaming", "Alerted", "Hostile", "Stunned", "Captured" },
		MoveSpeed = 4.5,
		DetectionRange = 34,
		ThinkInterval = 0.25,
		Spawn = {
			Zones = { "HollowMines" },
			SpawnTags = { "Cavern" },
			MaxActive = 1,
			RespawnCooldown = 300,
			MinPlayerDistance = 60,
		},
		Capture = {
			ChannelTime = 9,
			MaxRange = 24, -- longer than its slam: capture from outside the ring
			RequiresLineOfSight = true,
			RequiresObservation = false,
			HoldsTarget = true, -- the beam roots it, but it can still slam
			SpeedWhileCaptured = 0,
			Difficulty = 5,
			ScannerTier = 2, -- needs the Advanced Scanner
		},
		Containment = {
			ChamberType = "Reinforced",
			Notes = "Only a reinforced cell holds it. Its weight works the cell apart over time.",
			Instructions = {
				"Storage needs the REINFORCED CONTAINMENT facility upgrade.",
				"When the cell reports stress, run an integrity check at the INTEGRITY PANEL by the cell.",
				"The check marks the cracks: repair every one (hold E on each).",
				"In the field: it raises its arms before every ground slam. Step out of the glowing ring.",
			},
		},
		Model = { Builder = "Colossus", HoverHeight = 4.6, Color = rgb(255, 120, 40), Scale = 1 },
		ResearchValue = 160,
		Tuning = {
			SlamTrigger = 13, -- a player this close makes it wind up a slam
			SlamRadius = 15, -- everyone inside the ring when it lands is hit
			WindupTime = 1.8, -- arms raised, ring glowing: time to step out (studs: 16/s walk)
			SlamCooldown = 4.5, -- seconds between slams
			DisruptDuration = 3, -- the shock knocks out scanners in the ring
			BreachCooldown = 3.5, -- escaped: slams more often...
			BreachRadius = 17, -- ...and wider, shaking the facility's equipment
			ChaseSpeed = 1, -- times MoveSpeed while closing in (slower than any player)
			AlertTime = 1.2,
			RoamRadius = 22,
			IdleChance = 0.6,
			CalmDistance = 48,
		},
	},
}

local byId: { [string]: Definition } = {}
for _, def in list do
	assert(byId[def.Id] == nil, `duplicate anomaly id {def.Id}`)
	byId[def.Id] = def
end

AnomalyDefinitions.List = list
AnomalyDefinitions.ById = byId

function AnomalyDefinitions.get(id: string): Definition?
	return byId[id]
end

function AnomalyDefinitions.dangerLabel(level: number): string
	return AnomalyDefinitions.DangerLabels[math.clamp(math.floor(level), 1, #AnomalyDefinitions.DangerLabels)]
end

return AnomalyDefinitions
