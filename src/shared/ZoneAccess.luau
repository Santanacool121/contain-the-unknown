--!strict
-- Which exploration zones a player may enter (Phase 7A). Pure and shared: the
-- server decides (ResearchService:CanEnterZone), the client shows the same rules
-- in the terminal. Requirements are all optional and all must be met:
--   Rank:        research rank index (EconomyConfig.Ranks, 1 = Research Assistant)
--   Discoveries: number of species discovered
--   Equipment:   an upgrade id the player must own (e.g. "ImprovedScanner")
--   Upgrades:    further upgrade ids that must all be owned (Phase 7C; facility
--                upgrades like "ReinforcedContainment" count wherever the player is)
-- Built = false marks a zone that is planned but not in the game yet: it is listed
-- (with its requirements) but can never be entered.

local EconomyConfig = require(script.Parent.Economy.EconomyConfig)

export type Requirements = { Rank: number?, Discoveries: number?, Equipment: string?, Upgrades: { string }? }

export type Zone = {
	Id: string,
	DisplayName: string,
	Description: string,
	Built: boolean,
	Requires: Requirements,
}

export type Progress = {
	Rank: number,
	Discovered: number,
	Owned: { [string]: boolean },
}

export type Missing = { Kind: string, Need: any, Have: any }

local ZoneAccess = {}

ZoneAccess.Zones = table.freeze({
	table.freeze({
		Id = "Blackwood",
		DisplayName = "Blackwood Exclusion Zone",
		Description = "Fogbound forest beyond the hub gate. Open to every researcher.",
		Built = true,
		Requires = table.freeze({}),
	}),
	table.freeze({
		Id = "HollowMines",
		DisplayName = "The Hollow Mines",
		Description = "Abandoned crystal mine under the ridge, reached by the lift in the hub's east corner.",
		Built = true, -- Phase 7B
		Requires = table.freeze({ Rank = 3, Discoveries = 3, Equipment = "ImprovedScanner" }),
	}),
	table.freeze({
		Id = "SiteZero",
		DisplayName = "Site Zero",
		Description = "The abandoned original research facility, reached by the service elevator in the hub's west corner. Whatever started all this is still inside.",
		Built = true, -- Phase 7C
		Requires = table.freeze({
			Rank = 5,
			Discoveries = 6,
			Equipment = "AdvancedScanner",
			Upgrades = table.freeze({ "ReinforcedContainment" }),
		}),
	}),
} :: { Zone })

function ZoneAccess.get(id: string): Zone?
	for _, zone in ZoneAccess.Zones do
		if zone.Id == id then
			return zone
		end
	end
	return nil
end

-- What `progress` still lacks for `zone` (empty when all requirements are met).
function ZoneAccess.missing(zone: Zone, progress: Progress): { Missing }
	local out: { Missing } = {}
	local r = zone.Requires
	if r.Rank and progress.Rank < r.Rank then
		table.insert(out, { Kind = "Rank", Need = r.Rank, Have = progress.Rank })
	end
	if r.Discoveries and progress.Discovered < r.Discoveries then
		table.insert(out, { Kind = "Discoveries", Need = r.Discoveries, Have = progress.Discovered })
	end
	if r.Equipment and not progress.Owned[r.Equipment] then
		table.insert(out, { Kind = "Equipment", Need = r.Equipment, Have = false })
	end
	for _, id in r.Upgrades or {} do
		if not progress.Owned[id] then
			table.insert(out, { Kind = "Equipment", Need = id, Have = false })
		end
	end
	return out
end

-- One readable line per missing requirement, e.g. "Rank: Field Investigator
-- (you are Junior Researcher)". Used by the server's denial message and the terminal.
function ZoneAccess.describe(missing: { Missing }): { string }
	local lines = {}
	for _, m in missing do
		if m.Kind == "Rank" then
			local need, have = EconomyConfig.Ranks[m.Need], EconomyConfig.Ranks[m.Have]
			table.insert(
				lines,
				`Rank: {if need then need.Name else m.Need} (you are {if have then have.Name else m.Have})`
			)
		elseif m.Kind == "Discoveries" then
			table.insert(lines, `Species discovered: {m.Need} (you have {m.Have})`)
		elseif m.Kind == "Equipment" then
			local upgrade = EconomyConfig.upgrade(m.Need)
			table.insert(lines, `Equipment: {if upgrade then upgrade.Name else tostring(m.Need)} (not owned)`)
		end
	end
	return lines
end

-- (allowed, reason): reason is "UnknownZone", "NotBuilt" or "Requirements".
function ZoneAccess.canEnter(id: string, progress: Progress): (boolean, string?)
	local zone = ZoneAccess.get(id)
	if zone == nil then
		return false, "UnknownZone"
	end
	if #ZoneAccess.missing(zone, progress) > 0 then
		return false, "Requirements"
	end
	if not zone.Built then
		return false, "NotBuilt"
	end
	return true
end

return ZoneAccess
