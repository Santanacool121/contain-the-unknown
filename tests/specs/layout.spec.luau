--!nonstrict
-- Layout validation (server/World/LayoutValidator) on the real layouts and on broken copies.

local roblox = require("@lune/roblox")
local Vector2, Vector3 = roblox.Vector2, roblox.Vector3

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in t do
		out[k] = deepCopy(v)
	end
	return out
end

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local World = "ServerScriptService.Server.World."
	local LayoutValidator = rt:require(World .. "LayoutValidator")
	local WorldLayout = rt:require(World .. "WorldLayout")
	local FacilityLayout = rt:require(World .. "FacilityLayout")

	Test.describe("LayoutValidator", function()
		Test.it("accepts the current world and facility layouts", function()
			local problems = LayoutValidator.check(WorldLayout, FacilityLayout, 8)
			Test.eq(#problems, 0, table.concat(problems, "; "))
		end)

		Test.it("detects overlapping plots", function()
			local world = deepCopy(WorldLayout)
			world.Plots[2].Position = world.Plots[1].Position + Vector3.new(0, 0, 30)
			local problems = LayoutValidator.check(world, FacilityLayout, 8)
			Test.truthy(#problems > 0, "expected a problem")
		end)

		Test.it("detects a plot on the avenue", function()
			local world = deepCopy(WorldLayout)
			world.Plots[1].Position = Vector3.new(0, 0, -70)
			Test.truthy(#LayoutValidator.check(world, FacilityLayout) > 0, "expected a problem")
		end)

		Test.it("detects overlapping rooms and rooms outside the plot", function()
			local facility = deepCopy(FacilityLayout)
			facility.Rooms[2].Center = facility.Rooms[1].Center
			Test.truthy(#LayoutValidator.check(WorldLayout, facility) > 0, "overlap")
			local outside = deepCopy(FacilityLayout)
			outside.Rooms[1].Center = Vector2.new(0, 59)
			Test.truthy(#LayoutValidator.check(WorldLayout, outside) > 0, "outside")
		end)

		Test.it("detects expansion chambers outside their bay or overlapping", function()
			local facility = deepCopy(FacilityLayout)
			facility.ExpansionChambers.C.Center = Vector2.new(-25, 20)
			Test.truthy(#LayoutValidator.check(WorldLayout, facility) > 0, "outside bay")
			local overlap = deepCopy(FacilityLayout)
			overlap.ExpansionChambers.D.Center = overlap.ExpansionChambers.C.Center
			Test.truthy(#LayoutValidator.check(WorldLayout, overlap) > 0, "overlap")
			local unknown = deepCopy(FacilityLayout)
			unknown.ExpansionChambers.C.Bay = "Nowhere"
			Test.truthy(#LayoutValidator.check(WorldLayout, unknown) > 0, "unknown bay")
		end)

		Test.it("detects the wrong number of plots", function()
			Test.truthy(#LayoutValidator.check(WorldLayout, FacilityLayout, 6) > 0, "expected a problem")
		end)
	end)
end
