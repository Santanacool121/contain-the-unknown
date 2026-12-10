--!strict
-- Research income from contained anomalies. Pure, unit-tested.
--
-- A chamber earns Income[AnomalyKey] credits per minute, multiplied by its
-- stability / 100. Only State == "Contained" earns: empty, breached chambers (and
-- so escaped anomalies) earn nothing. Payment is scheduled (EconomyService pays every
-- IncomeInterval seconds), and fractions are carried over so nothing is lost to
-- rounding and nothing is paid twice.
--
-- Phase 7E: duplicate research and Applied Research. Within one facility the n-th
-- contained specimen of a species earns DuplicateFactor^(n-1) of its rate (the
-- best-paying specimen counts first), and the total is raised by the owner's
-- research bonus (capped at MaxResearchBonus). `rates` is the one place both are
-- applied: payouts and the dashboard use it, so they always agree.

export type ChamberLike = {
	State: string,
	AnomalyKey: string?,
	Stability: number,
}

export type Config = {
	Income: { [string]: number },
	DuplicateFactor: number?,
	MaxResearchBonus: number?,
}

export type Rate = {
	Base: number, -- rate x stability, before the multipliers
	Multiplier: number, -- duplicate factor x (1 + research bonus)
	Duplicate: number, -- 1 for the first specimen of its species, then 0.5, 0.25...
	Rate: number, -- credits per minute actually earned
}

local Income = {}
Income.__index = Income

-- Credits per minute a chamber earns right now.
function Income.ratePerMinute(chamber: ChamberLike, config: Config): number
	if chamber.State ~= "Contained" or chamber.AnomalyKey == nil then
		return 0
	end
	local base = config.Income[chamber.AnomalyKey :: string]
	if base == nil then
		return 0
	end
	local stability = math.clamp(chamber.Stability, 0, 100)
	return base * stability / 100
end

-- Research bonus actually applied: clamped to 0..MaxResearchBonus.
function Income.bonusOf(bonus: number?, config: Config): number
	local b = bonus or 0
	if b ~= b then
		return 0
	end
	return math.clamp(b, 0, config.MaxResearchBonus or 0)
end

-- Per-chamber rates (same order as `chambers`) with duplicate research and the
-- research bonus applied. Ties (same species, same base rate) keep chamber order.
function Income.rates(chambers: { ChamberLike }, config: Config, bonus: number?): { Rate }
	local out: { Rate } = {}
	local factor = config.DuplicateFactor or 1
	local boost = 1 + Income.bonusOf(bonus, config)
	local bySpecies: { [string]: { number } } = {}
	for i, chamber in chambers do
		local base = Income.ratePerMinute(chamber, config)
		out[i] = { Base = base, Multiplier = 0, Duplicate = 1, Rate = 0 }
		if base > 0 then
			local key = chamber.AnomalyKey :: string
			bySpecies[key] = bySpecies[key] or {}
			table.insert(bySpecies[key], i)
		end
	end
	for _, list in bySpecies do
		table.sort(list, function(a, b)
			if out[a].Base ~= out[b].Base then
				return out[a].Base > out[b].Base
			end
			return a < b
		end)
		for n, i in list do
			out[i].Duplicate = factor ^ (n - 1)
		end
	end
	for _, r in out do
		if r.Base > 0 then
			r.Multiplier = r.Duplicate * boost
			r.Rate = r.Base * r.Multiplier
		end
	end
	return out
end

-- Sum over one facility's chambers (duplicates and bonus applied).
function Income.totalPerMinute(chambers: { ChamberLike }, config: Config, bonus: number?): number
	local total = 0
	for _, r in Income.rates(chambers, config, bonus) do
		total += r.Rate
	end
	return total
end

export type Accumulator = typeof(setmetatable({} :: { _carry: { [any]: number } }, Income))

function Income.new(): Accumulator
	return setmetatable({ _carry = {} }, Income)
end

-- Adds `perMinute * seconds / 60` for `key` and returns the whole credits to pay now.
function Income.Accrue(self: Accumulator, key: any, perMinute: number, seconds: number): number
	if perMinute <= 0 or seconds <= 0 then
		return 0
	end
	local total = (self._carry[key] or 0) + perMinute * seconds / 60
	local whole = math.floor(total)
	self._carry[key] = total - whole
	return whole
end

function Income.Forget(self: Accumulator, key: any)
	self._carry[key] = nil
end

return Income
