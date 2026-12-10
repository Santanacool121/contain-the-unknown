--!strict
-- Builds Site Zero (Phase 7C) from SiteZeroLayout: the abandoned research facility.
-- The grid shell (floor, ceilings, walls) and the elevator car come from
-- MineBuilder in concrete instead of rock; everything else is here:
--   * emergency lighting: red lamps (a few flicker) and the odd surviving ceiling strip
--   * set pieces: safe entry, security checkpoints, damaged labs, destroyed chambers,
--     the central reactor, the hidden records room, debris and the false wall panels
--     that hide the two maintenance vents
--   * story notes on the walls
-- Budget (tests): at most 1,000 parts and 48 lights. Lights carry no shadows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Hazard = require(script.Parent.Components.Hazard)
local MineBuilder = require(script.Parent.MineBuilder)
local Parts = require(script.Parent.Components.Parts)
local Rng = require(script.Parent.Parent.Util.Rng)
local Sign = require(script.Parent.Components.Sign)
local SiteZeroLayout = require(script.Parent.SiteZeroLayout)
local Theme = require(script.Parent.Theme)
local ZoneBuilder = require(script.Parent.ZoneBuilder)

type Layout = typeof(SiteZeroLayout)

local S = Theme.Styles
local block = MineBuilder.block
local pointLight = MineBuilder.pointLight
local rgb = Color3.fromRGB

local EMERGENCY = rgb(255, 50, 40)
local COLD = rgb(200, 220, 255)
local REACTOR = rgb(90, 200, 255)
local NOTE_TEXT = rgb(196, 206, 220)

local SHELL: MineBuilder.ShellStyles = {
	Floor = S.ConcreteDark,
	Cap = S.ConcreteDark,
	Ceiling = S.ConcreteDark,
	Wall = S.ReinforcedConcrete,
}

local SiteZeroBuilder = {}

local function heightOf(L: Layout, ref: { number }): number
	return L.Heights[MineBuilder.kindAt(L :: any, ref[1], ref[2])] or 12
end

-- Lights ---------------------------------------------------------------------

local function emergencyLamp(parent: Instance, L: Layout, ref: { number }, i: number)
	local h = heightOf(L, ref)
	local lamp = block(
		parent,
		"EmergencyLamp",
		Vector3.new(1, 0.6, 1),
		CFrame.new(L.cell(ref[1], ref[2]) + Vector3.new(0, h - 0.4, 0)),
		S.Emergency,
		false
	)
	pointLight(lamp, EMERGENCY, 26, 1.4)
	if i % 3 == 0 then
		lamp:AddTag(Keys.Tags.FlickerLight)
	end
end

local function ceilingStrip(parent: Instance, L: Layout, ref: { number })
	local h = heightOf(L, ref)
	local strip = block(
		parent,
		"CeilingStrip",
		Vector3.new(8, 0.3, 1),
		CFrame.new(L.cell(ref[1], ref[2]) + Vector3.new(0, h - 0.2, 0)),
		S.LightCold,
		false
	)
	pointLight(strip, COLD, 24, 1.2)
end

-- Sites ------------------------------------------------------------------------

local sites: { [string]: (m: Model, L: Layout, at: Vector3, site: any, rng: Rng.Rng) -> () } = {}

-- Safe entry: a clean pad, the extraction square in front of the elevator, a
-- supply rack and a medical station. Anomalies never come in here (AnomalyBounds).
sites.SafeEntry = function(m, L)
	local r = L.SafeZone
	local w, d = r.MaxX - r.MinX, r.MaxZ - r.MinZ
	local centre = Vector3.new((r.MinX + r.MaxX) / 2, 0, (r.MinZ + r.MaxZ) / 2)
	block(m, "Pad", Vector3.new(w - 2, 0.3, d - 2), CFrame.new(centre + Vector3.new(0, 0.15, 0)), S.Concrete)
	Hazard.lineBorder(m, CFrame.new(centre + Vector3.new(0, 0.32, 0)), w - 4, d - 4, 0.8)
	local lift = L.MineLift.Position
	Hazard.floorBorder(m, CFrame.new(lift + L.MineLift.Facing * 10 + Vector3.new(0, 0.32, 0)), 12, 12, 1, 2)
	local signPos = lift + L.MineLift.Facing * 10 + Vector3.new(0, 8, 12)
	Sign.build(
		m,
		"ExtractionSign",
		CFrame.lookAt(signPos, signPos + Vector3.new(0, 0, -1)),
		12,
		3.2,
		"EXTRACTION POINT\nTAKE THE ELEVATOR TO THE SURFACE"
	)
	block(m, "SupplyRack", Vector3.new(6, 5, 2), CFrame.new(r.MinX + 6, 2.5, r.MaxZ - 3), S.MetalDark)
	block(m, "MedStation", Vector3.new(3, 4, 2), CFrame.new(r.MinX + 14, 2, r.MaxZ - 3), S.SignWhite)
	block(m, "MedCross", Vector3.new(1.4, 0.4, 0.1), CFrame.new(r.MinX + 14, 3, r.MaxZ - 4.05), S.Emergency, false)
end

-- Security checkpoint: a guard booth with tinted glass, a scanner arch and a
-- barrier arm stuck open. Facing: the direction a visitor walks through.
local FACING = MineBuilder.WallDirs
sites.Checkpoint = function(m, _L, at, site)
	local cf = CFrame.lookAt(at, at + FACING[site.Facing or "N"])
	block(m, "Booth", Vector3.new(4, 7, 4), cf * CFrame.new(-5, 3.5, 0), S.MetalPanel)
	block(m, "BoothGlass", Vector3.new(0.3, 3, 3.4), cf * CFrame.new(-2.9, 4.5, 0), S.TintedGlass, false)
	block(m, "ArchLeft", Vector3.new(0.8, 8, 1.2), cf * CFrame.new(-2.2, 4, -3), S.MetalDark)
	block(m, "ArchRight", Vector3.new(0.8, 8, 1.2), cf * CFrame.new(3.2, 4, -3), S.MetalDark)
	block(m, "ArchTop", Vector3.new(6.2, 0.8, 1.2), cf * CFrame.new(0.5, 8.4, -3), S.MetalDark, false)
	block(m, "ArchLight", Vector3.new(5, 0.2, 0.3), cf * CFrame.new(0.5, 7.9, -3.5), S.Emergency, false)
	block(m, "Post", Vector3.new(1, 3.4, 1), cf * CFrame.new(4.5, 1.7, 2), S.HazardYellow)
	block(
		m,
		"BarrierArm",
		Vector3.new(0.4, 6, 0.4),
		cf * CFrame.new(4.5, 6.4, 2) * CFrame.Angles(0, 0, 0.15),
		S.HazardYellow,
		false
	)
end

-- Damaged laboratory: benches (one overturned), a burst specimen tank, a cabinet
-- on its side and dead monitors.
sites.Lab = function(m, _L, at, _site, rng)
	for i = -1, 1 do
		local p = at + Vector3.new(i * 7, 0, -3)
		if i == 1 then
			block(
				m,
				"Bench",
				Vector3.new(5, 2.4, 3),
				CFrame.new(p + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, 0.4, math.pi / 2),
				S.MetalPanel
			)
		else
			block(m, "Bench", Vector3.new(5, 3, 2.4), CFrame.new(p + Vector3.new(0, 1.5, 0)), S.MetalPanel)
			block(
				m,
				"Monitor",
				Vector3.new(1.6, 1.1, 0.2),
				CFrame.new(p + Vector3.new(rng:range(-1.4, 1.4), 3.6, 0.4)),
				S.MetalDark,
				false
			)
		end
	end
	-- Specimen tank: base, shattered glass ring, a little residue.
	local tank = at + Vector3.new(0, 0, 5)
	block(m, "TankBase", Vector3.new(4, 1, 4), CFrame.new(tank + Vector3.new(0, 0.5, 0)), S.MetalDark)
	for k = 0, 3 do
		local a = k * math.pi / 2 + rng:range(-0.3, 0.3)
		local h = rng:range(1, 3.5)
		block(
			m,
			"TankShard",
			Vector3.new(1.6, h, 0.2),
			CFrame.new(tank + Vector3.new(math.cos(a) * 1.7, 1 + h / 2, math.sin(a) * 1.7)) * CFrame.Angles(0, -a, 0.1),
			S.TintedGlass,
			false
		)
	end
	block(m, "Residue", Vector3.new(5, 0.1, 4), CFrame.new(tank + Vector3.new(1, 0.06, 2)), S.VoidResidue, false)
	block(
		m,
		"FallenCabinet",
		Vector3.new(2, 6, 1.6),
		CFrame.new(at + Vector3.new(-6, 0.8, 5)) * CFrame.Angles(math.pi / 2, 0.3, 0),
		S.MetalPanel
	)
end

-- Destroyed containment chamber: the cell frame stands, the glass is out, the door
-- is torn off, scorch on the floor and hazard stripes around the opening.
sites.DestroyedChamber = function(m, _L, at, _site, rng)
	local w = 12
	for _, x in { -w / 2, w / 2 } do
		block(m, "Frame", Vector3.new(0.8, 12, 0.8), CFrame.new(at + Vector3.new(x, 6, -4)), S.MetalDark)
	end
	block(m, "FrameTop", Vector3.new(w + 0.8, 0.8, 0.8), CFrame.new(at + Vector3.new(0, 12, -4)), S.MetalDark)
	block(m, "BackWall", Vector3.new(w, 12, 0.6), CFrame.new(at + Vector3.new(0, 6, -7.4)), S.ReinforcedConcrete)
	for k = 1, 5 do
		local x = rng:range(-5, 5)
		local z = rng:range(-2, 4)
		block(
			m,
			"GlassShard",
			Vector3.new(rng:range(0.8, 2), 0.15, rng:range(0.6, 1.6)),
			CFrame.new(at + Vector3.new(x, 0.1, z)) * CFrame.Angles(0, rng:range(0, 6.28), 0),
			S.ContainmentGlass,
			false
		)
		if k <= 2 then
			block(
				m,
				"GlassEdge",
				Vector3.new(rng:range(1, 2.5), rng:range(2, 5), 0.2),
				CFrame.new(at + Vector3.new((k == 1 and -1 or 1) * 5, 2.5, -4))
					* CFrame.Angles(0, 0, rng:range(-0.2, 0.2)),
				S.ContainmentGlass,
				false
			)
		end
	end
	block(
		m,
		"TornDoor",
		Vector3.new(5, 8, 0.4),
		CFrame.new(at + Vector3.new(3, 0.3, 3)) * CFrame.Angles(math.pi / 2 - 0.1, 0.5, 0),
		S.BunkerSteel
	)
	block(m, "Scorch", Vector3.new(8, 0.06, 6), CFrame.new(at + Vector3.new(0, 0.04, -3)), S.Scorch, false)
	Hazard.lineBorder(m, CFrame.new(at + Vector3.new(0, 0.1, -1)), w + 2, 8, 0.6)
end

-- The central reactor: a tall core column with glowing rings, a circular catwalk,
-- four coolant pipes up to the ceiling and a dead control desk. Its light is the
-- brightest in the site.
sites.Reactor = function(m, L, at)
	local centre = at + Vector3.new(L.Cell / 2, 0, 0) -- the hall's middle (between columns 10 and 11)
	block(m, "CoreBase", Vector3.new(14, 2, 14), CFrame.new(centre + Vector3.new(0, 1, 0)), S.MetalDark)
	local core = block(
		m,
		"Core",
		Vector3.new(22, 7, 7),
		CFrame.new(centre + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		S.MetalPanel
	)
	core.Shape = Enum.PartType.Cylinder
	for k = 0, 2 do
		local ring = block(
			m,
			"CoreRing",
			Vector3.new(0.8, 8.6, 8.6),
			CFrame.new(centre + Vector3.new(0, 6 + k * 7, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			{ Color = REACTOR, Material = Enum.Material.Neon },
			false
		)
		ring.Shape = Enum.PartType.Cylinder
		if k == 1 then
			pointLight(ring, REACTOR, 48, 1.6)
		end
	end
	block(m, "CoreCap", Vector3.new(10, 2, 10), CFrame.new(centre + Vector3.new(0, 25, 0)), S.MetalDark)
	-- Catwalk round the core at 10 studs, with a broken segment.
	for k = 0, 7 do
		if k ~= 5 then
			local a = k * math.pi / 4
			block(
				m,
				"Catwalk",
				Vector3.new(7, 0.5, 3),
				CFrame.new(centre + Vector3.new(math.cos(a) * 10, 10, math.sin(a) * 10))
					* CFrame.Angles(0, -a + math.pi / 2, 0),
				S.Grate
			)
		end
	end
	for k = 0, 3 do
		local a = k * math.pi / 2 + math.pi / 4
		block(
			m,
			"CoolantPipe",
			Vector3.new(1.6, 30, 1.6),
			CFrame.new(centre + Vector3.new(math.cos(a) * 18, 15, math.sin(a) * 18)),
			S.Rust
		)
	end
	block(m, "ControlDesk", Vector3.new(8, 3, 3), CFrame.new(centre + Vector3.new(0, 1.5, 26)), S.MetalPanel)
	block(m, "DeskScreen", Vector3.new(6, 2, 0.2), CFrame.new(centre + Vector3.new(0, 4, 27.2)), S.Screen, false)
end

-- The hidden records room: filing cabinets, a desk with a terminal still on, and
-- papers everywhere.
sites.Records = function(m, _L, at, _site, rng)
	-- Cabinets along the west wall (the vent comes in through the north wall).
	for i = -2, 2 do
		block(m, "Cabinet", Vector3.new(2.4, 6, 3), CFrame.new(at + Vector3.new(-22, 3, -8 + i * 3.4)), S.MetalPanel)
	end
	block(m, "Desk", Vector3.new(6, 3, 3), CFrame.new(at + Vector3.new(16, 1.5, 0)), S.OldWood)
	local screen =
		block(m, "Terminal", Vector3.new(2, 1.5, 0.3), CFrame.new(at + Vector3.new(16, 3.8, -0.8)), S.Screen, false)
	pointLight(screen, rgb(80, 200, 180), 10, 0.8)
	for _ = 1, 6 do
		block(
			m,
			"Papers",
			Vector3.new(1.2, 0.05, 1.6),
			CFrame.new(at + Vector3.new(rng:range(-6, 20), 0.05, rng:range(-3, 5)))
				* CFrame.Angles(0, rng:range(0, 6.28), 0),
			S.SignWhite,
			false
		)
	end
end

-- Debris in a corridor: a fallen ceiling slab and rubble (walk round it).
sites.Debris = function(m, _L, at, _site, rng)
	block(
		m,
		"Slab",
		Vector3.new(7, 1.2, 5),
		CFrame.new(at + Vector3.new(rng:range(-2, 2), 1.4, rng:range(-2, 2)))
			* CFrame.Angles(0.35, rng:range(0, 6.28), 0.15),
		S.ConcreteDark
	)
	for _ = 1, 3 do
		local s = rng:range(0.8, 1.8)
		block(
			m,
			"Rubble",
			Vector3.new(s * 1.3, s, s),
			CFrame.new(at + Vector3.new(rng:range(-5, 5), s / 2, rng:range(-5, 5)))
				* CFrame.Angles(0, rng:range(0, 6.28), 0.2),
			S.Concrete,
			false
		)
	end
end

-- False wall panel over a vent mouth: looks like the wall, has no collision. A
-- small grille at the bottom is the tell.
sites.HiddenPanel = function(m, L, at, site)
	local dir = MineBuilder.WallDirs[site.Wall]
	local edge = at + dir * (L.Cell / 2)
	local h = L.Heights.v
	local alongX = dir.X == 0
	local size = if alongX then Vector3.new(L.Cell, h, 1) else Vector3.new(1, h, L.Cell)
	local panel = block(m, "FalsePanel", size, CFrame.new(edge + Vector3.new(0, h / 2, 0)), S.ReinforcedConcrete, false)
	panel.CanQuery = false
	panel.CanTouch = false
	panel:SetAttribute("HiddenPassage", true)
	local grille = if alongX then Vector3.new(3, 1, 0.2) else Vector3.new(0.2, 1, 3)
	block(m, "VentGrille", grille, CFrame.new(edge - dir * 0.6 + Vector3.new(0, 0.8, 0)), S.Grate, false)
end

-- Arrival points --------------------------------------------------------------

-- In front of the elevator: "Hub" in the hub, anything else at the bottom.
function SiteZeroBuilder.arrival(where: string): CFrame
	local L = SiteZeroLayout
	local lift = if where == "Hub" then L.HubLift else L.MineLift
	local p = lift.Position + lift.Facing * 9 + Vector3.new(0, 3, 0)
	return CFrame.lookAt(p, p + lift.Facing)
end

-- The elevator head house in the hub: a concrete hut over the shaft, the car and
-- a sign. Cheaper than the mine headframe.
function SiteZeroBuilder.buildHubLift(parent: Instance): Model
	local L = SiteZeroLayout
	local at, facing = L.HubLift.Position, L.HubLift.Facing
	local m = Parts.model("SiteZeroHead", parent)
	local cf = CFrame.lookAt(at, at + facing)
	block(m, "Pad", Vector3.new(16, 0.4, 16), cf * CFrame.new(0, 0.2, 0), S.Concrete)
	Hazard.lineBorder(m, cf * CFrame.new(0, 0.42, -2), 14, 18, 0.8)
	for _, x in { -6.5, 6.5 } do
		block(m, "HouseWall", Vector3.new(1, 14, 14), cf * CFrame.new(x, 7, 1), S.ReinforcedConcrete)
	end
	block(m, "HouseBack", Vector3.new(14, 14, 1), cf * CFrame.new(0, 7, 7.5), S.ReinforcedConcrete)
	block(m, "HouseRoof", Vector3.new(15, 1.4, 16), cf * CFrame.new(0, 14.7, 0.5), S.ConcreteDark)
	local beacon = block(m, "Beacon", Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 15.9, -6), S.Emergency, false)
	pointLight(beacon, EMERGENCY, 14, 1)
	beacon:AddTag(Keys.Tags.FlickerLight)
	MineBuilder.liftCage(m, at, facing, "SiteZero", "Descend to Site Zero", "Service elevator")
	local signPos = at + facing * 7 + Vector3.new(0, 17, 0)
	Sign.build(
		m,
		"SiteZeroSign",
		CFrame.lookAt(signPos, signPos + facing),
		14,
		3.6,
		"SITE ZERO\nSENIOR RESEARCHERS ONLY",
		{ Post = 0 }
	)
	return m
end

-- Build -------------------------------------------------------------------------

function SiteZeroBuilder.build(parent: Instance): ZoneBuilder.BuiltZone
	local L = SiteZeroLayout
	local rng = Rng.new(9009)
	local model = Instance.new("Model")
	model.Name = L.Name .. "Zone"
	model:SetAttribute(Keys.Attributes.Zone, L.Name)

	MineBuilder.buildShell(model, L, SHELL)

	local lights = Parts.model("Lights", model)
	for i, ref in L.EmergencyLights do
		emergencyLamp(lights, L, ref, i)
	end
	for _, ref in L.CeilingLights do
		ceilingStrip(lights, L, ref)
	end

	local siteFolder = Parts.model("Sites", model)
	for _, site in L.Sites do
		local builder = sites[site.Kind]
		assert(builder, `No Site Zero site builder "{site.Kind}"`)
		builder(Parts.model(site.Kind, siteFolder), L, L.cell(site.Cell[1], site.Cell[2]), site, rng)
	end
	MineBuilder.liftCage(
		siteFolder,
		L.MineLift.Position,
		L.MineLift.Facing,
		"Hub",
		"Ride the elevator to the surface",
		"Service elevator"
	)

	local notes = Parts.model("Notes", model)
	for _, n in L.Notes do
		MineBuilder.note(notes, L, n, NOTE_TEXT)
	end

	-- Spawn point light and depth (same rules as the other zones).
	local lamps: { Vector3 } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Light") and d.Enabled and d.Parent and d.Parent:IsA("BasePart") then
			table.insert(lamps, (d.Parent :: BasePart).CFrame.Position)
		end
	end
	local points: { ZoneBuilder.SpawnPoint } = {}
	for _, def in L.SpawnPoints do
		local nearest = math.huge
		for _, lamp in lamps do
			nearest = math.min(nearest, (Vector3.new(lamp.X, 0, lamp.Z) - def.Position).Magnitude)
		end
		table.insert(points, {
			Id = def.Id,
			Zone = L.Name,
			Position = def.Position,
			Tags = table.clone(def.Tags),
			Light = math.clamp(1 - nearest / L.LightReach, 0, 1),
			Depth = (def.Position - L.Entrance).Magnitude,
		})
	end

	model.Parent = parent
	return {
		Name = L.Name,
		Model = model,
		SpawnPoints = points,
		Bounds = L.Bounds,
		SafeZone = L.SafeZone,
		AnomalyBounds = L.AnomalyBounds,
		Lamps = lamps,
	}
end

return SiteZeroBuilder
