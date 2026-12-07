--!nonstrict
-- Builds the Blackwood Exclusion Zone and checks layout rules, navigation
-- (trails and spawn points kept clear) and performance budgets.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

-- Budgets: raise deliberately (and note why in DEVELOPMENT_LOG).
local BUDGET = {
	Parts = 800,
	Lights = 12,
	ShadowLights = 0,
}

local FLOORS = { ForestFloor = true, Pad = true, Floor = true }

-- Horizontal-ish distance from point p to a part's box (measured at the part's height).
local function distanceToPart(part, p)
	local localP = part.CFrame:PointToObjectSpace(Vector3.new(p.X, part.CFrame.Position.Y, p.Z))
	local h = part.Size / 2
	local clamped =
		Vector3.new(math.clamp(localP.X, -h.X, h.X), math.clamp(localP.Y, -h.Y, h.Y), math.clamp(localP.Z, -h.Z, h.Z))
	return (localP - clamped).Magnitude
end

local function obstacles(model)
	local list = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not FLOORS[d.Name] then
			table.insert(list, d)
		end
	end
	return list
end

local function segmentPoints(a, b, step)
	local points = {}
	local len = (b - a).Magnitude
	local n = math.max(1, math.ceil(len / step))
	for i = 0, n do
		table.insert(points, a:Lerp(b, i / n))
	end
	return points
end

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local ZoneLayout = rt:require(SERVER .. ".World.ZoneLayout")
	local ZoneBuilder = rt:require(SERVER .. ".World.ZoneBuilder")
	local LayoutValidator = rt:require(SERVER .. ".World.LayoutValidator")

	local folder = rt.game:GetService("Workspace")
	local zone = ZoneBuilder.build(folder)
	local blocking = obstacles(zone.Model)

	Test.describe("Blackwood zone", function()
		Test.it("has a valid layout", function()
			local problems = LayoutValidator.checkZone(ZoneLayout)
			Test.eq(#problems, 0, table.concat(problems, "; "))
		end)

		Test.it("validator catches a spawn point in the safe zone and duplicate ids", function()
			local bad = table.clone(ZoneLayout)
			bad.SpawnPoints = {
				{ Id = "X", Position = Vector3.new(0, 0, -660), Tags = { "Forest" } },
				{ Id = "X", Position = Vector3.new(0, 0, -800), Tags = { "Forest" } },
			}
			local problems = LayoutValidator.checkZone(bad)
			Test.truthy(#problems >= 2, "expected problems, got " .. #problems)
		end)

		Test.it("builds every site, trail, note and the checkpoint", function()
			local sites = zone.Model:FindFirstChild("Sites")
			for _, site in ZoneLayout.Sites do
				Test.truthy(sites:FindFirstChild(site.Name), site.Name)
			end
			Test.truthy(zone.Model:FindFirstChild("Checkpoint"), "checkpoint")
			Test.truthy(zone.Model:FindFirstChild("Checkpoint"):FindFirstChild("ExtractionSign"), "extraction sign")
			Test.eq(#zone.Model:FindFirstChild("Notes"):GetChildren() > 0, true, "story notes")
			Test.eq(#zone.SpawnPoints, #ZoneLayout.SpawnPoints, "spawn points")
		end)

		Test.it("scatters the configured number of trees and rocks", function()
			Test.eq(#zone.Model:FindFirstChild("Trees"):GetChildren(), ZoneLayout.Scatter.Trees, "trees")
			Test.truthy(#zone.Model:FindFirstChild("Rocks"):GetChildren() >= ZoneLayout.Scatter.Rocks, "rocks")
		end)

		Test.it("is the same on every build (seeded)", function()
			local again = ZoneBuilder.build(folder)
			local a = zone.Model:FindFirstChild("Trees"):GetChildren()[10]:FindFirstChild("Trunk").CFrame.Position
			local b = again.Model:FindFirstChild("Trees"):GetChildren()[10]:FindFirstChild("Trunk").CFrame.Position
			Test.truthy((a - b).Magnitude < 1e-3, "tree 10 position")
			again.Model:Destroy()
		end)

		Test.it("keeps hidden spawn points clear of obstacles and out of sight markers", function()
			for _, point in zone.SpawnPoints do
				for _, part in blocking do
					local d = distanceToPart(part, point.Position + Vector3.new(0, 2, 0))
					if d < 3 then
						error(
							`spawn point {point.Id} blocked by {part:GetFullName()} ({string.format("%.1f", d)} studs)`
						)
					end
				end
			end
		end)

		Test.it("keeps trails walkable from the gate to every site", function()
			local trails = table.clone(ZoneLayout.Trails)
			table.insert(trails, { Vector3.new(0, 0, -643), Vector3.new(0, 0, -702) }) -- gate to checkpoint
			local halfWidth = 3
			for ti, trail in trails do
				for i = 1, #trail - 1 do
					for _, p in segmentPoints(trail[i], trail[i + 1], 2) do
						for _, part in blocking do
							if distanceToPart(part, p + Vector3.new(0, 2, 0)) < halfWidth then
								error(
									`trail {ti} blocked near ({math.floor(p.X)}, {math.floor(p.Z)}) by {part:GetFullName()}`
								)
							end
						end
					end
				end
			end
		end)

		Test.it("keeps every part anchored and untouchable", function()
			for _, d in zone.Model:GetDescendants() do
				if d:IsA("BasePart") then
					if not d.Anchored then
						error(d:GetFullName() .. " is not anchored")
					end
					if d.CanTouch then
						error(d:GetFullName() .. " has CanTouch")
					end
				end
			end
		end)

		Test.it("stays within the zone performance budget", function()
			local parts, lights, shadows = 0, 0, 0
			for _, d in zone.Model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				elseif d:IsA("Light") then
					lights += 1
					if d.Shadows then
						shadows += 1
					end
				end
			end
			print(string.format("        zone: %d parts, %d lights (%d with shadows)", parts, lights, shadows))
			Test.lessOrEqual(parts, BUDGET.Parts, "zone parts")
			Test.lessOrEqual(lights, BUDGET.Lights, "zone lights")
			Test.lessOrEqual(shadows, BUDGET.ShadowLights, "zone shadow-casting lights")
		end)

		Test.it("logs no errors while building", function()
			Test.eq(#rt:logsMatching("ERROR"), 0, "error log lines")
		end)
	end)
end
