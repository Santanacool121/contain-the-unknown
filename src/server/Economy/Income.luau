--!strict
-- Research income from contained anomalies. Pure, unit-tested.
--
-- A chamber earns Income[AnomalyKey] credits per minute, multiplied by its
-- stability / 100. Only State == "Contained" earns: empty, breached chambers (and
-- so escaped anomalies) earn nothing. Payment is scheduled (EconomyService pays every
-- IncomeInterval seconds), and fractions are carried over so nothing is lost to
-- rounding and nothing is paid twice.

export type ChamberLike = {
	State: string,
	AnomalyKey: string?,
	Stability: number,
}

export type Config = {
	Income: { [string]: number },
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

-- Sum over chambers.
function Income.totalPerMinute(chambers: { ChamberLike }, config: Config): number
	local total = 0
	for _, chamber in chambers do
		total += Income.ratePerMinute(chamber, config)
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
