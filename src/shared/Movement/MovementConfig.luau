--!strict
-- Player movement and sprint tuning (Phase 7F, private alpha feedback: "travel needs
-- to feel faster"). Every value here is meant to be adjusted between playtests; the
-- server (SprintService) and the client (SprintController) both read this table, and
-- tests/specs/sprint.spec.luau checks the rules against it.

return table.freeze({
	WalkSpeed = 16, -- studs/s (the Roblox default)
	SprintSpeed = 25, -- studs/s while sprinting

	StaminaSeconds = 12, -- continuous sprint from full stamina
	RecoverSeconds = 8, -- empty to full while not sprinting
	RecoverDelay = 0, -- seconds after a sprint ends before recovery starts
	-- After running out, sprint again only once stamina is back to this fraction
	-- (stops a stutter of tiny sprints at empty).
	RestartFraction = 0.2,

	-- The player must be pressing a direction: standing still never drains stamina.
	MinMoveDirection = 0.1,

	-- Client presentation
	FovBoost = 6, -- extra field of view while sprinting (degrees); 0 with Reduce Motion
	FovResponse = 0.18, -- seconds for the field of view to settle (exponential)
	BarFadeSeconds = 0.6, -- the stamina bar fades out this long after it is full
	-- Touch / gamepad sprint is a toggle; it switches itself off after this many
	-- seconds without movement input.
	ToggleIdleOff = 1.5,

	-- Server
	TickSeconds = 0.1, -- stamina update period
	AttributeStep = 0.02, -- replicate stamina in steps of this fraction
})
