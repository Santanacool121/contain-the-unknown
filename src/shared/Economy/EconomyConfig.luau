--!strict
-- Every economy, research and progression number in one place (Phase 5).
-- Shared so the client can show prices, rewards and ranks; the server is the only
-- side that applies them, so editing this on a client changes nothing but its UI.
-- Documented in docs/ARCHITECTURE.md ("Economy and progression") and GAME_DESIGN.md.
--
-- Beginner pacing at these defaults (see docs/GAME_DESIGN.md "Economy balance"):
-- 500 starting credits + one contained Blob (60/min) + early contracts reach the
-- first upgrade (Improved Scanner, 1,500) in about 10-15 minutes of active play.

local EconomyConfig = {
	CurrencyName = "Research Credits",
	CurrencyShort = "CR",
	StartingBalance = 500,
	-- Recent transactions kept per player for the server log / debugging.
	TransactionLogSize = 50,

	-- Research income from contained anomalies, credits per minute at 100% stability.
	-- Paid every IncomeInterval seconds: rate * (stability / 100) * interval / 60.
	-- Empty, breached and escaped chambers pay nothing.
	IncomeInterval = 5,
	-- Higher rarity pays more, but needs a better scanner and harder upkeep
	-- (ContainmentConfig.Requirements): Shade 120 sits between Blob and Watcher;
	-- Shard 300 and Mimic 450 need the Improved Scanner to capture; the Echo 750 and
	-- the Colossus 1,000 (Epic, Phase 7B) need the Advanced Scanner and a Hollow
	-- Mines expedition. Phase 7C: the Eclipse 2,500 (Legendary) and the Unknown
	-- 5,000 (Mythic) live only in Site Zero (rank 5, six species discovered, Advanced
	-- Scanner, Reinforced Containment) and need Backup Power to store. No existing
	-- price or rate changed; see docs/GAME_DESIGN.md "High-tier income".
	-- Phase 7E (approved balance pass, docs/BALANCE_REPORT.md E2): high tiers
	-- compressed so each tier earns about 1.6x the one below: Echo 750 -> 600,
	-- Colossus 1,000 -> 750, Eclipse 2,500 -> 1,200, Unknown 5,000 -> 2,000.
	Income = table.freeze({
		Blob = 60,
		Watcher = 150,
		Void = 350,
		Shade = 120,
		Shard = 300,
		Mimic = 450,
		Echo = 600,
		Colossus = 750,
		Eclipse = 1200,
		Unknown = 2000,
	}),

	-- Duplicate research (Phase 7E, E3): the n-th contained specimen of one species
	-- earns DuplicateFactor^(n-1) of its rate (100 %, 50 %, 25 %...). The best-paying
	-- specimen of each species (highest stability) always counts as the first.
	DuplicateFactor = 0.5,
	-- Applied Research (Phase 7E, E5): each level adds ResearchBonus to research
	-- income, never more than MaxResearchBonus in total. Only chamber income is
	-- raised (not contracts or events), and each level costs 1.6x the one before,
	-- so the bonus can never pay for itself quickly (see docs/BALANCE_REPORT.md).
	MaxResearchBonus = 0.30,

	-- Upgrades. Category "Equipment" = the player's own gear (equipment area),
	-- "Facility" = their facility (applies while they own it). Bought once each.
	--   ChannelMultiplier: capture time x this (scanners; the best owned one applies, never both)
	--   Capacity: captured-anomaly cells
	--   DecayMultiplier: stability drain x this in every chamber
	--   NeedIntervalMultiplier: time between needs x this, per anomaly Key
	--   DisruptionMultiplier: how long a Void pulse knocks out chamber equipment
	--   NeedDecayMultiplier: drain x this while a need is active, per anomaly Key
	--   Slot: builds that containment chamber in the rear expansion bay
	--   Requires: another upgrade that must be owned first
	Upgrades = table.freeze({
		table.freeze({
			Id = "ImprovedScanner",
			Category = "Equipment",
			Name = "Improved Scanner",
			Price = 1500,
			Description = "Tuned emitter coils. Captures take about 15% less time.",
			ChannelMultiplier = 0.85,
		}),
		table.freeze({
			Id = "InventoryExpansion",
			Category = "Equipment",
			Name = "Inventory Expansion",
			Price = 2500,
			Description = "Extra containment cells: carry 8 captured anomalies instead of 5.",
			Capacity = 8,
		}),
		table.freeze({
			Id = "AdvancedScanner",
			Category = "Equipment",
			Name = "Advanced Scanner",
			Price = 15000,
			Description = "Field-grade scanner. Captures take about 30% less time (replaces the Improved bonus).",
			ChannelMultiplier = 0.70,
		}),
		table.freeze({
			Id = "ReinforcedContainment",
			Category = "Facility",
			Name = "Reinforced Containment",
			Price = 3500,
			Description = "Steel bracing on every cell. Stability drains 25% slower.",
			DecayMultiplier = 0.75,
		}),
		table.freeze({
			Id = "AutomaticFeeder",
			Category = "Facility",
			Name = "Automatic Feeder",
			Price = 5000,
			Description = "Hoppers on the feeding hatches. Blobs get hungry about 40% less often.",
			NeedIntervalMultiplier = table.freeze({ Blob = 1.65 }),
		}),
		table.freeze({
			Id = "BackupPower",
			Category = "Facility",
			Name = "Backup Power System",
			Price = 7500,
			Description = "Generator for the chambers. Void pulses knock out equipment for less time and power faults drain slower.",
			DisruptionMultiplier = 0.4,
			NeedDecayMultiplier = table.freeze({ Void = 0.75 }),
		}),
		table.freeze({
			Id = "ThirdChamber",
			Category = "Facility",
			Name = "Containment Chamber C",
			Price = 10000,
			Description = "Builds a third chamber in the rear expansion bay.",
			Slot = "C",
		}),
		table.freeze({
			Id = "FourthChamber",
			Category = "Facility",
			Name = "Containment Chamber D",
			Price = 25000,
			Description = "Builds a fourth chamber in the rear expansion bay.",
			Slot = "D",
			Requires = "ThirdChamber",
		}),
		-- Phase 7E (approved, docs/BALANCE_REPORT.md E4): later tiers and credit sinks.
		table.freeze({
			Id = "InventoryExpansion2",
			Category = "Equipment",
			Name = "Inventory Expansion II",
			Price = 20000,
			Description = "A second rack of containment cells: carry 12 captured anomalies.",
			Capacity = 12,
			Requires = "InventoryExpansion",
		}),
		table.freeze({
			Id = "QuantumScanner",
			Category = "Equipment",
			Name = "Quantum Scanner",
			Price = 40000,
			Description = "Entangled emitter array. Captures take 40% less time (replaces earlier scanner bonuses), and Legendary and Mythic anomalies can be held from 25% farther away.",
			ChannelMultiplier = 0.60,
			RangeMultiplier = 1.25,
			RangeRarities = table.freeze({ "Legendary", "Mythic" }),
			Requires = "AdvancedScanner",
		}),
		table.freeze({
			Id = "ContainmentGrade2",
			Category = "Facility",
			Name = "Containment Grade II",
			Price = 30000,
			Description = "Layered field plating on every cell. With Reinforced Containment, stability drains 40% slower.",
			DecayMultiplier = 0.80,
			Requires = "ReinforcedContainment",
		}),
		table.freeze({
			Id = "FifthChamber",
			Category = "Facility",
			Name = "Containment Chamber E",
			Price = 60000,
			Description = "Builds a fifth chamber in the east wing.",
			Slot = "E",
			Requires = "FourthChamber",
		}),
		table.freeze({
			Id = "ContainmentGrade3",
			Category = "Facility",
			Name = "Containment Grade III",
			Price = 80000,
			Description = "Automated care routines. Every anomaly needs maintenance 20% less often.",
			NeedIntervalAll = 1.25,
			Requires = "ContainmentGrade2",
		}),
		table.freeze({
			Id = "SixthChamber",
			Category = "Facility",
			Name = "Containment Chamber F",
			Price = 120000,
			Description = "Builds a sixth chamber in the east wing.",
			Slot = "F",
			Requires = "FifthChamber",
		}),
	}),

	-- Research contracts: one-time objectives (no daily resets until saving exists).
	--   Event: server-verified event that advances it (see ResearchService)
	--   AnomalyKey: only events for this anomaly type count
	--   Target: events needed (SecureSeconds: seconds)
	--   Unique: each anomaly (uid) counts at most once, so moving the same anomaly in
	--           and out of a chamber, or breaching it again, cannot farm progress
	--   Rarity: only anomalies of this rarity count (Phase 7B)
	--   Zone:   EnteredZone only: arriving in this zone by its lift (Phase 7B)
	-- Every contract pays once per player (completed flag + ledger once-id).
	Contracts = table.freeze({
		table.freeze({
			Id = "CaptureBlobs",
			Title = "Specimen Collection",
			Description = "Capture three Blobs in the exclusion zone.",
			Event = "Captured",
			AnomalyKey = "Blob",
			Target = 3,
			Unique = true,
			Reward = 400,
			Xp = 60,
		}),
		table.freeze({
			Id = "DiscoverWatcher",
			Title = "Eyes in the Dark",
			Description = "Discover a Watcher with your scanner.",
			Event = "Discovered",
			AnomalyKey = "Watcher",
			Target = 1,
			Unique = true,
			Reward = 250,
			Xp = 40,
		}),
		table.freeze({
			Id = "ContainVoid",
			Title = "Null Containment",
			Description = "Store a Void in one of your containment chambers.",
			Event = "Contained",
			AnomalyKey = "Void",
			Target = 1,
			Unique = true,
			Reward = 1500,
			Xp = 150,
		}),
		table.freeze({
			Id = "Maintenance",
			Title = "Routine Upkeep",
			Description = "Complete five maintenance interactions.",
			Event = "Maintained",
			Target = 5,
			Unique = false, -- maintenance is only possible when a chamber really needs it
			Reward = 500,
			Xp = 60,
		}),
		table.freeze({
			Id = "HelpRecapture",
			Title = "Emergency Response",
			Description = "Help recapture an escaped anomaly.",
			Event = "Recaptured",
			Target = 1,
			Unique = true,
			Reward = 600,
			Xp = 80,
		}),
		table.freeze({
			Id = "CaptureShade",
			Title = "Lights Out",
			Description = "Capture a Shade. Drive it out of the dark with your scanner lamp.",
			Event = "Captured",
			AnomalyKey = "Shade",
			Target = 1,
			Unique = true,
			Reward = 450,
			Xp = 60,
		}),
		table.freeze({
			Id = "ContainShard",
			Title = "Cut Glass",
			Description = "Store a Shard in one of your containment chambers.",
			Event = "Contained",
			AnomalyKey = "Shard",
			Target = 1,
			Unique = true,
			Reward = 1800,
			Xp = 160,
		}),
		table.freeze({
			Id = "DiscoverMimic",
			Title = "Not One of Us",
			Description = "Reveal and identify a Mimic with your scanner.",
			Event = "Discovered",
			AnomalyKey = "Mimic",
			Target = 1,
			Unique = true,
			Reward = 900,
			Xp = 100,
		}),
		table.freeze({
			Id = "ContainEcho",
			Title = "Silence",
			Description = "Find the real Echo among its false signals and store it in a chamber.",
			Event = "Contained",
			AnomalyKey = "Echo",
			Target = 1,
			Unique = true,
			Reward = 4000,
			Xp = 300,
		}),
		-- Phase 7B: The Hollow Mines.
		table.freeze({
			Id = "EnterMines",
			Title = "Into the Dark",
			Description = "Take the lift down into The Hollow Mines.",
			Event = "EnteredZone",
			Zone = "HollowMines",
			Target = 1,
			Unique = true,
			Reward = 500,
			Xp = 60,
		}),
		table.freeze({
			Id = "DiscoverEcho",
			Title = "Which One Is Real",
			Description = "Find the real Echo among its false signals and identify it with your scanner.",
			Event = "Discovered",
			AnomalyKey = "Echo",
			Target = 1,
			Unique = true,
			Reward = 1200,
			Xp = 120,
		}),
		table.freeze({
			Id = "CaptureColossus",
			Title = "Moving Mountains",
			Description = "Capture a Colossus. Stay out of the ring when it raises its arms.",
			Event = "Captured",
			AnomalyKey = "Colossus",
			Target = 1,
			Unique = true,
			Reward = 3000,
			Xp = 250,
		}),
		table.freeze({
			Id = "ContainEpic",
			Title = "Epic Custody",
			Description = "Store an Epic anomaly in one of your containment chambers.",
			Event = "Contained",
			Rarity = "Epic",
			Target = 1,
			Unique = true,
			Reward = 2500,
			Xp = 200,
		}),
		table.freeze({
			Id = "SpecialistUpkeep",
			Title = "Specialist Upkeep",
			Description = "Complete three maintenance tasks on Epic anomalies (suppressor recalibration or structural repairs).",
			Event = "Maintained",
			Rarity = "Epic",
			Target = 3,
			Unique = false, -- maintenance is only possible when a chamber really needs it
			Reward = 1500,
			Xp = 150,
		}),
		-- Phase 7C: Site Zero.
		table.freeze({
			Id = "EnterSiteZero",
			Title = "Abandoned Science",
			Description = "Take the elevator down into Site Zero.",
			Event = "EnteredZone",
			Zone = "SiteZero",
			Target = 1,
			Unique = true,
			Reward = 1500,
			Xp = 150,
		}),
		table.freeze({
			Id = "DiscoverEclipse",
			Title = "Total Eclipse",
			Description = "Discover the Eclipse with your scanner. Keep it running through the blackouts.",
			Event = "Discovered",
			AnomalyKey = "Eclipse",
			Target = 1,
			Unique = true,
			Reward = 2500,
			Xp = 200,
		}),
		table.freeze({
			Id = "CaptureEclipse",
			Title = "Catching the Dark",
			Description = "Capture the Eclipse. Step out of the ring when its corona swells.",
			Event = "Captured",
			AnomalyKey = "Eclipse",
			Target = 1,
			Unique = true,
			Reward = 6000,
			Xp = 400,
		}),
		table.freeze({
			Id = "ContainLegendary",
			Title = "Legendary Custody",
			Description = "Store a Legendary anomaly in a chamber on backup power.",
			Event = "Contained",
			Rarity = "Legendary",
			Target = 1,
			Unique = true,
			Reward = 5000,
			Xp = 350,
		}),
		table.freeze({
			Id = "DiscoverUnknown",
			Title = "Unknown Quantity",
			Description = "Discover the Unknown. Few researchers ever see it.",
			Event = "Discovered",
			AnomalyKey = "Unknown",
			Target = 1,
			Unique = true,
			Reward = 5000,
			Xp = 400,
		}),
		table.freeze({
			Id = "ContainMythic",
			Title = "Contain the Unknown",
			Description = "Store a Mythic anomaly in a reinforced chamber on backup power.",
			Event = "Contained",
			Rarity = "Mythic",
			Target = 1,
			Unique = true,
			Reward = 10000,
			Xp = 800,
		}),
		table.freeze({
			Id = "SecureChamber",
			Title = "Steady Hands",
			Description = "Keep a chamber above 75% stability for 5 minutes in a row.",
			Event = "SecureSeconds",
			Target = 300,
			Unique = false,
			Reward = 700,
			Xp = 80,
		}),
	}),
	-- A chamber counts towards SecureChamber while its stability is above this.
	SecureAbove = 75,

	-- Experience. Only meaningful, hard-to-repeat actions give XP:
	--   Discovery: first time a player scans each species
	--   Capture: each wild capture (every anomaly uid rewards once, ever)
	--   FirstContainment: first time each species is stored by that player
	--   ResearchPerXp: 1 XP per this many credits of research income
	--   HelpRecapture: helping recapture someone else's anomaly (not your own breach)
	--   Contract XP is on each contract above.
	Experience = table.freeze({
		Discovery = 50,
		Capture = table.freeze({
			Blob = 15,
			Watcher = 30,
			Void = 60,
			Shade = 25,
			Shard = 70,
			Mimic = 80,
			Echo = 140,
			Colossus = 160,
			Eclipse = 300,
			Unknown = 500,
		}),
		FirstContainment = 25,
		ResearchPerXp = 50,
		HelpRecapture = 40,
	}),

	-- Research ranks (cosmetic titles; nothing essential is locked behind them).
	Ranks = table.freeze({
		table.freeze({ Name = "Research Assistant", Xp = 0 }),
		table.freeze({ Name = "Junior Researcher", Xp = 200 }),
		table.freeze({ Name = "Field Investigator", Xp = 600 }),
		table.freeze({ Name = "Containment Specialist", Xp = 1500 }),
		table.freeze({ Name = "Senior Researcher", Xp = 3500 }),
		table.freeze({ Name = "Facility Director", Xp = 8000 }),
	}),

	-- Shop and research terminals: purchases need the player inside their own facility.
	TerminalRange = 12,
	-- How far (studs) a client's discovery report may be from the anomaly.
	DiscoveryRange = 80,
}

-- Applied Research (Phase 7E, E5): 15 levels bought in order, in the shop as one row.
-- Level n costs 20,000 x 1.6^(n-1) (rounded to 100) and adds 2 % research income.
do
	local upgrades = table.clone(EconomyConfig.Upgrades) :: { any }
	local levels = 15
	for level = 1, levels do
		table.insert(
			upgrades,
			table.freeze({
				Id = "AppliedResearch" .. level,
				Category = "Research",
				Series = "AppliedResearch",
				Level = level,
				Levels = levels,
				Name = "Applied Research " .. level,
				Price = math.floor(20000 * 1.6 ^ (level - 1) / 100 + 0.5) * 100,
				Description = "Fund a research programme in the facility's research wing. Each level raises research income from your chambers by 2% (at most +30% in total).",
				ResearchBonus = 0.02,
				Requires = if level > 1 then "AppliedResearch" .. (level - 1) else "FourthChamber",
			})
		)
	end
	EconomyConfig.Upgrades = table.freeze(upgrades) :: any
end

function EconomyConfig.upgrade(id: string): any
	for _, upgrade in EconomyConfig.Upgrades do
		if upgrade.Id == id then
			return upgrade
		end
	end
	return nil
end

function EconomyConfig.contract(id: string): any
	for _, contract in EconomyConfig.Contracts do
		if contract.Id == id then
			return contract
		end
	end
	return nil
end

return table.freeze(EconomyConfig)
