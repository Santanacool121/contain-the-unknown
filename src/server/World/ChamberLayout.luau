--!strict
-- Shape of a containment chamber's fixtures, shared by the builder (World/Fixtures)
-- and ContainmentService, which finds the parts by these names. Chamber-local
-- studs: front wall = -Z, back wall = +Z, measured from the room centre.

local ChamberLayout = {
	-- Glass cell at the back of the room. Center = the contained anomaly's spot.
	Cell = table.freeze({ Center = 8, HalfWidth = 7, Front = -2, Height = 10 }),

	-- Devices on the front wall (X along the wall). Accent: Theme style of the screen.
	-- Phase 7A added LightingPanel (Shade) and IdentityScanner (Mimic); the Shard's
	-- crystals are removed where they grow, so it needs no wall device. Phase 7B
	-- added SoundSuppressor (Echo) and respaced the row (devices are 2.6 wide).
	Devices = table.freeze({
		table.freeze({ Name = "TransferTerminal", X = -10.5, Accent = "Screen" }),
		table.freeze({ Name = "FeedingHatch", X = -7, Accent = "HazardYellow" }),
		table.freeze({ Name = "SurveillancePanel", X = -3.5, Accent = "LightCold" }),
		table.freeze({ Name = "StabilizerTerminal", X = 0, Accent = "VoidResidue" }),
		table.freeze({ Name = "LightingPanel", X = 3.5, Accent = "LightWarm" }),
		table.freeze({ Name = "IdentityScanner", X = 7, Accent = "Screen" }),
		table.freeze({ Name = "SoundSuppressor", X = 10.5, Accent = "DialGlow" }),
	}),

	-- Free-standing consoles in front of the glass cell (Phase 7B; the wall row is
	-- full). X and Z are chamber-local; the screen faces the front wall (-Z).
	-- IntegrityPanel: Colossus integrity check (marks the cracks to repair).
	-- EnergyConsole (Phase 7C): energy recalibration (the Eclipse's maintenance, and
	-- the Unknown's second stage).
	Consoles = table.freeze({
		table.freeze({ Name = "IntegrityPanel", X = -5, Z = -2.9, Accent = "HazardYellow" }),
		table.freeze({ Name = "EnergyConsole", X = 5, Z = -2.9, Accent = "LightCold" }),
	}),

	-- Shard crystal growths and Colossus cracks: on the floor in front of the cell
	-- (chamber-local X, Z ranges).
	GrowthArea = table.freeze({ MinX = -8, MaxX = 8, MinZ = -8, MaxZ = -4 }),
	GrowthName = "CrystalGrowth",
	CrackName = "StructuralCrack",
	TearName = "RealityTear", -- the Unknown's last maintenance stage (Phase 7C)

	-- Attribute on each device's body part (same as Keys.Attributes.ChamberDevice).
	DeviceAttribute = "ChamberDevice",
	-- Attachment (inside the Drain part) marking where the contained anomaly stands.
	CoreName = "CellCore",
	-- Parts a breach breaks open.
	CellFrontName = "CellFront",
}

-- True for a mark spawned on the chamber floor and removed by hand (crystal growth,
-- crack, reality tear): its maintenance range is checked from where the last one was.
function ChamberLayout.isMark(name: string): boolean
	return name == ChamberLayout.GrowthName or name == ChamberLayout.CrackName or name == ChamberLayout.TearName
end

-- True for a console name (not a wall device).
function ChamberLayout.isConsole(name: string): boolean
	for _, c in ChamberLayout.Consoles do
		if c.Name == name then
			return true
		end
	end
	return false
end

return table.freeze(ChamberLayout)
