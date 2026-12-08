--!nonstrict
-- Phase 7B: builds The Hollow Mines and checks the grid layout, the lifts,
-- spawn points (open cells, light, depth) and the performance budget.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

-- Budgets: raise deliberately (and note why in DEVELOPMENT_LOG).
local BUDGET = {
	Parts = 1200,
	Lights = 48,
	ShadowLights = 0,
}

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt = Runtime.new()
	local MineLayout = rt:require(SERVER .. ".World.MineLayout")
	local MineBuilder = rt:require(SERVER .. ".World.MineBuilder")
	local LayoutValidator = rt:require(SERVER .. ".World.LayoutValidator")

	local folder = rt.game:GetService("Workspace")
	local mine = MineBuilder.build(folder)
	local head = MineBuilder.buildHubLift(folder)

	Test.describe("Hollow Mines", function()
		Test.it("has a valid, fully connected layout", function()
			local problems = LayoutValidator.checkMine(MineLayout)
			Test.eq(#problems, 0, table.concat(problems, "; "))
		end)

		Test.it("validator catches a spawn point in rock or the checkpoint and a cut-off cell", function()
			local bad = table.clone(MineLayout)
			bad.SpawnPoints = {
				{ Id = "R", Position = MineLayout.cell(0, 8), Tags = { "Tunnel" } },
				{ Id = "S", Position = MineLayout.cell(23, 3), Tags = { "Tunnel" } },
			}
			local map = table.clone(MineLayout.Map)
			-- An isolated open cell in the solid top row.
			map[1] = "." .. string.sub(map[1], 2)
			bad.Map = map
			local problems = LayoutValidator.checkMine(bad)
			local text = table.concat(problems, "; ")
			Test.truthy(string.find(text, "spawn point R", 1, true), text)
			Test.truthy(string.find(text, "spawn point S", 1, true), text)
			Test.truthy(string.find(text, "cannot be reached", 1, true), text)
		end)

		Test.it("builds the shell, central cavern ceiling, sites, crystals, rails and notes", function()
			local m = mine.Model
			Test.eq(m:GetAttribute("Zone"), "HollowMines", "zone attribute")
			Test.truthy(m:FindFirstChild("Shell"):FindFirstChild("Floor"), "floor")
			Test.truthy(m:FindFirstChild("Shell"):FindFirstChild("Cap"), "cap")
			local sites = m:FindFirstChild("Sites")
			for _, kind in { "Checkpoint", "ResearchStation", "Machinery", "Collapse", "Cart", "Camp", "Drill" } do
				Test.truthy(sites:FindFirstChild(kind), kind)
			end
			Test.eq(#m:FindFirstChild("Crystals"):GetChildren(), #MineLayout.Crystals, "crystal formations")
			Test.eq(#m:FindFirstChild("Notes"):GetChildren(), #MineLayout.Notes, "story notes")
			Test.truthy(#m:FindFirstChild("Rails"):GetChildren() > 20, "rail pieces")
			Test.truthy(sites:FindFirstChild("Checkpoint"):FindFirstChild("ExtractionSign"), "extraction sign")
		end)

		Test.it("has a lift down from the hub and a lift up from the mine", function()
			local function call(model)
				for _, d in model:GetDescendants() do
					if d.Name == "LiftCall" then
						return d
					end
				end
				return nil
			end
			local down = call(head)
			local up = call(mine.Model)
			Test.truthy(down and up, "both call panels")
			Test.eq(down:GetAttribute(MineBuilder.LiftAttribute), "HollowMines", "hub lift goes down")
			Test.eq(up:GetAttribute(MineBuilder.LiftAttribute), "Hub", "mine lift goes up")
			local arrive = MineBuilder.arrival(nil, "Mine").Position
			local r = MineLayout.SafeZone
			Test.truthy(
				arrive.X > r.MinX and arrive.X < r.MaxX and arrive.Z > r.MinZ and arrive.Z < r.MaxZ,
				"arrive in the safe zone"
			)
		end)

		Test.it("keeps the hub headframe inside the hub and clear of every plot", function()
			local p = MineLayout.HubLift.Position
			Test.truthy(math.abs(p.X) < 196 and p.Z > -636 and p.Z < 136, "inside the hub perimeter")
			Test.truthy(p.X - 10 > 150, "east of the plots")
		end)

		Test.it("gives every spawn point a light level and depth from the lift", function()
			Test.eq(#mine.SpawnPoints, #MineLayout.SpawnPoints, "spawn points")
			local lit, dark = 0, 0
			for _, point in mine.SpawnPoints do
				Test.eq(point.Zone, "HollowMines", point.Id)
				Test.truthy(point.Depth > 40, point.Id .. " depth")
				if point.Light > 0.2 then
					lit += 1
				else
					dark += 1
				end
			end
			Test.truthy(lit > 0 and dark > 0, `mix of lit ({lit}) and dark ({dark}) points`)
		end)

		Test.it("keeps spawn points clear of colliding props", function()
			for _, point in mine.SpawnPoints do
				for _, d in mine.Model:GetDescendants() do
					if d:IsA("BasePart") and d.CanCollide and d.Name ~= "Floor" and d.Name ~= "Pad" then
						local localP = d.CFrame:PointToObjectSpace(point.Position + Vector3.new(0, 2, 0))
						local h = d.Size / 2
						local inside = math.abs(localP.X) < h.X + 1.5
							and math.abs(localP.Y) < h.Y
							and math.abs(localP.Z) < h.Z + 1.5
						Test.truthy(not inside, `{point.Id} inside {d.Name}`)
					end
				end
			end
		end)

		Test.it("keeps every part anchored", function()
			for _, d in mine.Model:GetDescendants() do
				if d:IsA("BasePart") then
					Test.truthy(d.Anchored, d:GetFullName())
				end
			end
		end)

		Test.it("stays within the mine performance budget", function()
			local parts, lights, shadows = 0, 0, 0
			for _, d in mine.Model:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				elseif d:IsA("Light") then
					lights += 1
					if d.Shadows then
						shadows += 1
					end
				end
			end
			print(`        mines: {parts} parts, {lights} lights ({shadows} with shadows)`)
			Test.truthy(parts <= BUDGET.Parts, `{parts} parts > {BUDGET.Parts}`)
			Test.truthy(lights <= BUDGET.Lights, `{lights} lights > {BUDGET.Lights}`)
			Test.eq(shadows, BUDGET.ShadowLights, "shadow lights")
		end)

		Test.it("is the same on every build (seeded)", function()
			local again = MineBuilder.build(folder)
			local a = mine.Model:FindFirstChild("Crystals"):GetChildren()[3]:GetChildren()[2].CFrame.Position
			local b = again.Model:FindFirstChild("Crystals"):GetChildren()[3]:GetChildren()[2].CFrame.Position
			Test.truthy((a - b).Magnitude < 1e-3, "crystal shard position")
			again.Model:Destroy()
		end)

		Test.it("logs no errors while building", function()
			Test.eq(#rt:logsMatching("ERROR"), 0, "error log lines")
		end)
	end)
end
