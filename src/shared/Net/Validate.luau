--!strict
-- Argument checkers for remote handlers. The server must treat every value a
-- client sends as hostile: wrong type, NaN, huge strings, extra arguments.
--
-- A checker is a function (value) -> (boolean, string?) returning false and a reason
-- when the value is bad. `Validate.Args` combines checkers into a validator for a
-- whole remote call that also rejects missing or extra arguments.
--
-- Example:
--   NetService:Connect("PlaceItem", Validate.Args(Validate.String(32), Validate.Integer(1, 10)), handler)

export type Checker = (value: any) -> (boolean, string?)
export type ArgsValidator = (...any) -> (boolean, string?)

local Validate = {}

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

function Validate.Number(min: number?, max: number?): Checker
	return function(value)
		if typeof(value) ~= "number" or not isFinite(value) then
			return false, "expected a finite number"
		end
		if min ~= nil and value < min then
			return false, `number below {min}`
		end
		if max ~= nil and value > max then
			return false, `number above {max}`
		end
		return true
	end
end

function Validate.Integer(min: number?, max: number?): Checker
	local number = Validate.Number(min, max)
	return function(value)
		local ok, reason = number(value)
		if not ok then
			return false, reason
		end
		if value % 1 ~= 0 then
			return false, "expected an integer"
		end
		return true
	end
end

function Validate.String(maxLength: number): Checker
	return function(value)
		if typeof(value) ~= "string" then
			return false, "expected a string"
		end
		if #value > maxLength then
			return false, `string longer than {maxLength}`
		end
		if utf8.len(value) == nil then
			return false, "string is not valid UTF-8"
		end
		return true
	end
end

function Validate.Boolean(): Checker
	return function(value)
		if typeof(value) ~= "boolean" then
			return false, "expected a boolean"
		end
		return true
	end
end

function Validate.Vector3(maxMagnitude: number): Checker
	return function(value)
		if typeof(value) ~= "Vector3" then
			return false, "expected a Vector3"
		end
		if not (isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)) then
			return false, "Vector3 has non-finite components"
		end
		if value.Magnitude > maxMagnitude then
			return false, `Vector3 magnitude above {maxMagnitude}`
		end
		return true
	end
end

-- A direction: finite Vector3 with length close to 1.
function Validate.UnitVector3(): Checker
	return function(value)
		if typeof(value) ~= "Vector3" then
			return false, "expected a Vector3"
		end
		if not (isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)) then
			return false, "Vector3 has non-finite components"
		end
		if math.abs(value.Magnitude - 1) > 0.05 then
			return false, "expected a unit vector"
		end
		return true
	end
end

-- One of a fixed set of allowed values (strings, numbers, booleans).
function Validate.OneOf(allowed: { any }): Checker
	local lookup = {}
	for _, v in allowed do
		lookup[v] = true
	end
	return function(value)
		if lookup[value] then
			return true
		end
		return false, "value not allowed"
	end
end

-- Validator for a whole call: exactly one argument per checker, each passing.
function Validate.Args(...: Checker): ArgsValidator
	local checkers = { ... }
	local expected = #checkers
	return function(...)
		local count = select("#", ...)
		if count ~= expected then
			return false, `expected {expected} argument(s), got {count}`
		end
		for i, check in checkers do
			local ok, reason = check((select(i, ...)))
			if not ok then
				return false, `argument {i}: {reason or "invalid"}`
			end
		end
		return true
	end
end

-- Validator for a remote that takes no arguments.
Validate.NoArgs = Validate.Args()

return table.freeze(Validate)
