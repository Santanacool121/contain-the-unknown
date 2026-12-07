--!nonstrict
-- Test entry point. From the repository root:  lune run tests/run
-- Builds the place with Rojo, then runs every spec in tests/specs.
-- Exits with code 1 if any test fails.

local fs = require("@lune/fs")
local process = require("@lune/process")

local Runtime = require("./harness/Runtime")
local Test = require("./harness/Test")

local filter = process.args[1]

print("Building place with Rojo...")
Runtime.buildPlace()

local specs = {}
for _, name in fs.readDir("tests/specs") do
	if string.match(name, "%.spec%.luau$") and (filter == nil or string.find(name, filter, 1, true)) then
		table.insert(specs, name)
	end
end
table.sort(specs)

for _, name in specs do
	print("\n" .. name)
	local spec = require("./specs/" .. string.gsub(name, "%.luau$", ""))
	spec({ Runtime = Runtime, Test = Test })
end

print(string.format("\n%d passed, %d failed", Test.passed, Test.failed))
if Test.failed > 0 then
	for _, failure in Test.failures do
		print("  FAIL  " .. failure.name)
	end
	process.exit(1)
end
