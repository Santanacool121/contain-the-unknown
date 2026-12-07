--!strict
-- New-player tutorial steps (Phase 6). Pure (no engine calls), unit-tested.
--
-- The tutorial only ever observes server state ("facts"); it never grants credits,
-- anomalies or XP, so skipping it or racing through it changes nothing else.
-- A step is complete when its condition holds; advance() moves past every completed
-- step at once, so a returning player who has already done things is not asked to
-- do them again. Works the same with other players around: every fact is about the
-- player themself (their facility, their inventory, their chambers).

export type Facts = {
	HasFacility: boolean,
	SecondsInStep: number, -- time spent on the current step
	ScannerEquipped: boolean,
	InZone: boolean,
	DiscoveredBlob: boolean,
	Captured: boolean, -- captured anything (this session, or holds / contains one)
	ItemCount: number, -- anomalies in the inventory
	AtFacility: boolean,
	Stored: boolean, -- an anomaly is contained in one of their chambers
	IncomePaid: boolean,
	Maintained: boolean,
	NearShop: boolean, -- at the equipment shop terminal (or opened the shop there)
}

export type Step = {
	Id: string,
	Title: string,
	Text: string,
	Done: (facts: Facts) -> boolean,
}

local Tutorial = {}

Tutorial.FacilityIntroSeconds = 8
Tutorial.MaintenanceDelay = 15 -- seconds: the first maintenance need comes quickly

Tutorial.Steps = table.freeze({
	{
		Id = "Facility",
		Title = "YOUR FACILITY",
		Text = "This research facility is yours. Its containment chambers hold the anomalies you bring back.",
		Done = function(f: Facts)
			return f.HasFacility and f.SecondsInStep >= Tutorial.FacilityIntroSeconds
		end,
	},
	{
		Id = "Scanner",
		Title = "EQUIP THE SCANNER",
		Text = "Equip the Containment Scanner from your toolbar (key 1).",
		Done = function(f: Facts)
			return f.ScannerEquipped
		end,
	},
	{
		Id = "Zone",
		Title = "ENTER BLACKWOOD",
		Text = "Follow the road north to the Blackwood Exclusion Zone gate.",
		Done = function(f: Facts)
			return f.InZone
		end,
	},
	{
		Id = "Discover",
		Title = "FIND A BLOB",
		Text = "Search the forest with your scanner. Blobs (CTU-001) are slow and harmless.",
		Done = function(f: Facts)
			return f.DiscoveredBlob or f.Captured
		end,
	},
	{
		Id = "Capture",
		Title = "CAPTURE IT",
		Text = "Aim the scanner at the anomaly and hold the beam until containment completes.",
		Done = function(f: Facts)
			return f.Captured
		end,
	},
	{
		Id = "Return",
		Title = "RETURN TO YOUR FACILITY",
		Text = "Bring the captured anomaly back to your facility.",
		Done = function(f: Facts)
			return f.Stored or (f.ItemCount > 0 and f.AtFacility)
		end,
	},
	{
		Id = "Store",
		Title = "STORE IT",
		Text = "Use a chamber's transfer terminal to move the anomaly into containment.",
		Done = function(f: Facts)
			return f.Stored
		end,
	},
	{
		Id = "Income",
		Title = "EARN RESEARCH CREDITS",
		Text = "Contained anomalies produce research. Wait for your first income payment.",
		Done = function(f: Facts)
			return f.IncomePaid
		end,
	},
	{
		Id = "Maintain",
		Title = "MAINTAIN THE CHAMBER",
		Text = "Chambers need care. When a maintenance warning appears, use the device it names.",
		Done = function(f: Facts)
			return f.Maintained
		end,
	},
	{
		Id = "Shop",
		Title = "VISIT THE EQUIPMENT SHOP",
		Text = "Spend credits on upgrades at the equipment terminal in your storage room.",
		Done = function(f: Facts)
			return f.NearShop
		end,
	},
} :: { Step })

Tutorial.Count = #Tutorial.Steps

-- The step after moving past every completed step from `step` (1-based;
-- Count + 1 means finished). Also returns the steps entered on the way.
function Tutorial.advance(step: number, facts: Facts): (number, { string })
	local entered = {}
	local current = math.clamp(step, 1, Tutorial.Count + 1)
	local first = true
	while current <= Tutorial.Count do
		local def = Tutorial.Steps[current]
		-- Only the step the player is on uses the time already spent there.
		local f = if first then facts else table.clone(facts)
		if not first then
			f.SecondsInStep = 0
		end
		if not def.Done(f) then
			break
		end
		current += 1
		first = false
		if current <= Tutorial.Count then
			table.insert(entered, Tutorial.Steps[current].Id)
		end
	end
	return current, entered
end

function Tutorial.isFinished(step: number): boolean
	return step > Tutorial.Count
end

return Tutorial
