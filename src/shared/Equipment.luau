--!strict
-- Capture equipment and the temporary captured-anomaly inventory.
-- Shared so the client UI can show ranges and capacity; the server enforces them.

local Equipment = {
	Scanner = table.freeze({
		ToolName = "Containment Scanner",
		DisplayName = "Containment Scanner",
		ScanRange = 75, -- studs: anomalies listed on the scanner
		TargetAngle = 30, -- degrees from the camera centre to auto-target an anomaly
		CooldownAfterCapture = 3, -- seconds before the next attempt after a success
		CooldownAfterInterrupt = 1.5, -- after a failed attempt
		CooldownAfterRelease = 0.5, -- after letting go of the button
		RangeTolerance = 2, -- studs of slack for network lag in range checks
		SightGrace = 0.5, -- seconds line of sight / observation may drop before the attempt fails
		-- Scanner lamp (Phase 7A): a forward spotlight. Aiming it at a Shade drives it back.
		LampRange = 34,
		LampAngle = 50,
		LampBrightness = 1.6,
	}),

	-- Scanner tiers by name (the ScannerTier attribute on the tool) -> level.
	-- AnomalyDefinitions Capture.ScannerTier is compared with this level.
	ScannerTiers = table.freeze({ Standard = 0, Improved = 1, Advanced = 2, Quantum = 3 }),
	ScannerTierNames = table.freeze({
		[0] = "Standard Scanner",
		[1] = "Improved Scanner",
		[2] = "Advanced Scanner",
		[3] = "Quantum Scanner",
	}),

	Inventory = table.freeze({
		Capacity = 5, -- captured anomalies a player can carry (not saved between sessions yet)
	}),
}

return table.freeze(Equipment)
