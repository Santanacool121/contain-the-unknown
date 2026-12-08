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

	-- Shard crystal growths: on the floor in front of the cell (chamber-local X, Z ranges).
	GrowthArea = table.freeze({ MinX = -8, MaxX = 8, MinZ = -8, MaxZ = -4 }),
	GrowthName = "CrystalGrowth",

	-- Attribute on each device's body part (same as Keys.Attributes.ChamberDevice).
	DeviceAttribute = "ChamberDevice",
	-- Attachment (inside the Drain part) marking where the contained anomaly stands.
	CoreName = "CellCore",
	-- Parts a breach breaks open.
	CellFrontName = "CellFront",
}

return table.freeze(ChamberLayout)
