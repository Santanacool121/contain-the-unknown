--!strict
-- Shape of a containment chamber's fixtures, shared by the builder (World/Fixtures)
-- and ContainmentService, which finds the parts by these names. Chamber-local
-- studs: front wall = -Z, back wall = +Z, measured from the room centre.

local ChamberLayout = {
	-- Glass cell at the back of the room. Center = the contained anomaly's spot.
	Cell = table.freeze({ Center = 8, HalfWidth = 7, Front = -2, Height = 10 }),

	-- Devices on the front wall (X along the wall). Accent: Theme style of the screen.
	Devices = table.freeze({
		table.freeze({ Name = "TransferTerminal", X = -8, Accent = "Screen" }),
		table.freeze({ Name = "FeedingHatch", X = -2.5, Accent = "HazardYellow" }),
		table.freeze({ Name = "SurveillancePanel", X = 3, Accent = "LightCold" }),
		table.freeze({ Name = "StabilizerTerminal", X = 8.5, Accent = "VoidResidue" }),
	}),

	-- Attribute on each device's body part (same as Keys.Attributes.ChamberDevice).
	DeviceAttribute = "ChamberDevice",
	-- Attachment (inside the Drain part) marking where the contained anomaly stands.
	CoreName = "CellCore",
	-- Parts a breach breaks open.
	CellFrontName = "CellFront",
}

return table.freeze(ChamberLayout)
