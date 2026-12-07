--!nonstrict
-- Testing aids must never exist in a published server (server/Util/DebugAccess).

local fs = require("@lune/fs")

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local DebugAccess = rt:require("ServerScriptService.Server.Util.DebugAccess")
	local Remotes = rt:require("ReplicatedStorage.Shared.Net.Remotes")

	Test.describe("Debug tools", function()
		Test.it("are allowed only in Studio with the debug flag", function()
			Test.truthy(DebugAccess.allowed(true, true), "Studio + DEBUG")
			Test.falsy(DebugAccess.allowed(false, true), "published server")
			Test.falsy(DebugAccess.allowed(false, false), "published server, no debug")
			Test.falsy(DebugAccess.allowed(true, false), "Studio without DEBUG")
		end)

		Test.it("have no remote a client could call", function()
			for name in Remotes.Events do
				Test.falsy(string.find(string.lower(name), "debug"), name)
			end
		end)

		Test.it("are only created through DebugAccess, in ServerStorage", function()
			for _, file in { "ContainmentService", "CaptureService", "EconomyService" } do
				local source = fs.readFile(`src/server/Services/{file}.luau`)
				Test.truthy(string.find(source, "DebugAccess.enabled()", 1, true), file .. " checks DebugAccess")
				Test.falsy(string.find(source, "RunService:IsStudio()", 1, true), file .. " has no own Studio check")
			end
			local containment = fs.readFile("src/server/Services/ContainmentService.luau")
			Test.truthy(
				string.find(containment, "hook.Parent = ServerStorage", 1, true),
				"hook parented to ServerStorage"
			)
		end)
	end)
end
