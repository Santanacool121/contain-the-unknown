--!nonstrict
-- Builds the whole hub world and all eight facilities, then checks structure,
-- placement and performance budgets.

local Vector3 = require("@lune/roblox").Vector3

local SERVER = "ServerScriptService.Server"

-- Budgets: raise deliberately (and note why in DEVELOPMENT_LOG) if art needs more.
local BUDGET = {
	PartsPerFacility = 340, -- Phase 4: chamber glass cells + 4 devices per chamber (+26)
	LightsPerFacility = 24,
	ShadowLightsPerFacility = 6, -- Phase 6: one shadow-casting ceiling light per room
	ShadowLightsHub = 8, -- Phase 6: every third street lamp
	ShadowPartsPerFacility = 240, -- Phase 6: small details cast no shadow
	WorldParts = 260, -- hub without facilities
	PartsPerUpgradedFacility = 520, -- Phase 5: both expansion chambers and every upgrade visual
}

local function stats(root)
	local s = { parts = 0, lights = 0, shadowLights = 0, shadowParts = 0, unanchored = 0, touchable = 0, guis = 0 }
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			s.parts += 1
			if d.CastShadow and d.Transparency < 1 then
				s.shadowParts += 1
			end
			if not d.Anchored then
				s.unanchored += 1
			end
			if d.CanTouch then
				s.touchable += 1
			end
		elseif d:IsA("Light") then
			s.lights += 1
			if d.Shadows then
				s.shadowLights += 1
			end
		elseif d:IsA("SurfaceGui") then
			s.guis += 1
		end
	end
	return s
end

local function buildAll(Runtime)
	local rt = Runtime.new()
	local WorldBuilder = rt:require(SERVER .. ".World.WorldBuilder")
	local FacilityBuilder = rt:require(SERVER .. ".World.FacilityBuilder")
	local FacilityLayout = rt:require(SERVER .. ".World.FacilityLayout")
	local world = WorldBuilder.build(FacilityLayout.PlotSize.X)
	local facilities = {}
	for _, plot in world.Plots do
		facilities[plot.Id] = FacilityBuilder.build(plot.Id, plot.CFrame, world.Facilities)
	end
	return rt, world, facilities, FacilityLayout
end

return function(ctx)
	local Runtime, Test = ctx.Runtime, ctx.Test
	local rt, world, facilities, FacilityLayout = buildAll(Runtime)

	Test.describe("World", function()
		Test.it("builds eight plots facing the avenue", function()
			Test.eq(#world.Plots, 8, "plot count")
			for _, plot in world.Plots do
				local toAvenue = -math.sign(plot.CFrame.Position.X)
				Test.eq(math.sign(plot.CFrame.LookVector.X), toAvenue, `plot {plot.Id} front`)
			end
		end)

		Test.it("has HQ spawn, headquarters and an open exploration gate", function()
			Test.truthy(world.SpawnLocation and world.SpawnLocation:IsA("SpawnLocation"), "spawn")
			local env = world.Folder:FindFirstChild("Environment")
			Test.truthy(env:FindFirstChild("Headquarters"), "headquarters")
			local gate = env:FindFirstChild("ExplorationGate")
			local marker = gate and gate:FindFirstChild("ExplorationZoneEntrance")
			Test.truthy(marker, "gate marker")
			Test.eq(marker:GetAttribute("Sealed"), false, "gate open")
			Test.falsy(gate:FindFirstChild("SealStrip"), "no seal strip on an open gate")
			for _, door in gate:GetChildren() do
				if door.Name == "BlastDoor" then
					Test.truthy(math.abs(door.CFrame.Position.X) - door.Size.X / 2 >= 18, "blast door retracted")
				end
			end
			Test.truthy(marker:HasTag("ExplorationEntrance"), "gate tagged")
		end)

		Test.it("keeps every part anchored and untouchable", function()
			local s = stats(world.Folder)
			Test.eq(s.unanchored, 0, "unanchored parts")
			Test.eq(s.touchable, 0, "parts with CanTouch")
		end)

		Test.it("stays within the hub part budget", function()
			local s = stats(world.Folder:FindFirstChild("Environment"))
			print(
				string.format("        hub: %d parts, %d lights (%d with shadows)", s.parts, s.lights, s.shadowLights)
			)
			Test.lessOrEqual(s.parts, BUDGET.WorldParts, "hub parts")
			Test.lessOrEqual(s.shadowLights, BUDGET.ShadowLightsHub, "hub shadow-casting lights")
		end)
	end)

	Test.describe("Facility", function()
		local f1 = facilities[1]
		local model = f1.Model

		Test.it("contains every room from the brief", function()
			local counts = {}
			for _, room in model:FindFirstChild("Rooms"):GetChildren() do
				local t = room:GetAttribute("RoomType")
				counts[t] = (counts[t] or 0) + 1
			end
			Test.eq(counts.Security, 1, "security entrance")
			Test.eq(counts.Control, 1, "control room")
			Test.eq(counts.Containment, 2, "containment chambers")
			Test.eq(counts.Research, 1, "research station")
			Test.eq(counts.Equipment, 1, "equipment area")
		end)

		Test.it("has an owner sign, expansion slots and ownership attributes", function()
			Test.truthy(f1.SignLabel and f1.SignLabel:IsA("TextLabel"), "sign label")
			Test.eq(model:GetAttribute("PlotId"), 1, "PlotId")
			Test.eq(model:GetAttribute("OwnerUserId"), 0, "starts vacant")
			Test.truthy(model:HasTag("Facility"), "facility tag")
			local slots = model:FindFirstChild("ExpansionSlots"):GetChildren()
			Test.eq(#slots, #FacilityLayout.ExpansionSlots, "expansion slots")
			for _, slot in slots do
				Test.truthy(slot:HasTag("ExpansionSlot"), slot.Name .. " tagged")
			end
		end)

		Test.it("gives both containment chambers a glass cell, a core point and four devices", function()
			local devices = { "TransferTerminal", "FeedingHatch", "SurveillancePanel", "StabilizerTerminal" }
			for _, name in { "ContainmentChamberA", "ContainmentChamberB" } do
				local room = model:FindFirstChild("Rooms"):FindFirstChild(name)
				Test.truthy(room, name)
				local front = room:FindFirstChild("CellFront")
				Test.truthy(front and front.CanCollide, name .. " cell front blocks the anomaly")
				local core = room:FindFirstChild("CellCore", true)
				Test.truthy(core and core:IsA("Attachment"), name .. " CellCore attachment")
				for _, device in devices do
					local part = room:FindFirstChild(device)
					Test.truthy(part and part:IsA("BasePart"), `{name} {device}`)
					Test.eq(part:GetAttribute("ChamberDevice"), device, `{name} {device} attribute`)
					Test.truthy(room:FindFirstChild(device .. "Light"), `{name} {device} screen`)
				end
			end
		end)

		Test.it("has a security door slot at the entrance, open by default", function()
			local doors = model:FindFirstChild("SecurityDoors")
			Test.truthy(doors, "SecurityDoors folder")
			local door = doors and doors:FindFirstChild("MainEntrance")
			Test.truthy(door, "MainEntrance door")
			Test.truthy(door:HasTag("SecurityDoor"), "door tagged")
			Test.eq(door:GetAttribute("DoorId"), "MainEntrance", "DoorId")
			Test.eq(door:GetAttribute("Locked"), false, "unlocked (visitors can enter)")
			Test.eq(door.CanCollide, false, "does not block anyone yet")
		end)

		Test.it("places the spawn point on the plot, in front of the building", function()
			for id, f in facilities do
				local plot = world.Plots[id]
				local localPos = plot.CFrame:PointToObjectSpace(f.SpawnCFrame.Position)
				Test.truthy(math.abs(localPos.X) < 60 and math.abs(localPos.Z) < 60, `facility {id} spawn on plot`)
				Test.truthy(localPos.Z < -36, `facility {id} spawn in front of building`)
				Test.truthy(localPos.Y > 2 and localPos.Y < 6, `facility {id} spawn height`)
			end
		end)

		Test.it("keeps all geometry inside its plot", function()
			for id, f in facilities do
				local plot = world.Plots[id]
				for _, part in f.Model:GetDescendants() do
					if part:IsA("BasePart") then
						local half = part.Size / 2
						for _, sx in { -1, 1 } do
							for _, sz in { -1, 1 } do
								local corner = part.CFrame:PointToWorldSpace(Vector3.new(sx * half.X, 0, sz * half.Z))
								local p = plot.CFrame:PointToObjectSpace(corner)
								if math.abs(p.X) > 60.01 or math.abs(p.Z) > 60.01 then
									error(`facility {id}: {part:GetFullName()} reaches outside the plot`)
								end
							end
						end
					end
				end
			end
		end)

		Test.it("is identical on every plot", function()
			local base = stats(facilities[1].Model).parts
			for id, f in facilities do
				Test.eq(stats(f.Model).parts, base, `facility {id} part count`)
			end
		end)

		Test.it("keeps every part anchored and untouchable", function()
			local s = stats(model)
			Test.eq(s.unanchored, 0, "unanchored parts")
			Test.eq(s.touchable, 0, "parts with CanTouch")
		end)

		Test.it("stays within the facility performance budget", function()
			local s = stats(model)
			print(
				string.format(
					"        facility: %d parts (%d cast shadows), %d lights (%d with shadows), %d SurfaceGuis; x8 = %d parts",
					s.parts,
					s.shadowParts,
					s.lights,
					s.shadowLights,
					s.guis,
					s.parts * 8
				)
			)
			Test.lessOrEqual(s.parts, BUDGET.PartsPerFacility, "parts per facility")
			Test.lessOrEqual(s.lights, BUDGET.LightsPerFacility, "lights per facility")
			Test.lessOrEqual(s.shadowLights, BUDGET.ShadowLightsPerFacility, "shadow-casting lights per facility")
			Test.lessOrEqual(s.shadowParts, BUDGET.ShadowPartsPerFacility, "shadow-casting parts per facility")
		end)

		Test.it("logs no errors while building", function()
			Test.eq(#rt:logsMatching("ERROR"), 0, "error log lines")
		end)
	end)

	Test.describe("Facility upgrades", function()
		local FacilityBuilder = rt:require(SERVER .. ".World.FacilityBuilder")
		local UpgradeVisuals = rt:require(SERVER .. ".World.UpgradeVisuals")
		local f = facilities[2]
		local plot = world.Plots[2]
		local rooms = f.Model:FindFirstChild("Rooms")

		Test.it("has a shop terminal and a research terminal", function()
			local shop = rooms.EquipmentArea:FindFirstChild("ShopTerminal")
			local research = rooms.ResearchStation:FindFirstChild("ResearchTerminal")
			Test.truthy(shop and shop:HasTag("Terminal"), "shop terminal tagged")
			Test.eq(shop:GetAttribute("Terminal"), "Shop")
			Test.truthy(research and research:HasTag("Terminal"), "research terminal tagged")
			Test.eq(research:GetAttribute("Terminal"), "Research")
		end)

		Test.it("builds chambers C and D in the rear expansion bay, once each", function()
			local devices = { "TransferTerminal", "FeedingHatch", "SurveillancePanel", "StabilizerTerminal" }
			for _, slot in { "C", "D" } do
				local room = FacilityBuilder.buildExpansionChamber(f.Model, plot.CFrame, slot)
				Test.truthy(room, "built " .. slot)
				Test.eq(room.Name, "ContainmentChamber" .. slot)
				Test.eq(room:GetAttribute("RoomType"), "Containment")
				Test.truthy(room:FindFirstChild("CellCore", true), slot .. " core")
				Test.truthy(room:FindFirstChild("CellFront"), slot .. " cell")
				for _, device in devices do
					Test.truthy(room:FindFirstChild(device), `{slot} {device}`)
				end
				Test.eq(FacilityBuilder.buildExpansionChamber(f.Model, plot.CFrame, slot), nil, "not built twice")
				-- inside the RearBay, behind the main building
				local p = plot.CFrame:PointToObjectSpace(room:FindFirstChild("CellFront").CFrame.Position)
				Test.truthy(p.Z > 30 and p.Z < 58 and math.abs(p.X) < 50, `{slot} in the rear bay ({p.X}, {p.Z})`)
			end
			Test.eq(FacilityBuilder.buildExpansionChamber(f.Model, plot.CFrame, "E"), nil, "unknown slot")
		end)

		Test.it("adds visible upgrade parts once", function()
			for _, name in { "ContainmentChamberA", "ContainmentChamberC" } do
				UpgradeVisuals.reinforceChamber(rooms[name])
				UpgradeVisuals.reinforceChamber(rooms[name])
				UpgradeVisuals.feeder(rooms[name])
				local braces = rooms[name]:FindFirstChild("Reinforcement")
				Test.truthy(braces and #braces:GetChildren() > 0, name .. " reinforcement")
				Test.truthy(rooms[name]:FindFirstChild("AutoFeeder"), name .. " feeder")
				local count = 0
				for _, child in rooms[name]:GetChildren() do
					if child.Name == "Reinforcement" then
						count += 1
					end
				end
				Test.eq(count, 1, name .. " applied once")
			end
			UpgradeVisuals.backupPower(f.Model)
			Test.truthy(rooms.EquipmentArea:FindFirstChild("BackupGenerator"), "generator")
		end)

		Test.it("keeps the upgraded facility inside its plot and within budget", function()
			for _, part in f.Model:GetDescendants() do
				if part:IsA("BasePart") then
					local p = plot.CFrame:PointToObjectSpace(part.CFrame.Position)
					if math.abs(p.X) > 60.01 or math.abs(p.Z) > 60.01 then
						error(`{part:GetFullName()} outside the plot`)
					end
				end
			end
			local s = stats(f.Model)
			print(string.format("        upgraded facility: %d parts, %d lights", s.parts, s.lights))
			Test.lessOrEqual(s.parts, BUDGET.PartsPerUpgradedFacility, "parts")
			Test.eq(s.unanchored, 0, "unanchored parts")
			Test.eq(s.touchable, 0, "parts with CanTouch")
			Test.eq(#rt:logsMatching("ERROR"), 0, "error log lines")
		end)
	end)
end
