--!nonstrict
-- Facility ownership rules (server/Facilities/FacilityRegistry).
-- Owners are plain tables here; in the game they are Player instances.

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local FacilityRegistry = rt:require("ServerScriptService.Server.Facilities.FacilityRegistry")

	local function players(n)
		local list = {}
		for i = 1, n do
			list[i] = { Name = "Player" .. i }
		end
		return list
	end

	Test.describe("FacilityRegistry", function()
		Test.it("assigns the lowest free facility, one per player", function()
			local r = FacilityRegistry.new({ 3, 1, 2 })
			local p = players(3)
			Test.eq(r:Assign(p[1]), 1)
			Test.eq(r:Assign(p[2]), 2)
			Test.eq(r:Assign(p[3]), 3)
		end)

		Test.it("returns the same facility when a player is assigned twice", function()
			local r = FacilityRegistry.new({ 1, 2 })
			local p = players(1)[1]
			local first, isNew = r:Assign(p)
			local again, isNewAgain = r:Assign(p)
			Test.eq(first, 1)
			Test.eq(isNew, true)
			Test.eq(again, 1)
			Test.eq(isNewAgain, false)
			Test.eq(r:FreeCount(), 1, "only one facility taken")
		end)

		Test.it("never gives one facility to two players (8 players, 8 plots)", function()
			local ids = { 1, 2, 3, 4, 5, 6, 7, 8 }
			local r = FacilityRegistry.new(ids)
			local seen = {}
			for _, p in players(8) do
				local id = r:Assign(p)
				Test.truthy(id, "every player gets a facility")
				Test.falsy(seen[id], `facility {id} assigned twice`)
				seen[id] = true
			end
			Test.eq(#r:Check(), 0, "invariants")
		end)

		Test.it("returns nil when the server is over capacity", function()
			local r = FacilityRegistry.new({ 1, 2 })
			local p = players(3)
			r:Assign(p[1])
			r:Assign(p[2])
			Test.eq(r:Assign(p[3]), nil)
			Test.eq(r:GetId(p[3]), nil)
		end)

		Test.it("frees a facility on release and reuses the lowest free id", function()
			local r = FacilityRegistry.new({ 1, 2, 3 })
			local p = players(4)
			r:Assign(p[1])
			r:Assign(p[2])
			r:Assign(p[3])
			Test.eq(r:Release(p[2]), 2)
			Test.eq(r:GetOwner(2), nil)
			Test.eq(r:Assign(p[4]), 2, "next player gets the freed facility")
			Test.eq(r:Release(p[2]), nil, "releasing twice does nothing")
			Test.eq(#r:Check(), 0, "invariants")
		end)

		Test.it("checks ownership safely for untrusted ids", function()
			local r = FacilityRegistry.new({ 1, 2 })
			local a, b = table.unpack(players(2))
			r:Assign(a)
			r:Assign(b)
			Test.eq(r:IsOwner(a, 1), true)
			Test.eq(r:IsOwner(a, 2), false, "not someone else's")
			Test.eq(r:IsOwner(a, "1"), false, "string id")
			Test.eq(r:IsOwner(a, 0 / 0), false, "NaN id")
			Test.eq(r:IsOwner(a, 99), false, "unknown id")
			Test.eq(r:IsOwner(nil, 1), false, "no player")
			Test.eq(r:Has(1), true)
			Test.eq(r:Has(9), false)
			Test.eq(r:Has("1"), false)
		end)

		Test.it("rejects duplicate facility ids", function()
			Test.errors(function()
				FacilityRegistry.new({ 1, 1 })
			end)
		end)
	end)
end
