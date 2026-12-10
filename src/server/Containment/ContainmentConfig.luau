--!strict
-- Tuning for containment chambers, stability, breaches, emergency recapture and
-- anomaly damage. Server only. Every number the containment rules use is here so
-- balancing never needs a code change. Documented in docs/ARCHITECTURE.md.
--
-- Timing at the defaults (worked example for the Blob):
--   fed -> hungry after 4-6 min -> stability drains 0.2/s -> Warning after ~2 min,
--   Critical after ~4 min, Breach after ~6.7 min of ignoring it. A player out in
--   the exploration zone drains at half speed and can never breach (see Away*).

local ContainmentConfig = {
	-- Seconds between containment updates (stability, needs, dashboard attributes).
	TickInterval = 1,

	-- Stability is 0-100. A chamber's status is the first band whose Min it reaches.
	MaxStability = 100,
	Thresholds = table.freeze({
		{ Status = "Secure", Min = 76 },
		{ Status = "Stable", Min = 51 },
		{ Status = "Warning", Min = 26 },
		{ Status = "Critical", Min = 1 },
		{ Status = "Breach", Min = 0 },
	}),
	-- A contained anomaly can be taken back out only at this stability or above.
	RetrieveMinStability = 51,
	-- Stability a newly stored anomaly starts at.
	InitialStability = 100,
	-- Stability a chamber is restored to after an emergency recapture.
	RecapturedStability = 70,

	-- Recovery while no maintenance is needed (per second), up to MaxStability.
	RecoverPerSecond = 0.5,

	-- Fairness (no unavoidable breaches):
	--   * the owner counts as "home" inside their facility plot (plus HomeMargin)
	--   * away from home, drain is multiplied by AwayDecayMultiplier and stability
	--     cannot fall below AwayFloor (Critical, never Breach)
	--   * after coming home, the owner gets ReturnGrace seconds before a breach can happen
	--   * a breach also needs the chamber to have been Critical for MinCriticalTime
	HomeMargin = 10,
	AwayDecayMultiplier = 0.5,
	AwayFloor = 1,
	ReturnGrace = 60,
	MinCriticalTime = 60,

	-- Distance (studs) from a chamber device within which a player may use it.
	-- ProximityPrompt range is a little shorter, so this only rejects cheats and lag.
	InteractRange = 14,

	-- Per-anomaly maintenance. Key = AnomalyDefinitions Key.
	--   Need: what it needs; Device: the chamber device that provides it
	--   (FeedingHatch / SurveillancePanel / StabilizerTerminal / LightingPanel /
	--   IdentityScanner / SoundSuppressor, or CrystalGrowth: every growth on the floor
	--   must be removed, or StructuralCrack: every crack marked by the CheckDevice
	--   must be repaired)
	--   IntervalMin/Max: seconds after it was last fixed until it is needed again
	--   DecayPerSecond: drain while the need is not met
	--   RestoreBonus: stability added immediately when fixed
	--   HoldDuration: seconds the prompt must be held
	Requirements = table.freeze({
		Blob = table.freeze({
			Need = "Feeding",
			Device = "FeedingHatch",
			Label = "Feed",
			IntervalMin = 240,
			IntervalMax = 360,
			DecayPerSecond = 0.2,
			RestoreBonus = 15,
			HoldDuration = 1.5,
		}),
		Watcher = table.freeze({
			Need = "Surveillance",
			Device = "SurveillancePanel",
			Label = "Restore cameras",
			IntervalMin = 200,
			IntervalMax = 320,
			DecayPerSecond = 0.25,
			RestoreBonus = 15,
			HoldDuration = 2.5,
		}),
		Void = table.freeze({
			Need = "Power",
			Device = "StabilizerTerminal",
			Label = "Stabilize power",
			IntervalMin = 160,
			IntervalMax = 260,
			DecayPerSecond = 0.3,
			RestoreBonus = 15,
			HoldDuration = 3,
		}),
		-- Shade: the cell lights fail; repair them before it grows restless.
		Shade = table.freeze({
			Need = "Lighting",
			Device = "LightingPanel",
			Label = "Repair lighting",
			IntervalMin = 220,
			IntervalMax = 330,
			DecayPerSecond = 0.22,
			RestoreBonus = 15,
			HoldDuration = 2,
		}),
		-- Shard: crystals grow on the chamber floor; remove each one. Removing
		-- crystals is maintenance only: no item, no credits, no XP of its own.
		Shard = table.freeze({
			Need = "Crystals",
			Device = "CrystalGrowth",
			Label = "Remove crystal",
			Growths = 3,
			IntervalMin = 180,
			IntervalMax = 270,
			DecayPerSecond = 0.32,
			RestoreBonus = 15,
			HoldDuration = 1.2,
		}),
		-- Mimic: it takes on a human shape in the cell; confirm what it is.
		Mimic = table.freeze({
			Need = "Verification",
			Device = "IdentityScanner",
			Label = "Verify identity",
			IntervalMin = 150,
			IntervalMax = 240,
			DecayPerSecond = 0.38,
			RestoreBonus = 15,
			HoldDuration = 2.5,
		}),
		-- Echo (Phase 7B): the cell's sound suppression drifts out of tune and the Echo
		-- starts calling through the glass; recalibrate the suppressor.
		Echo = table.freeze({
			Need = "Acoustics",
			Device = "SoundSuppressor",
			Label = "Recalibrate suppressor",
			IntervalMin = 170,
			IntervalMax = 250,
			DecayPerSecond = 0.4,
			RestoreBonus = 15,
			HoldDuration = 3,
		}),
		-- Colossus (Phase 7B): its weight stresses the cell. Run an integrity check at
		-- the IntegrityPanel console (CheckDevice): it marks Cracks fractures on the
		-- floor, and repairing the last one meets the need (like the Shard's crystals:
		-- repairs pay nothing of their own). It can only be stored in a facility
		-- with the Reinforced Containment upgrade (RequiresReinforced).
		Colossus = table.freeze({
			Need = "Integrity",
			Device = "StructuralCrack",
			Label = "Repair crack",
			CheckDevice = "IntegrityPanel",
			CheckLabel = "Run integrity check",
			CheckDuration = 2.5,
			Cracks = 2,
			RequiresReinforced = true,
			IntervalMin = 200,
			IntervalMax = 300,
			DecayPerSecond = 0.35,
			RestoreBonus = 15,
			HoldDuration = 2,
		}),
		-- Eclipse (Phase 7C): its field drifts and starts drawing power; recalibrate at
		-- the EnergyConsole. Only a facility with the Backup Power System can store it.
		Eclipse = table.freeze({
			Need = "Energy",
			Device = "EnergyConsole",
			Label = "Recalibrate energy",
			RequiresBackupPower = true,
			IntervalMin = 190,
			IntervalMax = 280,
			DecayPerSecond = 0.45,
			RestoreBonus = 15,
			HoldDuration = 3.5,
		}),
		-- Unknown (Phase 7C): multi-stage maintenance, strictly in this order (Steps,
		-- enforced by ContainmentManager.Step / Maintain):
		--   1. integrity check at the IntegrityPanel
		--   2. energy recalibration at the EnergyConsole
		--   3. seal every reality tear that then opens in the cell (Device; Marks of them)
		-- Sealing the last tear meets the need. Needs Reinforced Containment and Backup
		-- Power to store.
		Unknown = table.freeze({
			Need = "Reality",
			Device = "RealityTear",
			Label = "Seal reality tear",
			Steps = table.freeze({
				table.freeze({ Device = "IntegrityPanel", Label = "Run integrity check", Duration = 2.5 }),
				table.freeze({ Device = "EnergyConsole", Label = "Recalibrate energy", Duration = 3 }),
			}),
			Marks = 3,
			RequiresReinforced = true,
			RequiresBackupPower = true,
			IntervalMin = 210,
			IntervalMax = 300,
			DecayPerSecond = 0.5,
			RestoreBonus = 15,
			HoldDuration = 2,
		}),
	}),

	-- Blob at Critical: harmless visual manifestations around the chamber (no rewards).
	Manifestations = table.freeze({ Max = 2, Interval = 20 }),

	-- Breaches.
	Breach = table.freeze({
		MaxEscaped = 4, -- server-wide; when reached, further chambers hold at Critical instead
		BoundsMargin = 12, -- studs beyond the facility plot an escaped anomaly may go
		NotifyRadius = 90, -- non-owners this close to the facility are told about a breach
		-- The alarm sound is configured in Shared.Anomalies.AnomalyAudio.Alarm (client).
		-- What happens to an escaped anomaly if its owner leaves the game:
		--   "Remove": it is removed after OwnerLeftDelay seconds. No loss: the owner's
		--             profile saved it as a breached chamber, and it comes back in a
		--             recovery state when they return (Data/OfflineRules).
		--   "Wild":   it is moved to the exploration zone as an ordinary wild anomaly.
		--             Must not be used with saving: the saved uid would exist twice.
		OwnerLeftPolicy = "Remove",
		OwnerLeftDelay = 0,
	}),

	-- Emergency recapture with the scanner.
	Recapture = table.freeze({
		ChannelMultiplier = 1.6, -- times the normal capture channel time
		HelperBonus = 0.5, -- each extra player beaming at it adds this much speed
		ProgressResetAfter = 3, -- seconds with nobody beaming before progress is lost
	}),

	-- Damage to players from escaped anomalies (non-graphic Humanoid damage).
	Damage = table.freeze({
		InBreach = true, -- escaped anomalies can hurt players
		InWild = false, -- wild anomalies in the exploration zone do not (unchanged from Phase 3)
		Amount = table.freeze({
			Blob = 0,
			Watcher = 15,
			Void = 10,
			Shade = 0,
			Shard = 12,
			Mimic = 0,
			Echo = 8,
			Colossus = 20,
			Eclipse = 15, -- flares (blackouts never hurt)
			Unknown = 18,
		}),
		PerAttackerCooldown = 4, -- seconds before the same anomaly can hurt the same player again
		PerPlayerCooldown = 1.5, -- seconds before any anomaly can hurt that player again
		SpawnProtection = 8, -- seconds after a (re)spawn with no damage
		SpawnSafeRadius = 14, -- studs around a facility spawn point with no damage
	}),
}

return table.freeze(ContainmentConfig)
