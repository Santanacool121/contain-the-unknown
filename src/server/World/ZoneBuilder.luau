--!strict
-- Builds the Blackwood Exclusion Zone from ZoneLayout: forest floor, boundary
-- cliffs, winding trails, the safe checkpoint with its extraction point,
-- abandoned research outposts, wrecked equipment, story signs, and a seeded
-- scatter of dead trees and rocks that keeps trails and sites clear.
--
-- Performance: plain anchored parts, CanTouch off everywhere, decoration without
-- collision or raycast hits, about 10 lights in the whole zone and only the
-- checkpoint lamps are bright. Trees are 2-3 parts each.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Hazard = require(script.Parent.Components.Hazard)
local Lights = require(script.Parent.Components.Lights)
local Parts = require(script.Parent.Components.Parts)
local Rng = require(script.Parent.Parent.Util.Rng)
local Sign = require(script.Parent.Components.Sign)
local Theme = require(script.Parent.Theme)
local Wall = require(script.Parent.Components.Wall)
local ZoneLayout = require(script.Parent.ZoneLayout)

type Layout = typeof(ZoneLayout)
type Rect = ZoneLayout.Rect

export type SpawnPoint = { Id: string, Zone: string, Position: Vector3, Tags: { string } }

export type BuiltZone = {
	Name: string,
	Model: Model,
	SpawnPoints: { SpawnPoint },
	Bounds: Rect,
	SafeZone: Rect,
	AnomalyBounds: Rect,
}

local S = Theme.Styles
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- cylinders run along X; this stands one up

local ZoneBuilder = {}

local function block(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	style: Theme.Style,
	collide: boolean?,
	shape: Enum.PartType?
): Part
	return Parts.block({
		Name = name,
		Size = size,
		CFrame = cf,
		Style = style,
		Parent = parent,
		CanCollide = collide ~= false,
		CastShadow = if collide == false then false else nil,
		Shape = shape,
	})
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Horizontal distance from p to the segment a-b.
local function distanceToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = flat(b - a)
	local ap = flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

function ZoneBuilder.distanceToTrails(p: Vector3, layout: Layout?): number
	local L: Layout = layout or ZoneLayout
	local best = math.huge
	for _, trail in L.Trails do
		for i = 1, #trail - 1 do
			best = math.min(best, distanceToSegment(p, trail[i], trail[i + 1]))
		end
	end
	return best
end

function ZoneBuilder.inRect(p: Vector3, r: Rect, margin: number?): boolean
	local m = margin or 0
	return p.X >= r.MinX - m and p.X <= r.MaxX + m and p.Z >= r.MinZ - m and p.Z <= r.MaxZ + m
end

-- CFrame on the ground at `position` whose front (-Z) faces `facing`.
local function siteFrame(position: Vector3, facing: Vector3): CFrame
	return CFrame.lookAt(position, position + flat(facing).Unit)
end

local function note(parent: Instance, text: string, position: Vector3, facing: Vector3)
	local height = 3.4
	Sign.build(parent, "Note", siteFrame(position, facing), 9, height, text, {
		Post = position.Y - height / 2,
		Stripe = false,
		TextColor = Color3.fromRGB(200, 196, 180),
	})
end

---------------------------------------------------------------------------
-- Terrain: ground, cliffs, trails
---------------------------------------------------------------------------

local function buildGround(parent: Instance, L: Layout)
	local b = L.Bounds
	local w, d = b.MaxX - b.MinX, b.MaxZ - b.MinZ
	local cx, cz = (b.MinX + b.MaxX) / 2, (b.MinZ + b.MaxZ) / 2
	block(parent, "ForestFloor", Vector3.new(w, 4, d), CFrame.new(cx, -2, cz), S.ForestFloor)

	-- Boundary cliffs (the fog hides their tops).
	local h, t = L.CliffHeight, 12
	local cliffs = Parts.model("Cliffs", parent)
	block(cliffs, "CliffWest", Vector3.new(t, h, d + t), CFrame.new(b.MinX - t / 2, h / 2 - 2, cz - t / 2), S.Cliff)
	block(cliffs, "CliffEast", Vector3.new(t, h, d + t), CFrame.new(b.MaxX + t / 2, h / 2 - 2, cz - t / 2), S.Cliff)
	block(cliffs, "CliffNorth", Vector3.new(w + 2 * t, h, t), CFrame.new(cx, h / 2 - 2, b.MinZ - t / 2), S.Cliff)
	-- A few fallen boulders at the cliff foot break up the straight edges.
	local rng = Rng.new(L.Scatter.Seed + 7)
	for i = 1, 10 do
		local side = i % 3
		local p: Vector3
		if side == 0 then
			p = Vector3.new(rng:range(b.MinX + 20, b.MaxX - 20), 0, b.MinZ + 3)
		elseif side == 1 then
			p = Vector3.new(b.MinX + 3, 0, rng:range(b.MinZ + 20, -720))
		else
			p = Vector3.new(b.MaxX - 3, 0, rng:range(b.MinZ + 20, -720))
		end
		local size = Vector3.new(rng:range(8, 16), rng:range(8, 18), rng:range(8, 16))
		block(
			cliffs,
			"Boulder",
			size,
			CFrame.new(p) * CFrame.Angles(rng:range(-0.3, 0.3), rng:range(0, 3), rng:range(-0.3, 0.3)),
			S.RockDark
		)
	end
end

local function buildTrails(parent: Instance, L: Layout)
	local trails = Parts.model("Trails", parent)
	local w = L.TrailWidth
	for _, trail in L.Trails do
		for i = 1, #trail - 1 do
			local a, b = trail[i], trail[i + 1]
			local length = flat(b - a).Magnitude
			local mid = (a + b) / 2
			block(
				trails,
				"Trail",
				Vector3.new(w, 0.3, length),
				CFrame.lookAt(mid, mid + flat(b - a)) * CFrame.new(0, 0.05, 0),
				S.Mud,
				false
			)
		end
		for i, p in trail do
			if i > 1 then
				block(
					trails,
					"TrailBend",
					Vector3.new(0.3, w, w),
					CFrame.new(p.X, 0.06, p.Z) * UPRIGHT,
					S.Mud,
					false,
					Enum.PartType.Cylinder
				)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Checkpoint (safe zone + extraction)
---------------------------------------------------------------------------

local function buildCheckpoint(parent: Instance, L: Layout)
	local r = L.SafeZone
	local model = Parts.model("Checkpoint", parent)
	local w, d = r.MaxX - r.MinX, r.MaxZ - r.MinZ
	local cz = (r.MinZ + r.MaxZ) / 2
	block(model, "Pad", Vector3.new(w, 0.4, d), CFrame.new(0, 0, cz), S.Concrete)
	Hazard.lineBorder(model, CFrame.new(0, 0.2, cz), w - 2, d - 2, 0.8)

	-- Sandbag barricade along the zone side, with a gap for the trail.
	for _, side in { -1, 1 } do
		block(model, "Sandbags", Vector3.new(30, 2.4, 2.4), CFrame.new(side * 23, 1.2, r.MinZ + 2), S.Canvas)
		local lampPos = Vector3.new(side * 33, 0.2, r.MinZ + 6)
		Lights.streetLamp(model, CFrame.lookAt(lampPos, lampPos + Vector3.new(0, 0, -1)), 14, false)
	end
	-- Raised boom barrier at the trail gap.
	block(model, "BoomPost", Vector3.new(0.8, 3, 0.8), CFrame.new(7.5, 1.5, r.MinZ + 2), S.MetalDark)
	block(
		model,
		"BoomArm",
		Vector3.new(10, 0.5, 0.5),
		CFrame.new(7.5, 3, r.MinZ + 2) * CFrame.Angles(0, 0, math.rad(78)) * CFrame.new(5, 0, 0),
		S.HazardYellow,
		false
	)

	-- Extraction point: striped square and a sign.
	local ex = Vector3.new(24, 0.2, r.MaxZ - 13)
	Hazard.floorBorder(model, CFrame.new(ex), 16, 16, 1, 2)
	local signPos = Vector3.new(ex.X, 4.4, ex.Z - 9.5)
	Sign.build(
		model,
		"ExtractionSign",
		siteFrame(signPos, Vector3.new(0, 0, 1)),
		12,
		3.4,
		"EXTRACTION POINT\nRETURN VIA GATE TO YOUR FACILITY",
		{ Post = 2.7 }
	)

	local zoneSignPos = Vector3.new(-22, 5, r.MaxZ - 16)
	Sign.build(
		model,
		"ZoneSign",
		siteFrame(zoneSignPos, Vector3.new(0, 0, 1)),
		18,
		4,
		L.DisplayName .. "\nSAFE ZONE // CHECKPOINT",
		{ Post = 3 }
	)

	-- Supply crates and a generator.
	block(model, "Crate", Vector3.new(4, 4, 4), CFrame.new(-31, 2.2, r.MinZ + 10) * CFrame.Angles(0, 0.2, 0), S.Rust)
	block(model, "Crate", Vector3.new(3, 3, 3), CFrame.new(-26.5, 1.7, r.MinZ + 9), S.MetalPanel)
	block(model, "Generator", Vector3.new(5, 3, 3), CFrame.new(31, 1.7, r.MaxZ - 26), S.MetalPanel)
end

---------------------------------------------------------------------------
-- Sites
---------------------------------------------------------------------------

local sites: { [string]: (parent: Model, cf: CFrame) -> () } = {}

-- Ruined concrete field station with a collapsed roof and a fallen radio mast.
sites.Alder = function(m, cf)
	local wall = S.ConcreteDark
	local h, t = 9, 1
	block(m, "Floor", Vector3.new(18, 0.4, 14), cf * CFrame.new(0, 0, 4), S.Concrete)
	Wall.build(m, cf * CFrame.new(0, 0, -3), "X", 18, h, t, wall, { { Offset = 3, Width = 4, Bottom = 0, Top = 7 } })
	Wall.build(m, cf * CFrame.new(0, 0, 11), "X", 18, 4, t, wall, {})
	Wall.build(m, cf * CFrame.new(-9, 0, 4), "Z", 14, h, t, wall, { { Offset = 1, Width = 4, Bottom = 3.5, Top = 6 } })
	Wall.build(m, cf * CFrame.new(9, 0, 4), "Z", 14, 6, t, wall, {})
	block(m, "Roof", Vector3.new(19, 0.6, 7), cf * CFrame.new(0, h + 0.3, 0.5), wall)
	block(
		m,
		"CollapsedRoof",
		Vector3.new(16, 0.6, 9),
		cf * CFrame.new(0, 3.6, 7.5) * CFrame.Angles(0.62, 0, 0.08),
		wall
	)
	block(m, "Desk", Vector3.new(5, 2.6, 2), cf * CFrame.new(-5, 1.5, 0), S.MetalDark)
	local screen = block(m, "Console", Vector3.new(2.4, 1.4, 0.3), cf * CFrame.new(-5, 3.5, 0.6), S.Screen, false)
	local glow = Instance.new("PointLight")
	glow.Color = Theme.LightColors.Screen
	glow.Range = 10
	glow.Brightness = 0.8
	glow.Shadows = false
	glow.Parent = screen
	screen:AddTag(Keys.Tags.FlickerLight)
	block(m, "RadioMast", Vector3.new(26, 0.8, 0.8), cf * CFrame.new(4, 0.9, 17) * CFrame.Angles(0, 0.25, 0.05), S.Rust)
	block(m, "Crate", Vector3.new(3, 3, 3), cf * CFrame.new(-11.5, 1.5, -6) * CFrame.Angles(0, 0.5, 0), S.Rust)
end

-- Abandoned research trailer, toppled generator and a failing lamp.
sites.Birch = function(m, cf)
	block(m, "TrailerBase", Vector3.new(18, 1.2, 6), cf * CFrame.new(0, 0.6, 3), S.MetalDark)
	block(m, "Trailer", Vector3.new(20, 7, 8), cf * CFrame.new(0, 4.7, 3), S.MetalPanel)
	block(m, "RustStreak", Vector3.new(6, 4, 0.1), cf * CFrame.new(-6, 4.5, -1.05), S.Rust, false)
	block(m, "Door", Vector3.new(2.4, 5.4, 0.2), cf * CFrame.new(4.5, 3.9, -1.1), S.MetalDark, false)
	block(m, "Window", Vector3.new(6, 1.6, 0.2), cf * CFrame.new(-3, 5.6, -1.1), S.TintedGlass, false)
	block(m, "Steps", Vector3.new(3, 1.2, 2), cf * CFrame.new(4.5, 0.6, -2.1), S.MetalFloor)
	block(m, "Antenna", Vector3.new(0.3, 6, 0.3), cf * CFrame.new(-8, 11, 5), S.MetalDark, false)
	block(m, "Generator", Vector3.new(5, 3, 3.2), cf * CFrame.new(-13, 1.4, -3) * CFrame.Angles(0, 0.4, 1.45), S.Rust)
	block(
		m,
		"Cable",
		Vector3.new(0.25, 0.25, 9),
		cf * CFrame.new(-9, 0.15, -2) * CFrame.Angles(0, 1.1, 0),
		S.MetalDark,
		false
	)
	local lamp = Lights.streetLamp(m, cf * CFrame.new(10, 0, -6) * CFrame.Angles(0, math.pi, 0), 12, false)
	local bulb = lamp:FindFirstChild("Bulb")
	if bulb then
		bulb:AddTag(Keys.Tags.FlickerLight)
	end
	block(m, "Crate", Vector3.new(3, 3, 3), cf * CFrame.new(12, 1.5, 6), S.MetalPanel)
end

-- Relay 9: broken containment pod (the Void's origin) and a radio mast.
sites.Relay = function(m, cf)
	block(m, "Pad", Vector3.new(26, 0.4, 26), cf, S.Concrete)
	block(m, "Mast", Vector3.new(1.2, 30, 1.2), cf * CFrame.new(-8, 15, 6), S.Rust)
	for _, y in { 10, 18, 26 } do
		block(m, "MastBrace", Vector3.new(6, 0.4, 0.4), cf * CFrame.new(-8, y, 6), S.Rust, false)
	end
	local pod = cf * CFrame.new(5, 0, -2)
	block(
		m,
		"Scorch",
		Vector3.new(0.1, 14, 14),
		pod * CFrame.new(0, 0.25, 0) * UPRIGHT,
		S.Scorch,
		false,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"Residue",
		Vector3.new(0.1, 7, 7),
		pod * CFrame.new(1.5, 0.28, 2) * UPRIGHT,
		S.VoidResidue,
		false,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"PodBase",
		Vector3.new(0.8, 7.6, 7.6),
		pod * CFrame.new(0, 0.6, 0) * UPRIGHT,
		S.MetalDark,
		true,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"PodGlass",
		Vector3.new(6, 6.4, 6.4),
		pod * CFrame.new(0, 4, 0) * UPRIGHT,
		S.ContainmentGlass,
		true,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"PodCap",
		Vector3.new(0.6, 7.2, 7.2),
		pod * CFrame.new(1.6, 7.6, 0) * CFrame.Angles(0, 0, 0.9) * UPRIGHT,
		S.MetalDark,
		false,
		Enum.PartType.Cylinder
	)
	for i, offset in { Vector3.new(5, 0.25, 1), Vector3.new(4, 0.25, -4), Vector3.new(-1, 0.25, 5) } do
		block(
			m,
			"Shard" .. i,
			Vector3.new(1.4, 0.1, 0.8),
			pod * CFrame.new(offset) * CFrame.Angles(0, i, 0),
			S.ContainmentGlass,
			false
		)
	end
	block(m, "ControlBox", Vector3.new(3, 4, 2), cf * CFrame.new(-2, 2.2, 10), S.MetalPanel)
	block(m, "BeaconPost", Vector3.new(0.6, 5, 0.6), cf * CFrame.new(11, 2.7, 9), S.MetalDark)
	Lights.emergency(m, cf * CFrame.new(11, 5.6, 8.5))
end

-- Scorched clearing: burnt ground, stumps and a toppled power pylon.
sites.Clearing = function(m, cf)
	block(
		m,
		"Burn",
		Vector3.new(0.1, 30, 30),
		cf * CFrame.new(0, 0.05, 0) * UPRIGHT,
		S.Scorch,
		false,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"Residue",
		Vector3.new(0.1, 5, 5),
		cf * CFrame.new(-3, 0.08, 2) * UPRIGHT,
		S.VoidResidue,
		false,
		Enum.PartType.Cylinder
	)
	for i = 1, 5 do
		local angle = i * math.pi * 2 / 5 + 0.4
		local h = 2 + (i % 3)
		block(
			m,
			"Stump",
			Vector3.new(h, 1.8, 1.8),
			cf * CFrame.new(math.cos(angle) * 12, h / 2, math.sin(angle) * 12) * UPRIGHT,
			S.Scorch,
			true,
			Enum.PartType.Cylinder
		)
	end
	block(m, "Pylon", Vector3.new(22, 1, 1), cf * CFrame.new(-4, 0.6, 15) * CFrame.Angles(0, 0.1, 0.03), S.Rust)
	block(
		m,
		"PylonArm",
		Vector3.new(1, 0.6, 8),
		cf * CFrame.new(-13, 1, 15) * CFrame.Angles(0.2, 0.1, 0),
		S.Rust,
		false
	)
end

-- Wrecked transport truck by the trail.
sites.Truck = function(m, cf)
	block(m, "Chassis", Vector3.new(7, 1.6, 16), cf * CFrame.new(0, 1.7, 0) * CFrame.Angles(0, 0, 0.08), S.Rust)
	block(m, "Cab", Vector3.new(7, 5, 5), cf * CFrame.new(0, 4.6, -6.5) * CFrame.Angles(0, 0, 0.08), S.MetalPanel)
	block(
		m,
		"Windscreen",
		Vector3.new(6, 1.8, 0.2),
		cf * CFrame.new(0, 5.6, -9.05) * CFrame.Angles(0, 0, 0.08),
		S.TintedGlass,
		false
	)
	block(m, "Cargo", Vector3.new(7.4, 6, 10), cf * CFrame.new(0.4, 5.6, 2.5) * CFrame.Angles(0.04, 0, 0.14), S.Canvas)
	for i, offset in { Vector3.new(-3.8, 1.6, -5), Vector3.new(3.8, 1.2, -5), Vector3.new(-3.8, 1.6, 5) } do
		block(
			m,
			"Wheel" .. i,
			Vector3.new(1.2, 3.2, 3.2),
			cf * CFrame.new(offset),
			S.MetalDark,
			true,
			Enum.PartType.Cylinder
		)
	end
	block(
		m,
		"LooseWheel",
		Vector3.new(1.2, 3.2, 3.2),
		cf * CFrame.new(6, 0.6, 7) * UPRIGHT,
		S.MetalDark,
		false,
		Enum.PartType.Cylinder
	)
end

-- Leaking chemical barrels and glowing residue (where Blob sightings start).
sites.Barrels = function(m, cf)
	for i, offset in { Vector3.new(-1.5, 0, 0), Vector3.new(1, 0, -1.4), Vector3.new(1.2, 0, 1.6) } do
		block(
			m,
			"Barrel" .. i,
			Vector3.new(3.4, 2.2, 2.2),
			cf * CFrame.new(offset.X, 1.7, offset.Z) * UPRIGHT,
			S.Rust,
			true,
			Enum.PartType.Cylinder
		)
	end
	block(
		m,
		"TippedBarrel",
		Vector3.new(3.4, 2.2, 2.2),
		cf * CFrame.new(3.6, 1.1, -0.2) * CFrame.Angles(0, 0.6, 0),
		S.Rust,
		true,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"Residue",
		Vector3.new(0.1, 6, 6),
		cf * CFrame.new(5.5, 0.06, 0.5) * UPRIGHT,
		S.Residue,
		false,
		Enum.PartType.Cylinder
	)
end

-- Toppled floodlight and a torn fence panel.
sites.Floodlight = function(m, cf)
	block(m, "Base", Vector3.new(2, 1, 2), cf * CFrame.new(0, 0.5, 0), S.MetalDark)
	block(m, "Pole", Vector3.new(14, 0.8, 0.8), cf * CFrame.new(7.5, 0.5, 0.5) * CFrame.Angles(0, 0.15, 0), S.MetalDark)
	block(
		m,
		"Head",
		Vector3.new(1.6, 1.2, 2.6),
		cf * CFrame.new(14.5, 0.7, 1.6) * CFrame.Angles(0, 0.15, 0.4),
		S.MetalPanel
	)
	block(m, "FencePost", Vector3.new(0.4, 6, 0.4), cf * CFrame.new(-3, 3, 4), S.MetalDark)
	block(
		m,
		"FencePanel",
		Vector3.new(6, 4.5, 0.1),
		cf * CFrame.new(-5.8, 1.6, 4.4) * CFrame.Angles(0.5, 0.2, 0.3),
		S.MetalPanel,
		false
	).Transparency =
		0.55
end

---------------------------------------------------------------------------
-- Scatter: dead trees and rocks
---------------------------------------------------------------------------

local function scatter(parent: Instance, L: Layout)
	local sc = L.Scatter
	local rng = Rng.new(sc.Seed)
	local b = L.Bounds
	local trees = Parts.model("Trees", parent)
	local rocks = Parts.model("Rocks", parent)
	local placed: { { Position: Vector3, Radius: number } } = {}

	local function free(p: Vector3, radius: number, spacing: number): boolean
		if not ZoneBuilder.inRect(p, b, -(sc.EdgeMargin + radius)) then
			return false
		end
		if ZoneBuilder.inRect(p, L.SafeZone, sc.SafeZoneMargin + radius) then
			return false
		end
		if ZoneBuilder.distanceToTrails(p, L) < sc.TrailClearance + radius then
			return false
		end
		for _, site in L.Sites do
			if flat(p - site.Position).Magnitude < site.Clearance + radius then
				return false
			end
		end
		for _, point in L.SpawnPoints do
			if flat(p - point.Position).Magnitude < sc.SpawnClearance + radius then
				return false
			end
		end
		for _, other in placed do
			if flat(p - other.Position).Magnitude < spacing + radius + other.Radius then
				return false
			end
		end
		return true
	end

	local function candidate(): Vector3
		return Vector3.new(rng:range(b.MinX, b.MaxX), 0, rng:range(b.MinZ, b.MaxZ))
	end

	local count, attempts = 0, 0
	while count < sc.Trees and attempts < sc.Trees * 40 do
		attempts += 1
		local p = candidate()
		local d = rng:range(1.4, 2.6)
		if free(p, d / 2, sc.TreeSpacing) then
			count += 1
			table.insert(placed, { Position = p, Radius = d / 2 })
			local h = rng:range(16, 32)
			local tree = Parts.model("DeadTree", trees)
			local lean = CFrame.Angles(rng:range(-0.06, 0.06), rng:range(0, math.pi * 2), rng:range(-0.06, 0.06))
			local base = CFrame.new(p) * lean
			block(
				tree,
				"Trunk",
				Vector3.new(h, d, d),
				base * CFrame.new(0, h / 2 - 0.5, 0) * UPRIGHT,
				S.Bark,
				true,
				Enum.PartType.Cylinder
			)
			for _ = 1, rng:int(1, 2) do
				local len = rng:range(4, 9)
				block(
					tree,
					"Branch",
					Vector3.new(0.45, len, 0.45),
					base
						* CFrame.new(0, h * rng:range(0.55, 0.85), 0)
						* CFrame.Angles(0, rng:range(0, math.pi * 2), rng:range(0.6, 1.1))
						* CFrame.new(0, len / 2, 0),
					S.Bark,
					false
				)
			end
			if rng:chance(0.25) then
				local s = rng:range(5, 8)
				block(
					tree,
					"Foliage",
					Vector3.new(s, s, s),
					base * CFrame.new(0, h - 1, 0),
					S.DeadFoliage,
					false,
					Enum.PartType.Ball
				)
			end
		end
	end

	count, attempts = 0, 0
	while count < sc.Rocks and attempts < sc.Rocks * 40 do
		attempts += 1
		local p = candidate()
		local size = Vector3.new(rng:range(3, 9), rng:range(2, 6), rng:range(3, 8))
		local radius = math.max(size.X, size.Z) / 2
		if free(p, radius, 2) then
			count += 1
			table.insert(placed, { Position = p, Radius = radius })
			local style = if rng:chance(0.5) then S.Rock else S.RockDark
			local cf = CFrame.new(p.X, size.Y * 0.3, p.Z)
				* CFrame.Angles(rng:range(-0.2, 0.2), rng:range(0, math.pi), rng:range(-0.2, 0.2))
			block(rocks, "Rock", size, cf, style)
			if rng:chance(0.3) then
				local small = size * 0.45
				block(
					rocks,
					"Rock",
					small,
					cf * CFrame.new(size.X * 0.55, -size.Y * 0.1, size.Z * 0.2) * CFrame.Angles(0.3, 0.8, 0),
					style
				)
			end
		end
	end
end

---------------------------------------------------------------------------

function ZoneBuilder.build(parent: Instance, layout: Layout?): BuiltZone
	local L: Layout = layout or ZoneLayout
	local model = Instance.new("Model")
	model.Name = L.Name .. "Zone"
	model:SetAttribute(Keys.Attributes.Zone, L.Name)

	buildGround(model, L)
	buildTrails(model, L)
	buildCheckpoint(model, L)

	local siteFolder = Parts.model("Sites", model)
	for _, site in L.Sites do
		local builder = sites[site.Kind]
		assert(builder, `No zone site builder "{site.Kind}"`)
		builder(Parts.model(site.Name, siteFolder), siteFrame(site.Position, site.Facing))
	end
	local notes = Parts.model("Notes", model)
	for _, n in L.Notes do
		note(notes, n.Text, n.Position, n.Facing)
	end

	scatter(model, L)

	local points: { SpawnPoint } = {}
	for _, def in L.SpawnPoints do
		table.insert(points, { Id = def.Id, Zone = L.Name, Position = def.Position, Tags = table.clone(def.Tags) })
	end

	model.Parent = parent
	return {
		Name = L.Name,
		Model = model,
		SpawnPoints = points,
		Bounds = L.Bounds,
		SafeZone = L.SafeZone,
		AnomalyBounds = L.AnomalyBounds,
	}
end

return ZoneBuilder
