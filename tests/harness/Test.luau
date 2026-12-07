--!nonstrict
-- Minimal test framework: describe/it blocks and a few assertions.

local Test = {
	passed = 0,
	failed = 0,
	failures = {},
}

local currentGroup = ""

function Test.describe(name, fn)
	local previous = currentGroup
	currentGroup = if previous == "" then name else previous .. " > " .. name
	fn()
	currentGroup = previous
end

function Test.it(name, fn)
	local full = if currentGroup == "" then name else currentGroup .. " > " .. name
	local ok, err = xpcall(fn, function(e)
		return tostring(e)
	end)
	if ok then
		Test.passed += 1
		print("  PASS  " .. full)
	else
		Test.failed += 1
		table.insert(Test.failures, { name = full, err = err })
		print("  FAIL  " .. full .. "\n        " .. err)
	end
end

local function describeValue(v)
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

function Test.eq(actual, expected, message)
	if actual ~= expected then
		error(
			string.format(
				"%sexpected %s, got %s",
				if message then message .. ": " else "",
				describeValue(expected),
				describeValue(actual)
			),
			2
		)
	end
end

function Test.truthy(value, message)
	if not value then
		error((message or "expected a truthy value") .. ", got " .. describeValue(value), 2)
	end
end

function Test.falsy(value, message)
	if value then
		error((message or "expected a falsy value") .. ", got " .. describeValue(value), 2)
	end
end

function Test.lessOrEqual(actual, limit, message)
	if actual > limit then
		error(
			string.format(
				"%s%s is above the limit %s",
				if message then message .. ": " else "",
				tostring(actual),
				tostring(limit)
			),
			2
		)
	end
end

function Test.errors(fn, message)
	local ok = pcall(fn)
	if ok then
		error(message or "expected an error", 2)
	end
end

return Test
