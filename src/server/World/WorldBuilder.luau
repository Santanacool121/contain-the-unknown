--!strict
-- Builds the hub world from WorldLayout: ground, avenue and paths, plaza and
-- spawn, headquarters, perimeter wall and the exploration gate.
-- Facilities are built separately (FacilityBuilder, via FacilityService) on the
-- plot CFrames this returns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Hazard = require(script.Parent.Components.Hazard)
local Lights = require(script.Parent.Components.Lights)
local Parts = require(script.Parent.Components.Parts)
local Room = require(script.Parent.Components.Room)
local Sign = require(script.Parent.Components.Sign)
local Theme = require(script.Parent.Theme)
local Trim = require(script.Parent.Components.Trim)
local Wall = require(script.Parent.Components.Wall)
local WorldLayout = require(script.Parent.WorldLayout)

type Layout = typeof(WorldLayout)

export type Plot = { Id: number, CFrame: CFrame }

export type BuiltWorld = {
	Folder: Folder,
	Facilities: Folder,
	Plots: { Plot },
	SpawnLocation: SpawnLocation,
}

local S = Theme.Styles
local HALF_TURN = CFrame.Angles(0, math.pi, 0)

local WorldBuilder = {}

local function buildGround(parent: Instance, layout: Layout)
	local g = layout.Ground
	Parts.block({
		Name = "Ground",
		Size = Vector3.new(g.MaxX - g.MinX, 4, g.MaxZ - g.MinZ),
		CFrame = CFrame.new((g.MinX + g.MaxX) / 2, -2, (g.MinZ + g.MaxZ) / 2),
		Style = S.Ground,
		Parent = parent,
	})
end

local function buildAvenue(parent: Instance, layout: Layout, plotWidth: number)
	local a = layout.Avenue
	local roads = Parts.model("Roads", parent)
	local length = a.FromZ - a.ToZ
	local midZ = (a.FromZ + a.ToZ) / 2

	Parts.block({
		Name = "Avenue",
		Size = Vector3.new(a.Width, 0.2, length),
		CFrame = CFrame.new(0, 0, midZ),
		Style = S.Asphalt,
		Parent = roads,
	})
	for z = a.FromZ - a.DashSpacing / 2, a.ToZ + 4, -a.DashSpacing do
		Parts.decal("CenterDash", roads, CFrame.new(0, 0.1, z), 0.6, 6, S.LineYellow)
	end

	local walkX = a.Width / 2 + a.SidewalkWidth / 2
	for _, side in { -1, 1 } do
		Parts.block({
			Name = "Sidewalk",
			Size = Vector3.new(a.SidewalkWidth, 0.4, length),
			CFrame = CFrame.new(side * walkX, 0.1, midZ),
			Style = S.Sidewalk,
			Parent = roads,
		})
		-- Lamps on the sidewalk's outer edge, arms reaching over the road.
		local lampX = side * (a.Width / 2 + a.SidewalkWidth - 1)
		local n = 0
		for z = a.FromZ - 10, a.ToZ + 10, -a.LampSpacing do
			local pos = Vector3.new(lampX, 0.3, z)
			n += 1
			-- Every third lamp casts shadows (Phase 6): same look at night, a third of the cost.
			Lights.streetLamp(roads, CFrame.lookAt(pos, pos + Vector3.new(-side, 0, 0)), nil, n % 3 == 1)
		end
	end

	-- Driveways from the avenue to each plot's front edge, with a crossing on the avenue.
	for _, plot in layout.Plots do
		local side = math.sign(plot.Position.X)
		local fromX = a.Width / 2
		local toX = math.abs(plot.Position.X) - plotWidth / 2
		Parts.block({
			Name = "Driveway",
			Size = Vector3.new(toX - fromX, 0.4, 14),
			CFrame = CFrame.new(side * (fromX + toX) / 2, 0.15, plot.Position.Z),
			Style = S.Asphalt,
			Parent = roads,
		})
	end
	local rows: { [number]: boolean } = {}
	for _, plot in layout.Plots do
		rows[plot.Position.Z] = true
	end
	for z in rows do
		for _, x in { -10, -6, -2, 2, 6, 10 } do -- skips x = 0 so stripes never overlap the centre dashes
			Parts.decal("Crossing", roads, CFrame.new(x, 0.1, z), 2, 10, S.LineYellow)
		end
	end
end

local function buildPlaza(parent: Instance, layout: Layout): SpawnLocation
	local p = layout.Plaza
	local plaza = Parts.model("Plaza", parent)
	local top = 0.2
	Parts.block({
		Name = "PlazaFloor",
		Size = Vector3.new(p.Size.X, 0.6, p.Size.Y),
		CFrame = CFrame.new(p.Center.X, top - 0.3, p.Center.Y),
		Style = S.Concrete,
		Parent = plaza,
	})
	Hazard.lineBorder(plaza, CFrame.new(p.Center.X, top, p.Center.Y), p.Size.X, p.Size.Y, 0.8)

	local sp = layout.SpawnPad
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HQSpawn"
	spawn.Anchored = true
	spawn.Locked = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.AllowTeamChangeOnTouch = false
	spawn.CanTouch = false
	spawn.Size = Vector3.new(sp.Size, 1, sp.Size)
	spawn.CFrame = CFrame.new(sp.Position.X, top + 0.5, sp.Position.Z)
	spawn.Color = S.MetalPanel.Color
	spawn.Material = S.MetalFloor.Material
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = plaza
	for _, child in spawn:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy() -- default spawn logo does not fit the look
		end
	end
	Hazard.floorBorder(plaza, CFrame.new(sp.Position.X, top + 1, sp.Position.Z), sp.Size, sp.Size, 1, 2)
	return spawn
end

local function buildHeadquarters(parent: Instance, layout: Layout)
	local hq = layout.Headquarters
	local model = Parts.model("Headquarters", parent)
	local size = Vector3.new(hq.Size.X, hq.Height, hq.Size.Y)
	local cf = CFrame.new(hq.Center.X, 0, hq.Center.Y)
	local t = 1.5

	Room.build(model, cf, {
		Name = "Lobby",
		Size = size,
		WallThickness = t,
		WallStyle = S.ReinforcedConcrete,
		FloorStyle = S.Concrete,
		Lights = 4,
	}, { { Side = "Front", Offset = 0, Width = hq.DoorWidth, Bottom = 0, Top = hq.DoorHeight } })

	local front = -size.Z / 2 + t / 2
	Trim.door(model, cf * CFrame.new(0, 0, front), hq.DoorWidth, hq.DoorHeight, t, Room.FLOOR_TOP)

	-- Name over the entrance (outside), and beacons either side of the door.
	Sign.build(model, "HQSign", cf * CFrame.new(0, hq.DoorHeight + 3.5, -size.Z / 2 - 0.25), 30, 4, "HEADQUARTERS")
	for _, x in { -hq.DoorWidth / 2 - 3, hq.DoorWidth / 2 + 3 } do
		Lights.emergency(model, cf * CFrame.new(x, hq.DoorHeight - 2, -size.Z / 2 - 0.4))
	end

	-- Interior placeholders: reception desk, pillars, directory board.
	local floor = Room.FLOOR_TOP
	Parts.block({
		Name = "ReceptionDesk",
		Size = Vector3.new(24, 3.5, 4),
		CFrame = cf * CFrame.new(0, floor + 1.75, 6),
		Style = S.MetalDark,
		Parent = model,
	})
	for _, x in { -30, -12, 12, 30 } do
		for _, z in { -12, 18 } do
			Parts.block({
				Name = "Pillar",
				Size = Vector3.new(3, hq.Height, 3),
				CFrame = cf * CFrame.new(x, hq.Height / 2, z),
				Style = S.ConcreteDark,
				Parent = model,
			})
		end
	end
	Sign.build(
		model,
		"DirectorySign",
		cf * CFrame.new(0, 10, size.Z / 2 - t - 0.3),
		26,
		5,
		"CONTAINMENT FACILITIES 01-08\nNORTH VIA MAIN AVENUE"
	)
end

local function buildPerimeter(parent: Instance, layout: Layout)
	local p = layout.Perimeter
	local gate = layout.Gate
	local walls = Parts.model("Perimeter", parent)
	local w = p.MaxX - p.MinX + p.Thickness
	local d = p.MaxZ - p.MinZ - p.Thickness
	local style = S.ReinforcedConcrete

	-- North wall has the gate opening; the gate itself fills it.
	Wall.build(walls, CFrame.new(0, 0, p.MinZ), "X", w, p.Height, p.Thickness, style, {
		{ Offset = 0, Width = gate.Width, Bottom = 0, Top = gate.Height },
	})
	Wall.build(walls, CFrame.new(0, 0, p.MaxZ), "X", w, p.Height, p.Thickness, style, {})
	Wall.build(walls, CFrame.new(p.MinX, 0, (p.MinZ + p.MaxZ) / 2), "Z", d, p.Height, p.Thickness, style, {})
	Wall.build(walls, CFrame.new(p.MaxX, 0, (p.MinZ + p.MaxZ) / 2), "Z", d, p.Height, p.Thickness, style, {})

	-- Hazard band along the inner foot of the side walls.
	for _, x in { p.MinX, p.MaxX } do
		local inward = if x < 0 then 1 else -1
		Parts.decal(
			"WallFootLine",
			walls,
			CFrame.new(x + inward * (p.Thickness / 2 + 0.6), 0, (p.MinZ + p.MaxZ) / 2),
			1.2,
			d,
			S.LineYellow
		)
	end
end

local function buildGate(parent: Instance, layout: Layout)
	local p = layout.Perimeter
	local g = layout.Gate
	local model = Parts.model("ExplorationGate", parent)
	local z = p.MinZ
	local depth = p.Thickness + 4

	for _, side in { -1, 1 } do
		Parts.block({
			Name = "GatePillar",
			Size = Vector3.new(8.4, g.Height + 6, depth),
			-- inner face 0.2 inside the opening so it does not share a face with the wall
			CFrame = CFrame.new(side * (g.Width / 2 + 3.8), (g.Height + 6) / 2, z),
			Style = S.ConcreteDark,
			Parent = model,
		})
		-- Blast door halves: closed, or slid into the wall leaving their edges showing.
		local doorX = if g.Open then side * (g.Width / 4 + g.Width / 2 - 3) else side * g.Width / 4
		Parts.block({
			Name = "BlastDoor",
			Size = Vector3.new(g.Width / 2, g.Height, 2),
			CFrame = CFrame.new(doorX, g.Height / 2, z),
			Style = S.MetalDark,
			Parent = model,
		})
		Hazard.faceBands(model, CFrame.new(doorX, 3, z + 1.05) * HALF_TURN, g.Width / 2, 6, 8)
		Lights.emergency(model, CFrame.new(side * (g.Width / 2 + 4), g.Height - 2, z + depth / 2 + 0.4) * HALF_TURN)
	end
	Parts.block({
		Name = "GateHeader",
		Size = Vector3.new(g.Width + 16, 4, depth),
		CFrame = CFrame.new(0, g.Height + 8, z),
		Style = S.ConcreteDark,
		Parent = model,
	})
	if not g.Open then
		Parts.block({
			Name = "SealStrip",
			Size = Vector3.new(0.3, g.Height - 2, 0.2),
			CFrame = CFrame.new(0, g.Height / 2, z + 1.1),
			Style = S.Emergency,
			Parent = model,
			CanCollide = false,
			CastShadow = false,
		})
	end
	Sign.build(model, "GateSign", CFrame.new(0, g.Height + 3, z + depth / 2 + 0.25) * HALF_TURN, 30, 4, g.Label)
	Hazard.floorStripes(model, CFrame.new(0, 0.1, z + 16), layout.Avenue.Width, 3, 2)

	-- Marker for the exploration zone entrance (Sealed = false while the gate is open).
	local marker = Parts.block({
		Name = "ExplorationZoneEntrance",
		Size = Vector3.new(g.Width, g.Height, 4),
		CFrame = CFrame.new(0, g.Height / 2, z - depth / 2 - 2),
		Style = S.MetalDark,
		Parent = model,
		CanCollide = false,
		CastShadow = false,
	})
	marker.Transparency = 1
	marker:SetAttribute(Keys.Attributes.Sealed, not g.Open)
	marker:SetAttribute(Keys.Attributes.Zone, "Blackwood")
	marker:AddTag(Keys.Tags.ExplorationEntrance)
end

-- Builds the world into a fresh Workspace.World folder.
function WorldBuilder.build(plotWidth: number, layout: Layout?): BuiltWorld
	local L: Layout = layout or WorldLayout

	local old = workspace:FindFirstChild("World")
	if old then
		old:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "World"

	local environment = Parts.folder("Environment", world)
	buildGround(environment, L)
	buildAvenue(environment, L, plotWidth)
	local spawn = buildPlaza(environment, L)
	buildHeadquarters(environment, L)
	buildPerimeter(environment, L)
	buildGate(environment, L)

	local facilities = Parts.folder("Facilities", world)

	local plots: { Plot } = {}
	for _, def in L.Plots do
		local toAvenue = Vector3.new(-math.sign(def.Position.X), 0, 0)
		table.insert(plots, { Id = def.Id, CFrame = CFrame.lookAt(def.Position, def.Position + toAvenue) })
	end

	world.Parent = workspace
	return { Folder = world, Facilities = facilities, Plots = plots, SpawnLocation = spawn }
end

return WorldBuilder
