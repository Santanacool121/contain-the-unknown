--!nonstrict
-- Start-up lifecycle (shared/Loader): order, isolation of failures, yield detection.

local roblox = require("@lune/roblox")
local Instance = roblox.Instance

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test

	local function folderWith(rt, sources)
		local folder = Instance.new("Folder")
		for name, source in sources do
			local module = Instance.new("ModuleScript")
			module.Name = name
			module.Source = source
			module.Parent = folder
		end
		folder.Parent = rt.game:GetService("ReplicatedStorage")
		return folder
	end

	Test.describe("Loader", function()
		Test.it("runs Init in priority order, then Start", function()
			local rt = Runtime.new()
			local Loader = rt:require("ReplicatedStorage.Shared.Loader")
			_G.order = {}
			local folder = folderWith(rt, {
				A = "return { Init = function() table.insert(_G.order, 'A') end }",
				B = "return { Priority = 1, Init = function() table.insert(_G.order, 'B') end }",
				C = "return { Init = function(_, reg) assert(reg.A and reg.B) table.insert(_G.order, 'C') end }",
			})
			local registry, ok = Loader.Run(folder, "Test")
			Test.eq(ok, true)
			Test.eq(table.concat(_G.order, ","), "B,A,C", "Priority first, then name")
			Test.truthy(registry.A and registry.B and registry.C, "registry")
		end)

		Test.it("reports a failing module but still starts the others", function()
			local rt = Runtime.new()
			local Loader = rt:require("ReplicatedStorage.Shared.Loader")
			_G.started = false
			local folder = folderWith(rt, {
				Bad = "return { Init = function() error('boom') end }",
				Good = "return { Start = function() _G.started = true end }",
			})
			local _, ok = Loader.Run(folder, "Test")
			Test.eq(ok, false, "overall result")
			Test.eq(_G.started, true, "good module started")
			Test.truthy(#rt:logsMatching("Bad:Init failed") > 0, "failure logged")
		end)

		Test.it("treats a yielding Init as an error", function()
			local rt = Runtime.new()
			local Loader = rt:require("ReplicatedStorage.Shared.Loader")
			local folder = folderWith(rt, {
				Slow = "return { Init = function() coroutine.yield() end }",
			})
			local _, ok = Loader.Run(folder, "Test")
			Test.eq(ok, false)
			Test.truthy(#rt:logsMatching("Init yielded") > 0, "yield logged")
		end)

		Test.it("rejects a module that does not return a table", function()
			local rt = Runtime.new()
			local Loader = rt:require("ReplicatedStorage.Shared.Loader")
			local folder = folderWith(rt, { Weird = "return 42" })
			local _, ok = Loader.Run(folder, "Test")
			Test.eq(ok, false)
		end)
	end)
end
