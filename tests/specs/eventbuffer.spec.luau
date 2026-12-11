--!nonstrict
-- Phase 7F live finding: the first InventoryUpdate reached the HUD but not the
-- cells panel. Shared/Net/EventBuffer holds start-up messages for every listener.

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local EventBuffer = rt:require("ReplicatedStorage.Shared.Net.EventBuffer")
	local fs = require("@lune/fs")

	Test.describe("Start-up messages reach every listener", function()
		Test.it("a message received before Open reaches a listener added later", function()
			local buffer = EventBuffer.new()
			local hud, panel = {}, {}
			buffer:Listen("InventoryUpdate", function(data)
				table.insert(hud, data)
			end)
			buffer:Receive("InventoryUpdate", "first")
			buffer:Listen("InventoryUpdate", function(data)
				table.insert(panel, data)
			end)
			Test.eq(#hud, 0)
			buffer:Open()
			Test.eq(hud[1], "first")
			Test.eq(panel[1], "first")
		end)

		Test.it("held messages keep their order and arguments, nil included", function()
			local buffer = EventBuffer.new()
			local seen = {}
			buffer:Listen("A", function(x, y, z)
				table.insert(seen, `A:{tostring(x)}:{tostring(y)}:{tostring(z)}`)
			end)
			buffer:Listen("B", function(x)
				table.insert(seen, `B:{tostring(x)}`)
			end)
			buffer:Receive("A", 1, nil, 3)
			buffer:Receive("B", 2)
			buffer:Receive("A", 4)
			buffer:Open()
			Test.eq(table.concat(seen, " "), "A:1:nil:3 B:2 A:4:nil:nil")
		end)

		Test.it("after Open messages pass straight through, once each", function()
			local buffer = EventBuffer.new()
			local count = 0
			buffer:Listen("A", function()
				count += 1
			end)
			buffer:Receive("A")
			buffer:Open()
			buffer:Open()
			buffer:Receive("A")
			Test.eq(count, 2)
			Test.truthy(buffer:IsOpen())
		end)

		Test.it("a message nobody listens to is dropped without error", function()
			local buffer = EventBuffer.new()
			buffer:Receive("Nobody", 1)
			buffer:Open()
			buffer:Receive("Nobody", 2)
			Test.truthy(buffer:IsOpen())
		end)

		Test.it("the client uses the buffer and opens it after the controllers start", function()
			local net = fs.readFile("src/client/Controllers/NetController.luau")
			Test.truthy(string.find(net, "buffer:Receive(name, ...)", 1, true) ~= nil)
			local boot = fs.readFile("src/client/init.client.luau")
			local run = string.find(boot, "Loader.Run(", 1, true)
			local open = string.find(boot, "NetController:Open()", 1, true)
			Test.truthy(run ~= nil and open ~= nil and open > run)
		end)
	end)
end
