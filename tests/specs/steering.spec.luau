--!nonstrict
-- Obstacle avoidance (Anomalies/Steering) with a fake probe.

local Vector3 = require("@lune/roblox").Vector3

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local Steering = rt:require("ServerScriptService.Server.Anomalies.Steering")

	-- A wall: anything whose end point lies in the box x in [-3,3], z in [-12,-4] is blocked.
	local probes = 0
	local function wall(origin, displacement)
		probes += 1
		local e = origin + displacement
		local mid = origin + displacement / 2
		local function inside(p)
			return p.X > -3 and p.X < 3 and p.Z < -4 and p.Z > -12
		end
		return inside(e) or inside(mid)
	end
	local function open()
		probes += 1
		return false
	end

	Test.describe("Steering", function()
		Test.it("goes straight when the way is clear (one probe)", function()
			probes = 0
			local target = Vector3.new(0, 2, -30)
			local p, detoured = Steering.steer(Vector3.new(0, 2, 0), target, open, {})
			Test.eq(p, target, "target unchanged")
			Test.eq(detoured, false, "no detour")
			Test.eq(probes, 1, "single probe")
		end)

		Test.it("detours around a blocking obstacle", function()
			local memory = {}
			local p, detoured = Steering.steer(Vector3.new(0, 2, 0), Vector3.new(0, 2, -30), wall, memory)
			Test.eq(detoured, true, "detoured")
			Test.truthy(math.abs(p.X) >= 3, "waypoint beside the wall, got x=" .. p.X)
			Test.eq(p.Y, 2, "keeps the target height")
			Test.truthy(memory.SteerSide ~= nil, "remembers the side")
		end)

		Test.it("keeps turning to the side that worked last", function()
			local memory = { SteerSide = -1 }
			local p = Steering.steer(Vector3.new(0, 2, 0), Vector3.new(0, 2, -30), wall, memory)
			Test.eq(memory.SteerSide, -1, "same side")
			Test.truthy(p.X < 0, "turned to the remembered side")
		end)

		Test.it("holds position when boxed in, with a bounded number of probes", function()
			probes = 0
			local function boxed()
				probes += 1
				return true
			end
			local from = Vector3.new(5, 2, 5)
			local p = Steering.steer(from, Vector3.new(5, 2, -30), boxed, {})
			Test.eq(p, from, "stays put")
			Test.eq(probes, 1 + 2 * #Steering.ANGLES, "probe budget")
		end)

		Test.it("ignores targets that are already reached", function()
			local target = Vector3.new(0.3, 2, 0.2)
			Test.eq(Steering.steer(Vector3.new(0, 2, 0), target, wall, {}), target, "close target")
		end)
	end)
end
