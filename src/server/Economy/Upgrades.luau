--!strict
-- Equipment and facility upgrades: purchase rules and the combined effect of what a
-- player owns. Pure (works on a Ledger and the catalog), unit-tested.
--
--   * each upgrade is bought once; unknown ids, repeats, missing prerequisites and
--     insufficient funds are refused before any credits move
--   * upgrades can only be bought at the player's own facility (shop terminal), and
--     facility upgrades need a facility
--   * scanner bonuses do not stack: the best owned ChannelMultiplier applies
--   * saved with the profile (Phase 6): Restore on join, Clear when the player leaves

local Ledger = require(script.Parent.Ledger)

export type Context = {
	HasFacility: boolean, -- the player owns a facility
	AtFacility: boolean, -- the player is inside it
}

export type Effects = {
	ChannelMultiplier: number,
	Capacity: number?,
	DecayMultiplier: number,
	NeedIntervalMultiplier: { [string]: number },
	NeedDecayMultiplier: { [string]: number },
	DisruptionMultiplier: number,
	ResearchBonus: number, -- Phase 7E: summed Applied Research levels (Income caps it)
	RangeMultiplier: number, -- Phase 7E: capture range x this for RangeRarities
	RangeRarities: { string },
	Slots: { string },
	Owned: { [string]: boolean },
}

local Upgrades = {}
Upgrades.__index = Upgrades

export type Upgrades = typeof(setmetatable(
	{} :: {
		Catalog: { any },
		Ledger: Ledger.Ledger,
		_owned: { [any]: { [string]: boolean } },
	},
	Upgrades
))

function Upgrades.new(catalog: { any }, ledger: Ledger.Ledger): Upgrades
	return setmetatable({ Catalog = catalog, Ledger = ledger, _owned = {} }, Upgrades)
end

function Upgrades.Find(self: Upgrades, id: any): any
	if typeof(id) ~= "string" then
		return nil
	end
	for _, upgrade in self.Catalog do
		if upgrade.Id == id then
			return upgrade
		end
	end
	return nil
end

function Upgrades.Owns(self: Upgrades, key: any, id: string): boolean
	local owned = self._owned[key]
	return owned ~= nil and owned[id] == true
end

-- Ids the player owns, in catalog order.
function Upgrades.Owned(self: Upgrades, key: any): { string }
	local list = {}
	for _, upgrade in self.Catalog do
		if self:Owns(key, upgrade.Id) then
			table.insert(list, upgrade.Id)
		end
	end
	return list
end

-- Reasons: UnknownUpgrade, AlreadyOwned, RequiresUpgrade, NoFacility, NotAtFacility,
-- NoAccount, InsufficientFunds.
function Upgrades.CanBuy(self: Upgrades, key: any, id: any, context: Context): (boolean, string?)
	local upgrade = self:Find(id)
	if upgrade == nil then
		return false, "UnknownUpgrade"
	end
	if self:Owns(key, upgrade.Id) then
		return false, "AlreadyOwned"
	end
	if upgrade.Requires and not self:Owns(key, upgrade.Requires) then
		return false, "RequiresUpgrade"
	end
	if not context.HasFacility then
		return false, "NoFacility"
	end
	if not context.AtFacility then
		return false, "NotAtFacility"
	end
	if not self.Ledger:IsOpen(key) then
		return false, "NoAccount"
	end
	if not self.Ledger:CanAfford(key, upgrade.Price) then
		return false, "InsufficientFunds"
	end
	return true
end

-- Debits the price and records ownership. Returns the upgrade, or nil and a reason.
function Upgrades.Buy(self: Upgrades, key: any, id: any, context: Context, now: number): (any, string?)
	local ok, reason = self:CanBuy(key, id, context)
	if not ok then
		return nil, reason
	end
	local upgrade = self:Find(id)
	local paid, payReason = self.Ledger:Debit(key, upgrade.Price, "Upgrade:" .. upgrade.Id, now)
	if not paid then
		return nil, payReason
	end
	local owned = self._owned[key]
	if owned == nil then
		owned = {}
		self._owned[key] = owned
	end
	owned[upgrade.Id] = true
	return upgrade
end

-- Combined effect of everything the player owns.
function Upgrades.Effects(self: Upgrades, key: any): Effects
	local effects: Effects = {
		ChannelMultiplier = 1,
		Capacity = nil,
		DecayMultiplier = 1,
		NeedIntervalMultiplier = {},
		NeedDecayMultiplier = {},
		DisruptionMultiplier = 1,
		ResearchBonus = 0,
		RangeMultiplier = 1,
		RangeRarities = {},
		Slots = {},
		Owned = {},
	}
	for _, upgrade in self.Catalog do
		if not self:Owns(key, upgrade.Id) then
			continue
		end
		effects.Owned[upgrade.Id] = true
		if upgrade.ChannelMultiplier then
			effects.ChannelMultiplier = math.min(effects.ChannelMultiplier, upgrade.ChannelMultiplier) -- best, not stacked
		end
		if upgrade.Capacity then
			effects.Capacity = math.max(effects.Capacity or 0, upgrade.Capacity)
		end
		if upgrade.DecayMultiplier then
			effects.DecayMultiplier *= upgrade.DecayMultiplier
		end
		if upgrade.DisruptionMultiplier then
			effects.DisruptionMultiplier *= upgrade.DisruptionMultiplier
		end
		for anomalyKey, m in upgrade.NeedIntervalMultiplier or {} do
			effects.NeedIntervalMultiplier[anomalyKey] = (effects.NeedIntervalMultiplier[anomalyKey] or 1) * m
		end
		for anomalyKey, m in upgrade.NeedDecayMultiplier or {} do
			effects.NeedDecayMultiplier[anomalyKey] = (effects.NeedDecayMultiplier[anomalyKey] or 1) * m
		end
		if upgrade.NeedIntervalAll then
			effects.NeedIntervalMultiplier["*"] = (effects.NeedIntervalMultiplier["*"] or 1) * upgrade.NeedIntervalAll
		end
		if upgrade.ResearchBonus then
			effects.ResearchBonus += upgrade.ResearchBonus
		end
		if upgrade.RangeMultiplier and upgrade.RangeMultiplier > effects.RangeMultiplier then
			effects.RangeMultiplier = upgrade.RangeMultiplier
			effects.RangeRarities = table.clone(upgrade.RangeRarities or {})
		end
		if upgrade.Slot then
			table.insert(effects.Slots, upgrade.Slot)
		end
	end
	return effects
end

-- A returning player's purchases (ids from the validated profile). Unknown ids are
-- ignored; nothing is charged.
function Upgrades.Restore(self: Upgrades, key: any, ids: { string })
	local owned = {}
	for _, id in ids do
		if self:Find(id) then
			owned[id] = true
		end
	end
	self._owned[key] = owned
end

-- Player left: their purchases are forgotten by this server (the profile keeps them).
function Upgrades.Clear(self: Upgrades, key: any)
	self._owned[key] = nil
end

return Upgrades
