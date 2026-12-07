--!strict
-- Every anomaly type in the game, as data. The server reads these to spawn, move and
-- capture anomalies; clients read them to show names, rarity and danger on the scanner.
-- Everything here is visible to clients, so nothing secret belongs here.
--
-- Adding an anomaly: add a definition below, a behaviour module in
-- Server/Anomalies/Behaviors (named by `Behavior`) and a model builder in
-- Server/Anomalies/AnomalyModels (named by `Model.Builder`). Tests check that all
-- three exist and that every field is valid.

export type Rarity = "Common" | "Uncommon" | "Rare"
export type State = "Idle" | "Roaming" | "Alerted" | "Fleeing" | "Hostile" | "Stunned" | "Captured"

export type SpawnConditions = {
	Zones: { string }, -- exploration zones it can appear in
	SpawnTags: { string }, -- spawn points it may use (any tag matches)
	MaxActive: number, -- at most this many alive at once (per zone)
	RespawnCooldown: number, -- seconds before this type can spawn again after one is removed
	MinPlayerDistance: number, -- never spawn closer than this to a player (spawns stay hidden)
}

export type CaptureSpec = {
	ChannelTime: number, -- seconds the capture beam must be held
	MaxRange: number, -- studs from player to anomaly
	RequiresLineOfSight: boolean,
	RequiresObservation: boolean, -- the capturer must keep looking at it
	HoldsTarget: boolean, -- the beam stops the anomaly moving
	SpeedWhileCaptured: number, -- multiplier on MoveSpeed while being captured
	Difficulty: number, -- 1 (easy) to 5 (very hard); shown on the scanner
}

export type ContainmentRequirements = {
	-- Not used yet (containment is a later phase); recorded so designs stay in one place.
	ChamberType: string,
	Notes: string,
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
	ResearchValue: number, -- for the future research phase; not used yet
	Tuning: { [string]: number }, -- behaviour-specific numbers (see the behaviour module)
}

local rgb = Color3.fromRGB

local AnomalyDefinitions = {}

AnomalyDefinitions.Rarities = table.freeze({
	Common = { Order = 1, Color = rgb(170, 190, 170) },
	Uncommon = { Order = 2, Color = rgb(110, 190, 230) },
	Rare = { Order = 3, Color = rgb(190, 120, 255) },
})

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
			Zones = { "Blackwood" },
			SpawnTags = { "Forest", "Clearing", "Outpost" },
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
		Containment = { ChamberType = "Standard", Notes = "Sealed floor drains. Keep humidity high." },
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
			Zones = { "Blackwood" },
			SpawnTags = { "Forest", "Outpost" },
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
		Containment = { ChamberType = "Observed", Notes = "Requires constant camera coverage." },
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
		Containment = { ChamberType = "Shielded", Notes = "Electromagnetic shielding; no electronics inside." },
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
