--!nonstrict
-- Phase 7F: private alpha safety and save durability.
--   Early saves after an archive transfer (Data/PrioritySave), the live alpha safety
--   rules (debug hooks Studio-only, ALPHA store, no production store, 8 players).

local SERVER = "ServerScriptService.Server"

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local PrioritySave = rt:require(SERVER .. ".Data.PrioritySave")
	local DataConfig = rt:require(SERVER .. ".Data.DataConfig")
	local StoreChoice = rt:require(SERVER .. ".Data.StoreChoice")
	local DebugAccess = rt:require(SERVER .. ".Util.DebugAccess")
	local Config = rt:require("ReplicatedStorage.Shared.Config")
	local fs = require("@lune/fs")

	local CFG = { Delay = 5, MinInterval = 30, MinBudget = 20 }

	Test.describe("Early saves (PrioritySave)", function()
		Test.it("saves a few seconds after the request, once", function()
			local s = PrioritySave.new(CFG)
			Test.eq(s:Request("P", 100), 105)
			Test.eq(#s:Due(104, 100), 0, "not yet")
			local due = s:Due(105, 100)
			Test.eq(#due, 1)
			Test.eq(due[1], "P")
			Test.eq(#s:Due(106, 100), 0, "only once")
		end)

		Test.it("batches requests and spaces saves by MinInterval", function()
			local s = PrioritySave.new(CFG)
			s:Request("P", 0)
			s:Request("P", 2) -- a second archive before the save: still due at 5
			Test.eq(#s:Due(5, 100), 1)
			Test.eq(s:Request("P", 6), 35, "next one waits for the interval")
			Test.eq(#s:Due(20, 100), 0)
			Test.eq(#s:Due(35, 100), 1)
		end)

		Test.it("waits while the DataStore budget is low, never dropping the request", function()
			local s = PrioritySave.new(CFG)
			s:Request("P", 0)
			Test.eq(#s:Due(10, 5), 0, "low budget")
			Test.truthy(s:IsPending("P"))
			Test.eq(#s:Due(11, 50), 1, "served when the budget recovers")
		end)

		Test.it("an autosave covers a pending request; leaving forgets it", function()
			local s = PrioritySave.new(CFG)
			s:Request("P", 0)
			s:Saved("P")
			Test.falsy(s:IsPending("P"))
			Test.eq(#s:Due(10, 100), 0)
			s:Request("Q", 0)
			s:Forget("Q")
			Test.eq(#s:Due(10, 100), 0)
		end)

		Test.it("stays well inside the write budget with 8 busy players", function()
			local c = DataConfig.PrioritySave
			local perMinute = 8 * 60 / c.MinInterval + 8 * 60 / DataConfig.AutosaveInterval
			Test.truthy(perMinute <= 30, `{perMinute} writes a minute`)
			Test.truthy(perMinute < (60 + 10 * 8) / 2, "under half the UpdateAsync budget")
		end)

		Test.it("an archive transfer asks for an early save", function()
			local src = fs.readFile("src/server/Services/CaptureService.luau")
			Test.truthy(string.find(src, 'DataService:RequestSave(player, "Archive")', 1, true))
			local data = fs.readFile("src/server/Services/DataService.luau")
			Test.truthy(string.find(data, "task.spawn(earlySaves)", 1, true), "early-save loop started")
			Test.truthy(string.find(data, "while profile.Saving", 1, true), "saves never overlap")
		end)
	end)

	Test.describe("Private alpha safety", function()
		Test.it("debug hooks exist only in Studio", function()
			Test.falsy(DebugAccess.allowed(false, true), "a live server never")
			Test.falsy(DebugAccess.allowed(true, false))
			Test.truthy(DebugAccess.allowed(true, true))
			-- Every server file that creates a debug hook goes through DebugAccess.
			for _, dir in { "src/server/Services", "src/server/Events" } do
				if fs.isDir(dir) then
					for _, name in fs.readDir(dir) do
						local src = fs.readFile(dir .. "/" .. name)
						if string.find(src, 'Debug"', 1, true) and string.find(src, "BindableFunction", 1, true) then
							Test.truthy(string.find(src, "DebugAccess.enabled()", 1, true), name .. " gated")
						end
					end
				end
			end
		end)

		Test.it("live alpha servers use the ALPHA store; production stays unreachable", function()
			local names = DataConfig.StoreNames
			Test.eq(StoreChoice.name(false, 1234, names, DataConfig.ProductionPlaceIds), names.Alpha)
			Test.eq(#DataConfig.ProductionPlaceIds, 0)
			Test.eq(StoreChoice.name(true, 1234, names, DataConfig.ProductionPlaceIds), names.Development)
		end)

		Test.it("is designed for 8 players per server", function()
			Test.eq(Config.MAX_PLAYERS, 8)
		end)
	end)
end
