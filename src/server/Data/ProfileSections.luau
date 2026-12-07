--!strict
-- Moves a profile in and out of the pure game managers. Pure (no engine calls), so
-- a full save -> leave -> rejoin -> reconstruct round trip is unit-tested.
--
--   applyAccount   on join, once the profile is loaded: balance, purchases,
--                  research progress and the captured inventory
--   applyChambers  once the player has a facility (at join, or later if they waited
--                  at HQ): contained anomalies go back into their chambers, using
--                  OfflineRules. Any free plot works: chambers are stored by slot,
--                  never by plot.
--   export         the current state as a profile (autosave / leave / shutdown).
--                  Chambers come from the facility when one is held; otherwise the
--                  saved chambers that are still waiting for a facility are kept.
--
-- A uid exists once: chambers claim their uid in the inventory store, and
-- RestoreSaved / RestoreChamber refuse uids that someone on this server holds.

local CaptureInventory = require(script.Parent.Parent.Anomalies.CaptureInventory)
local ContainmentManager = require(script.Parent.Parent.Containment.ContainmentManager)
local Ledger = require(script.Parent.Parent.Economy.Ledger)
local Progression = require(script.Parent.Parent.Economy.Progression)
local Upgrades = require(script.Parent.Parent.Economy.Upgrades)
local DataConfig = require(script.Parent.DataConfig)
local OfflineRules = require(script.Parent.OfflineRules)
local ProfileSchema = require(script.Parent.ProfileSchema)

export type Parts = {
	Ledger: Ledger.Ledger,
	Upgrades: Upgrades.Upgrades,
	Progression: Progression.Progression,
	Inventory: CaptureInventory.Inventory,
	Containment: ContainmentManager.Manager?,
}

local ProfileSections = {}

-- Opens the player's account, purchases, progression and inventory from `profile`.
-- Returns the number of inventory items restored.
function ProfileSections.applyAccount(parts: Parts, key: any, profile: { [string]: any }, now: number): number
	local economy = profile.Economy
	parts.Ledger:Open(key, now, {
		Balance = economy.Balance,
		Earned = economy.Earned,
		Spent = economy.Spent,
		Once = economy.Once,
	})
	parts.Upgrades:Restore(key, economy.Owned)
	parts.Progression:Open(key, profile.Research)
	parts.Inventory:SetCapacity(key, profile.Inventory.Capacity)
	return parts.Inventory:RestoreSaved(key, profile.Inventory.Items)
end

export type ChamberResult = {
	Restored: { string }, -- slots
	Recovered: { string }, -- slots that were breached when saved
	Kept: { [string]: any }, -- saved chambers that could not be placed yet (slot not built)
	Dropped: { string }, -- "slot: reason" (duplicates and unknown anomalies)
}

-- Puts saved anomalies back into facility `facilityId`'s chambers. Slots that are
-- not built (an expansion chamber whose upgrade has not been applied yet) are kept
-- and returned so they are saved again instead of lost.
function ProfileSections.applyChambers(
	parts: Parts,
	facilityId: number,
	chambers: { [string]: any },
	now: number
): ChamberResult
	local manager = assert(parts.Containment, "applyChambers needs the containment manager")
	local result: ChamberResult = { Restored = {}, Recovered = {}, Kept = {}, Dropped = {} }
	for _, slot in ProfileSchema.Slots do
		local saved = chambers[slot]
		if saved == nil then
			continue
		end
		local restored = OfflineRules.restore(saved, manager.Config.MaxStability)
		local item = { Uid = saved.Uid, AnomalyId = saved.AnomalyId, CapturedAt = 0 }
		local chamber, reason =
			manager:RestoreChamber(facilityId, slot, item, restored.Stability, restored.NeedActive, now)
		if chamber then
			table.insert(result.Restored, slot)
			if restored.Recovered then
				table.insert(result.Recovered, slot)
			end
		elseif reason == "UnknownChamber" then
			result.Kept[slot] = saved
		else
			table.insert(result.Dropped, `{slot}: {reason}`)
		end
	end
	return result
end

-- The saved form of the player's chambers at `facilityId`.
function ProfileSections.exportChambers(manager: ContainmentManager.Manager, facilityId: number): { [string]: any }
	local out = {}
	for _, slot in ProfileSchema.Slots do
		local saved = OfflineRules.save(manager:Get(facilityId, slot))
		if saved then
			out[slot] = saved
		end
	end
	return out
end

-- A new profile table holding the player's current state. `base` supplies the parts
-- this module does not own (Tutorial, Settings) and, when `facilityId` is nil, the
-- chambers still waiting for a facility (`pending`, default base.Chambers).
-- Returns nil when the player's account is not open (nothing safe to save).
function ProfileSections.export(
	parts: Parts,
	key: any,
	base: { [string]: any },
	facilityId: number?,
	pending: { [string]: any }?
): { [string]: any }?
	local account = parts.Ledger:Export(key)
	local research = parts.Progression:Export(key, DataConfig.MaxHelped)
	if account == nil or research == nil then
		return nil
	end
	local chambers: { [string]: any }
	if facilityId and parts.Containment then
		chambers = ProfileSections.exportChambers(parts.Containment, facilityId)
		-- A saved chamber whose slot is not built yet is still the player's.
		for slot, saved in pending or {} do
			if chambers[slot] == nil and parts.Containment:Get(facilityId, slot) == nil then
				chambers[slot] = saved
			end
		end
	else
		chambers = table.clone(pending or base.Chambers or {})
	end
	local items = {}
	for _, item in parts.Inventory:Get(key) do
		table.insert(items, { Uid = item.Uid, AnomalyId = item.AnomalyId, CapturedAt = item.CapturedAt })
	end
	return {
		Version = ProfileSchema.Version,
		SavedAt = base.SavedAt,
		SaveCount = base.SaveCount,
		Economy = {
			Balance = account.Balance,
			Earned = account.Earned,
			Spent = account.Spent,
			Once = account.Once,
			Owned = parts.Upgrades:Owned(key),
		},
		Research = research,
		Inventory = { Capacity = parts.Inventory:CapacityOf(key), Items = items },
		Chambers = chambers,
		Tutorial = table.clone(base.Tutorial),
		Settings = table.clone(base.Settings),
	}
end

return ProfileSections
