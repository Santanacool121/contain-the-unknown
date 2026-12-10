--!nonstrict
-- Phase 7E PROPOSED balance values, used only by the simulations (tests/sim).
-- Nothing here is read by the game. Applying any of it needs the project owner's
-- approval (docs/BALANCE_REPORT.md).

local Proposal = {}

-- Spawn rule changes per zone and species Key (see docs/BALANCE_REPORT.md, "Rarity").
-- The simulation keeps players in the zone the whole time, so these cooldowns equal
-- the proposed "cooldown counts only while someone is in the zone" rule.
Proposal.SpawnOverrides = {
	SiteZero = {
		Eclipse = { RespawnCooldown = 3600 }, -- was 600
		Unknown = { RespawnCooldown = 14400 }, -- was 1800 (Chance 0.25 unchanged)
	},
}

-- Proposed income (CR/min). Unlisted species keep today's rate.
Proposal.Income = {
	Echo = 600, -- was 750
	Colossus = 750, -- was 1,000
	Eclipse = 1200, -- was 2,500
	Unknown = 2000, -- was 5,000
}

-- Proposed new upgrades (credit sinks and later tiers). Effects are not simulated,
-- only their prices.
Proposal.NewUpgrades = {
	{
		Id = "QuantumScanner",
		Category = "Equipment",
		Name = "Quantum Scanner",
		Price = 40000,
		Requires = "AdvancedScanner",
	},
	{
		Id = "InventoryExpansion2",
		Category = "Equipment",
		Name = "Inventory Expansion II",
		Price = 20000,
		Requires = "InventoryExpansion",
	},
	{
		Id = "ContainmentGrade2",
		Category = "Facility",
		Name = "Containment Grade II",
		Price = 30000,
		Requires = "ReinforcedContainment",
	},
	{
		Id = "FifthChamber",
		Category = "Facility",
		Name = "Containment Chamber E",
		Price = 60000,
		Requires = "FourthChamber",
	},
	{
		Id = "ContainmentGrade3",
		Category = "Facility",
		Name = "Containment Grade III",
		Price = 80000,
		Requires = "ContainmentGrade2",
	},
	{
		Id = "SixthChamber",
		Category = "Facility",
		Name = "Containment Chamber F",
		Price = 120000,
		Requires = "FifthChamber",
	},
}

-- Repeatable sink: Applied Research levels (price grows 1.6x per level, 15 levels).
-- Effect proposed: +2 % research income per level (max +30 %), not simulated.
Proposal.AppliedResearch = { BasePrice = 20000, Growth = 1.6, Levels = 15 }

-- Proposed: each further specimen of a species already in your chambers earns half
-- as much as the one before ("duplicate research"), so stacking one species pays less.
Proposal.DuplicateFactor = 0.5

Proposal.PurchaseOrder = {
	"ImprovedScanner",
	"ReinforcedContainment",
	"InventoryExpansion",
	"ThirdChamber",
	"AdvancedScanner",
	"BackupPower",
	"FourthChamber",
	"AutomaticFeeder",
	"InventoryExpansion2",
	"ContainmentGrade2",
	"QuantumScanner",
	"FifthChamber",
	"ContainmentGrade3",
	"SixthChamber",
}

-- An EconomyConfig-shaped table with the proposal applied (simulation only).
function Proposal.Economy(EC)
	local out = table.clone(EC)
	local income = {}
	for k, v in EC.Income do
		income[k] = Proposal.Income[k] or v
	end
	out.Income = income
	local upgrades = {}
	for _, u in EC.Upgrades do
		table.insert(upgrades, u)
	end
	for _, u in Proposal.NewUpgrades do
		table.insert(upgrades, u)
	end
	for level = 1, Proposal.AppliedResearch.Levels do
		local id = "AppliedResearch" .. level
		table.insert(upgrades, {
			Id = id,
			Category = "Facility",
			Name = "Applied Research " .. level,
			Price = math.floor(Proposal.AppliedResearch.BasePrice * Proposal.AppliedResearch.Growth ^ (level - 1)),
			Requires = if level > 1 then "AppliedResearch" .. (level - 1) else nil,
		})
	end
	out.Upgrades = upgrades
	return out
end

function Proposal.purchaseOrder()
	local order = table.clone(Proposal.PurchaseOrder)
	for level = 1, Proposal.AppliedResearch.Levels do
		table.insert(order, "AppliedResearch" .. level)
	end
	return order
end

return Proposal
