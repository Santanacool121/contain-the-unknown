--!strict
-- Builds the Blackwood Exclusion Zone from ZoneLayout: forest floor, boundary
-- cliffs, winding trails, the safe checkpoint with its extraction point,
-- abandoned research sites (a catwalk station, a relay with a red beacon tower,
-- a sealed bunker in the cliff), a sagging power line, old fences, story signs,
-- and a seeded scatter of layered conifers, dead snags, rocks and undergrowth
-- that keeps trails and sites clear.
--
-- Performance: plain anchored parts, CanTouch off everywhere, decoration without
-- collision or raycast hits, no shadow-casting lights. Conifers are pyramid
-- tiers of four identical CornerWedges (instanced well by the engine); cables
-- are Beams, not parts. The zone's fog hides everything past ~150 studs.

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

export type SpawnPoint = {
	Id: string,
	Zone: string,
	Position: Vector3,
	Tags: { string },
	Light: number?, -- 0 dark .. 1 lit: closeness to the nearest lamp (anomaly spawn conditions)
	Depth: number?, -- studs from the zone entrance
}

export type BuiltZone = {
	Name: string,
	Model: Model,
	SpawnPoints: { SpawnPoint },
	Bounds: Rect,
	SafeZone: Rect,
	AnomalyBounds: Rect,
	Lamps: { Vector3 }, -- positions of the zone's lights (the Shade avoids them)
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

local function wedge(parent: Instance, name: string, size: Vector3, cf: CFrame, style: Theme.Style): WedgePart
	return Parts.wedge({
		Name = name,
		Size = size,
		CFrame = cf,
		Style = style,
		Parent = parent,
		CanCollide = false,
		CastShadow = false,
	})
end

-- Square pyramid of four CornerWedges: base centred on `base` (ground of the
-- pyramid), `radius` from the axis to each base edge. Decoration (no collision).
local function pyramid(parent: Instance, name: string, base: CFrame, radius: number, height: number, style: Theme.Style)
	for k = 0, 3 do
		Parts.cornerWedge({
			Name = name,
			Size = Vector3.new(radius, height, radius),
			CFrame = base
				* CFrame.new(0, height / 2, 0)
				* CFrame.Angles(0, k * math.pi / 2, 0)
				* CFrame.new(-radius / 2, 0, radius / 2),
			Style = style,
			Parent = parent,
			CanCollide = false,
			CastShadow = false,
		})
	end
end

local function pointLight(parent: BasePart, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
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

-- Birch research station: a corrugated metal block on a plinth with lit glass
-- doors, reached by a raised steel catwalk with railings; a rusted water tank
-- and a failing lamp beside it. Front (catwalk end) faces -Z.
sites.Birch = function(m, cf)
	local floorY = 2
	local wall = S.Corrugated
	block(m, "Plinth", Vector3.new(18, floorY, 14), cf * CFrame.new(0, floorY / 2, 7), S.ConcreteDark)
	Wall.build(m, cf * CFrame.new(0, floorY, 0), "X", 18, 10, 0.8, wall, {
		{ Offset = 0, Width = 5, Bottom = 0, Top = 6.6 },
		{ Offset = -6, Width = 3, Bottom = 4, Top = 6 },
	})
	Wall.build(m, cf * CFrame.new(0, floorY, 14), "X", 18, 10, 0.8, wall, {})
	Wall.build(m, cf * CFrame.new(-9, floorY, 7), "Z", 14, 10, 0.8, wall, {})
	Wall.build(m, cf * CFrame.new(9, floorY, 7), "Z", 14, 10, 0.8, wall, {})
	block(m, "Roof", Vector3.new(19.5, 0.6, 15.5), cf * CFrame.new(0, floorY + 10.3, 7), S.MetalDark)
	-- Low gable roof (two wedges back to back).
	wedge(m, "RoofSlope", Vector3.new(19.5, 2.6, 7.75), cf * CFrame.new(0, floorY + 11.9, 3.125), S.Corrugated)
	wedge(
		m,
		"RoofSlope",
		Vector3.new(19.5, 2.6, 7.75),
		cf * CFrame.new(0, floorY + 11.9, 10.875) * CFrame.Angles(0, math.pi, 0),
		S.Corrugated
	)
	-- Vertical ribs give the front a corrugated look.
	for _, x in { -8.2, -6.6, -4.8, -3.2, 3.2, 4.8, 6.6, 8.2 } do
		block(m, "Rib", Vector3.new(0.3, 10, 0.25), cf * CFrame.new(x, floorY + 5, -0.5), S.MetalDark, false)
	end
	block(m, "Window", Vector3.new(3, 2, 0.2), cf * CFrame.new(-6, floorY + 5, -0.1), S.TintedGlass, false)

	-- Glass double doors, lit from inside, and a fluorescent strip above.
	for _, x in { -1.25, 1.25 } do
		block(m, "DoorGlass", Vector3.new(2.3, 6.4, 0.2), cf * CFrame.new(x, floorY + 3.3, -0.1), S.TintedGlass)
	end
	block(m, "DoorFrame", Vector3.new(5.4, 0.4, 0.5), cf * CFrame.new(0, floorY + 6.7, -0.2), S.MetalDark, false)
	block(m, "DoorMullion", Vector3.new(0.3, 6.4, 0.4), cf * CFrame.new(0, floorY + 3.3, -0.15), S.MetalDark, false)
	local inside =
		block(m, "InteriorGlow", Vector3.new(4.8, 6, 0.2), cf * CFrame.new(0, floorY + 3.2, 2.5), S.LightCold, false)
	inside.Transparency = 0.35
	local strip =
		block(m, "DoorLight", Vector3.new(4, 0.3, 0.5), cf * CFrame.new(0, floorY + 8, -0.6), S.LightCold, false)
	pointLight(strip, Theme.LightColors.Fluorescent, 18, 1.3)
	strip:AddTag(Keys.Tags.FlickerLight)

	-- Raised catwalk with railings, then steps down to the trail.
	local deckY = floorY - 0.15
	block(m, "Catwalk", Vector3.new(4, 0.3, 15.6), cf * CFrame.new(0, deckY, -8.2), S.Grate)
	for _, z in { -14.5, -8.2, -2 } do
		for _, x in { -1.7, 1.7 } do
			block(m, "CatwalkLeg", Vector3.new(0.4, deckY, 0.4), cf * CFrame.new(x, deckY / 2, z), S.MetalDark)
		end
	end
	for _, x in { -2, 2 } do
		for _, z in { -15.6, -12, -8.4, -4.8, -1.2 } do
			block(m, "RailPost", Vector3.new(0.25, 3.4, 0.25), cf * CFrame.new(x, floorY + 1.7, z), S.MetalDark)
		end
		block(m, "Rail", Vector3.new(0.2, 0.2, 14.6), cf * CFrame.new(x, floorY + 3.3, -8.4), S.MetalPanel)
		block(m, "MidRail", Vector3.new(0.15, 0.15, 14.6), cf * CFrame.new(x, floorY + 1.8, -8.4), S.MetalPanel, false)
	end
	for i, h in { 1.4, 0.9, 0.45 } do
		block(m, "Step", Vector3.new(4, h, 1.2), cf * CFrame.new(0, h / 2, -16 - (i - 0.5) * 1.2), S.Grate)
	end

	-- Water tank on legs and an old lamp.
	local tank = cf * CFrame.new(13, 0, 4)
	for _, o in
		{ Vector3.new(-2.2, 0, -2.2), Vector3.new(2.2, 0, -2.2), Vector3.new(-2.2, 0, 2.2), Vector3.new(2.2, 0, 2.2) }
	do
		block(m, "TankLeg", Vector3.new(0.5, 4, 0.5), tank * CFrame.new(o.X, 2, o.Z), S.Rust)
	end
	block(
		m,
		"Tank",
		Vector3.new(9, 7, 7),
		tank * CFrame.new(0, 8.5, 0) * UPRIGHT,
		S.RustDark,
		true,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"TankCap",
		Vector3.new(0.6, 6, 6),
		tank * CFrame.new(0, 13.3, 0) * UPRIGHT,
		S.MetalDark,
		false,
		Enum.PartType.Cylinder
	)
	local lamp = Lights.streetLamp(m, cf * CFrame.new(-11, 0, -5) * CFrame.Angles(0, math.pi, 0), 12, false)
	local bulb = lamp:FindFirstChild("Bulb")
	if bulb then
		bulb:AddTag(Keys.Tags.FlickerLight)
	end
	block(m, "Crate", Vector3.new(3, 3, 3), cf * CFrame.new(-12, 1.5, 6) * CFrame.Angles(0, 0.3, 0), S.Rust)
end

-- Relay 9: broken containment pod (the Void's origin) and a radio mast.
sites.Relay = function(m, cf)
	block(m, "Pad", Vector3.new(26, 0.4, 26), cf, S.Concrete)
	-- Lattice relay tower with a pulsing red beacon that shows through the fog.
	local tower = cf * CFrame.new(-8, 0, 6)
	local height, half = 44, 1.7
	for _, c in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		block(
			m,
			"TowerLeg",
			Vector3.new(0.45, height, 0.45),
			tower * CFrame.new(c.X * half, height / 2, c.Z * half),
			S.Rust
		)
	end
	local level = 6
	local diagonal = math.sqrt((2 * half) ^ 2 + level ^ 2)
	local tilt = math.atan2(2 * half, level)
	local levelIndex = 0
	for y = 0, height - level, level do
		levelIndex += 1
		local dir = if levelIndex % 2 == 0 then 1 else -1
		-- Zig-zag braces on the front and back faces, rings every other level.
		for _, z in { -half, half } do
			block(
				m,
				"TowerBrace",
				Vector3.new(0.25, diagonal, 0.25),
				tower * CFrame.new(0, y + level / 2, z) * CFrame.Angles(0, 0, dir * tilt),
				S.Rust,
				false
			)
		end
		if levelIndex % 2 == 0 then
			for _, z in { -half, half } do
				block(m, "TowerRing", Vector3.new(2 * half, 0.25, 0.25), tower * CFrame.new(0, y, z), S.Rust, false)
			end
		end
	end
	block(
		m,
		"TowerTop",
		Vector3.new(2 * half + 0.6, 0.4, 2 * half + 0.6),
		tower * CFrame.new(0, height, 0),
		S.MetalDark,
		false
	)
	local beacon =
		block(m, "Beacon", Vector3.new(1.6, 2.4, 1.6), tower * CFrame.new(0, height + 1.4, 0), S.Emergency, false)
	pointLight(beacon, Theme.LightColors.Beacon, 40, 2.2)
	beacon:AddTag(Keys.Tags.EmergencyLight)
	-- Soft halo so the beacon reads as a glow in the fog from far away.
	local halo = block(m, "BeaconHalo", Vector3.new(5, 5, 5), beacon.CFrame, S.Emergency, false, Enum.PartType.Ball)
	halo.Transparency = 0.82
	-- Cables from the tower down to the control box.
	block(
		m,
		"GuyWire",
		Vector3.new(0.15, 0.15, 16),
		tower * CFrame.new(4, 6, 5) * CFrame.Angles(0.75, 0.6, 0),
		S.MetalDark,
		false
	)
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

-- Sealed bunker built into the north cliff: a round steel portal between rock
-- buttresses, a half-open door with light behind it, warning signs, rubble and
-- a drainage grate in front. Front faces -Z (towards the trail).
sites.Bunker = function(m, cf)
	-- Rock buttresses and the concrete face set into the cliff.
	block(m, "Face", Vector3.new(26, 22, 3), cf * CFrame.new(0, 11, 7), S.ConcreteDark)
	block(m, "RockLeft", Vector3.new(11, 24, 12), cf * CFrame.new(-14, 11, 4) * CFrame.Angles(0, 0.2, 0.06), S.Cliff)
	block(
		m,
		"RockRight",
		Vector3.new(12, 20, 12),
		cf * CFrame.new(14.5, 9, 4) * CFrame.Angles(0, -0.25, -0.05),
		S.Cliff
	)
	block(m, "RockTop", Vector3.new(30, 10, 12), cf * CFrame.new(0, 21, 5) * CFrame.Angles(0.1, 0, 0.03), S.Cliff)
	block(
		m,
		"Boulder",
		Vector3.new(6, 5, 5),
		cf * CFrame.new(-17.5, 2.5, -4.5) * CFrame.Angles(0.2, 0.7, 0.1),
		S.RockDark
	)

	-- Round steel portal (ring of segments) and the tunnel behind it.
	local radius, segments = 7.2, 16
	local centre = cf * CFrame.new(0, radius, 3.4)
	for k = 0, segments - 1 do
		local a = k * 2 * math.pi / segments
		block(
			m,
			"PortalRing",
			Vector3.new(1.6, 2 * math.pi * radius / segments + 0.25, 2.6),
			centre * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, 0) * CFrame.Angles(0, 0, a),
			S.BunkerSteel,
			false
		)
	end
	block(m, "Tunnel", Vector3.new(12, 12.5, 0.5), cf * CFrame.new(0, 6.6, 5.4), S.MetalDark, false)
	for _, x in { -2.4, 2.4 } do
		block(m, "TunnelLight", Vector3.new(3.6, 0.3, 0.3), cf * CFrame.new(x, 11, 5), S.LightCold, false)
	end
	-- Inner door, slightly open, with warm light spilling out.
	block(m, "DoorFrame", Vector3.new(6, 8, 0.6), cf * CFrame.new(0, 4.4, 4.6), S.MetalPanel, false)
	local glow = block(m, "DoorGlow", Vector3.new(4.4, 7, 0.2), cf * CFrame.new(0, 4, 4.9), S.LightWarm, false)
	pointLight(glow, Theme.LightColors.Warm, 16, 1)
	block(m, "Door", Vector3.new(2.6, 7, 0.3), cf * CFrame.new(1.6, 4, 3.8) * CFrame.Angles(0, -0.5, 0), S.MetalDark)

	-- Steps, platform, rubble.
	block(m, "Platform", Vector3.new(14, 0.8, 6), cf * CFrame.new(0, 0.4, 1.6), S.Concrete)
	for i = 1, 2 do
		block(m, "Step", Vector3.new(8, 0.8 - (i - 1) * 0.4, 1.2), cf * CFrame.new(0, 0.2, -1.4 - i * 1.1), S.Concrete)
	end
	for i, o in
		{ Vector3.new(-6.5, 0, -2.5), Vector3.new(5.5, 0, -2.8), Vector3.new(7.5, 0, -1), Vector3.new(-4, 0, -4) }
	do
		block(
			m,
			"Rubble" .. i,
			Vector3.new(1.6, 0.8, 1.2),
			cf * CFrame.new(o.X, 0.4, o.Z) * CFrame.Angles(0.3, i, 0.2),
			S.Concrete
		)
	end

	-- Round drainage grate in front of the portal.
	block(
		m,
		"GrateRim",
		Vector3.new(0.2, 13, 13),
		cf * CFrame.new(0, 0.1, -12) * UPRIGHT,
		S.MetalDark,
		false,
		Enum.PartType.Cylinder
	)
	block(
		m,
		"Grate",
		Vector3.new(0.22, 11.6, 11.6),
		cf * CFrame.new(0, 0.12, -12) * UPRIGHT,
		S.RustDark,
		false,
		Enum.PartType.Cylinder
	)

	-- Warning signs either side of the portal (original text).
	Sign.build(
		m,
		"WarningSign",
		cf * CFrame.new(-9.6, 5.2, -4.2) * CFrame.Angles(0, 0.15, 0),
		6,
		4,
		"WARNING\nRESTRICTED SITE\nAUTHORISED PERSONNEL ONLY",
		{
			Post = 3.2,
			Stripe = false,
			Panel = S.SignYellow,
			TextColor = Color3.fromRGB(24, 22, 18),
		}
	)
	Sign.build(
		m,
		"StayOutSign",
		cf * CFrame.new(-9.6, 1.4, -4.05) * CFrame.Angles(0, 0.15, 0),
		6,
		1.8,
		"STAY OUT\nBLACKWOOD RESEARCH",
		{
			Post = 0,
			TextColor = Color3.fromRGB(200, 60, 50),
		}
	)
	Sign.build(
		m,
		"HazardSign",
		cf * CFrame.new(10, 5, -4.4) * CFrame.Angles(0, -0.18, 0),
		7,
		4.2,
		"WARNING\nANOMALOUS RADIATION\nSEALED SITE B-7",
		{
			Post = 2.9,
			Stripe = false,
			Panel = S.SignWhite,
			TextColor = Color3.fromRGB(150, 30, 26),
		}
	)

	-- Vines hanging over the portal.
	for i, o in
		{
			Vector3.new(-5.5, 13, 2),
			Vector3.new(-2, 14.5, 2),
			Vector3.new(3.5, 14, 2),
			Vector3.new(6.8, 11.5, 2),
			Vector3.new(-8, 9, 1),
		}
	do
		local len = 4 + (i % 3) * 2
		block(m, "Vine", Vector3.new(0.5, len, 0.5), cf * CFrame.new(o.X, o.Y - len / 2 + 1, o.Z), S.Vine, false)
	end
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
-- Power line and fences
---------------------------------------------------------------------------

-- Wooden poles with a crossarm; Beams between the arms sag like heavy cables.
local function buildPowerLine(parent: Instance, L: Layout)
	local line = Parts.model("PowerLine", parent)
	local poles = L.PowerLine
	local height, sag = 18, 3.2
	local arms: { { Attachment } } = {}
	for i, p in poles do
		-- Arms run across the line: face the next pole (or back to the previous).
		local other = poles[i + 1] or poles[i - 1]
		local along = flat(other - p).Unit
		local leaning = i == #poles
		local base = CFrame.lookAt(p, p + along)
		if leaning then
			base *= CFrame.Angles(0.22, 0, 0.12)
		end
		block(
			line,
			"Pole",
			Vector3.new(height, 0.9, 0.9),
			base * CFrame.new(0, height / 2 - 1, 0) * UPRIGHT,
			S.OldWood,
			true,
			Enum.PartType.Cylinder
		)
		local arm =
			block(line, "Crossarm", Vector3.new(6, 0.4, 0.5), base * CFrame.new(0, height - 2.6, 0), S.OldWood, false)
		local ends = {}
		for _, x in { -2.6, 2.6 } do
			block(
				line,
				"Insulator",
				Vector3.new(0.3, 0.6, 0.3),
				base * CFrame.new(x, height - 2.1, 0),
				S.ConcreteDark,
				false
			)
			local attachment = Instance.new("Attachment")
			attachment.Name = "Cable"
			-- X axis points down, so a Beam's curve makes the cable sag.
			attachment.CFrame = arm.CFrame:ToObjectSpace(
				CFrame.fromMatrix(
					(base * CFrame.new(x, height - 1.8, 0)).Position,
					Vector3.new(0, -1, 0),
					Vector3.new(1, 0, 0)
				)
			)
			attachment.Parent = arm
			table.insert(ends, attachment)
		end
		arms[i] = ends
	end
	for i = 1, #poles - 1 do
		if i ~= L.PowerLineBreak then
			for k = 1, 2 do
				local beam = Instance.new("Beam")
				beam.Name = "Cable"
				beam.Attachment0 = arms[i][k]
				beam.Attachment1 = arms[i + 1][k]
				beam.Width0 = 0.14
				beam.Width1 = 0.14
				beam.FaceCamera = true
				beam.Segments = 12
				beam.CurveSize0 = sag
				beam.CurveSize1 = -sag
				beam.Color = ColorSequence.new(Color3.fromRGB(16, 18, 20))
				beam.LightInfluence = 1
				beam.Transparency = NumberSequence.new(0)
				beam.Parent = arms[i][k].Parent
			end
		end
	end
end

local function buildFences(parent: Instance, L: Layout)
	local fences = Parts.model("Fences", parent)
	local rng = Rng.new(L.Scatter.Seed + 21)
	local spacing = 4
	for _, fence in L.Fences do
		for i = 1, #fence - 1 do
			local a, b = fence[i], fence[i + 1]
			local length = flat(b - a).Magnitude
			local n = math.max(1, math.floor(length / spacing + 0.5))
			for j = 0, n - 1 do
				local p0 = a:Lerp(b, j / n)
				local p1 = a:Lerp(b, (j + 1) / n)
				local tilt = rng:range(-0.12, 0.12)
				block(
					fences,
					"FencePost",
					Vector3.new(0.5, 4, 0.5),
					CFrame.new(p0.X, 1.8, p0.Z) * CFrame.Angles(tilt, 0, rng:range(-0.1, 0.1)),
					S.OldWood
				)
				local mid = (p0 + p1) / 2
				local span = flat(p1 - p0).Magnitude
				for _, y in { 1.4, 2.9 } do
					if rng:chance(0.82) then
						block(
							fences,
							"FenceRail",
							Vector3.new(0.25, 0.45, span + 0.4),
							CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(p1.X, y, p1.Z))
								* CFrame.Angles(0, 0, rng:range(-0.05, 0.05)),
							S.OldWood
						)
					end
				end
			end
			local last = fence[#fence]
			block(fences, "FencePost", Vector3.new(0.5, 4, 0.5), CFrame.new(last.X, 1.8, last.Z), S.OldWood)
		end
	end
end

local function distanceToPolyline(p: Vector3, line: { Vector3 }): number
	local best = math.huge
	for i = 1, #line - 1 do
		best = math.min(best, distanceToSegment(p, line[i], line[i + 1]))
	end
	return best
end

---------------------------------------------------------------------------
-- Scatter: conifers, snags, ridge silhouettes, rocks, undergrowth
---------------------------------------------------------------------------

-- Layered conifer: a tall trunk and 2-3 stacked pyramid tiers, each turned a
-- little so the square bases never line up.
local function conifer(parent: Instance, rng: Rng.Rng, p: Vector3, d: number)
	local h = rng:range(24, 46)
	local tree = Parts.model("Conifer", parent)
	local lean = CFrame.Angles(rng:range(-0.03, 0.03), 0, rng:range(-0.03, 0.03))
	local base = CFrame.new(p) * lean
	block(
		tree,
		"Trunk",
		Vector3.new(h * 0.92, d, d),
		base * CFrame.new(0, h * 0.46 - 0.5, 0) * UPRIGHT,
		S.Bark,
		true,
		Enum.PartType.Cylinder
	)
	local tiers = if h > 36 then 3 else 2
	local step = h * 0.8 / tiers
	local tierHeight = step * 1.4
	local radius = h * rng:range(0.17, 0.22)
	local style = if rng:chance(0.5) then S.Needles else S.NeedlesDark
	local yaw = rng:range(0, math.pi / 2)
	for i = 1, tiers do
		local r = radius * (1 - 0.3 * (i - 1))
		local y = h * 0.18 + (i - 1) * step * 0.9
		yaw += rng:range(0.5, 1)
		pyramid(tree, "Tier", base * CFrame.new(0, y, 0) * CFrame.Angles(0, yaw, 0), r, tierHeight, style)
	end
end

local function snag(parent: Instance, rng: Rng.Rng, p: Vector3, d: number)
	local h = rng:range(14, 26)
	local tree = Parts.model("DeadTree", parent)
	local lean = CFrame.Angles(rng:range(-0.08, 0.08), rng:range(0, math.pi * 2), rng:range(-0.08, 0.08))
	local base = CFrame.new(p) * lean
	block(
		tree,
		"Trunk",
		Vector3.new(h, d, d),
		base * CFrame.new(0, h / 2 - 0.5, 0) * UPRIGHT,
		S.DeadBark,
		true,
		Enum.PartType.Cylinder
	)
	for _ = 1, rng:int(1, 2) do
		local len = rng:range(4, 8)
		block(
			tree,
			"Branch",
			Vector3.new(0.4, len, 0.4),
			base
				* CFrame.new(0, h * rng:range(0.55, 0.85), 0)
				* CFrame.Angles(0, rng:range(0, math.pi * 2), rng:range(0.6, 1.1))
				* CFrame.new(0, len / 2, 0),
			S.DeadBark,
			false
		)
	end
end

-- Fern: three right-triangle fronds fanning out and up from the ground.
local function fern(parent: Instance, rng: Rng.Rng, p: Vector3)
	local model = Parts.model("Fern", parent)
	local length = rng:range(1.8, 3.2)
	local yaw = rng:range(0, math.pi * 2)
	for k = 0, 2 do
		local angle = yaw + k * 2.1 + rng:range(-0.3, 0.3)
		wedge(
			model,
			"Frond",
			Vector3.new(0.12, length * 0.3, length),
			CFrame.new(p.X, 0.2, p.Z)
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(rng:range(0.6, 0.95), 0, 0)
				* CFrame.new(0, 0, -length / 2)
				* CFrame.Angles(0, 0, math.pi / 2 + (if k % 2 == 0 then 0 else math.pi)),
			S.Fern
		)
	end
end

local function scatter(parent: Instance, L: Layout)
	local sc = L.Scatter
	local rng = Rng.new(sc.Seed)
	local b = L.Bounds
	local trees = Parts.model("Trees", parent)
	local snags = Parts.model("Snags", parent)
	local rocks = Parts.model("Rocks", parent)
	local plants = Parts.model("Undergrowth", parent)
	local placed: { { Position: Vector3, Radius: number } } = {}

	local function nearLandmarks(p: Vector3, radius: number): boolean
		for _, pole in L.PowerLine do
			if flat(p - pole).Magnitude < 2.5 + radius then
				return true
			end
		end
		for _, fence in L.Fences do
			if distanceToPolyline(p, fence) < 2 + radius then
				return true
			end
		end
		return false
	end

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
		if nearLandmarks(p, radius) then
			return false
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

	-- Trunks (collidable): conifers, then a few dead snags.
	local function plant(count: number, spacing: number, make: (p: Vector3, d: number) -> ())
		local n, attempts = 0, 0
		while n < count and attempts < count * 40 do
			attempts += 1
			local p = candidate()
			local d = rng:range(1.4, 2.6)
			if free(p, d / 2, spacing) then
				n += 1
				table.insert(placed, { Position = p, Radius = d / 2 })
				make(p, d)
			end
		end
	end
	plant(sc.Trees, sc.TreeSpacing, function(p, d)
		conifer(trees, rng, p, d)
	end)
	plant(sc.Snags, sc.TreeSpacing, function(p, d)
		snag(snags, rng, p, d * 0.8)
	end)

	-- Rocks.
	local count, attempts = 0, 0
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

	-- Silhouette trees standing on the cliff tops (outside the playable area).
	local ridge = Parts.model("RidgeTrees", parent)
	local top = L.CliffHeight - 2
	for i = 1, sc.RidgeTrees do
		local side = i % 3
		local p: Vector3
		if side == 0 then
			p = Vector3.new(rng:range(b.MinX - 10, b.MaxX + 10), top, b.MinZ - rng:range(3, 10))
		elseif side == 1 then
			p = Vector3.new(b.MinX - rng:range(3, 10), top, rng:range(b.MinZ, b.MaxZ - 20))
		else
			p = Vector3.new(b.MaxX + rng:range(3, 10), top, rng:range(b.MinZ, b.MaxZ - 20))
		end
		local h = rng:range(22, 38)
		pyramid(ridge, "RidgeTree", CFrame.new(p) * CFrame.Angles(0, rng:range(0, 1.5), 0), h * 0.2, h, S.NeedlesFar)
	end

	-- Undergrowth (no collision): may grow up to the trail edge but not on it.
	local trailEdge = L.TrailWidth / 2 + 0.6
	local function groundSpot(): Vector3?
		for _ = 1, 30 do
			local p = candidate()
			if
				ZoneBuilder.inRect(p, b, -sc.EdgeMargin)
				and not ZoneBuilder.inRect(p, L.SafeZone, 2)
				and ZoneBuilder.distanceToTrails(p, L) > trailEdge
			then
				local clear = true
				for _, site in L.Sites do
					if flat(p - site.Position).Magnitude < site.Clearance * 0.75 then
						clear = false
						break
					end
				end
				if clear then
					return p
				end
			end
		end
		return nil
	end
	-- Ferns and flowers prefer the trail sides, like the paths in the reference art.
	local function trailSide(): Vector3?
		local trail = L.Trails[rng:int(1, #L.Trails)]
		local i = rng:int(1, #trail - 1)
		local a, c = trail[i], trail[i + 1]
		local along = a:Lerp(c, rng:range(0, 1))
		local dir = flat(c - a).Unit
		local side = Vector3.new(-dir.Z, 0, dir.X) * (if rng:chance(0.5) then 1 else -1)
		local p = along + side * rng:range(trailEdge + 0.4, trailEdge + 6)
		if
			ZoneBuilder.distanceToTrails(p, L) > trailEdge
			and not ZoneBuilder.inRect(p, L.SafeZone, 2)
			and ZoneBuilder.inRect(p, b, -sc.EdgeMargin)
		then
			return p
		end
		return nil
	end

	for i = 1, sc.Ferns do
		local p = if i % 3 == 0 then groundSpot() else trailSide()
		if p then
			fern(plants, rng, p)
		end
	end
	for _ = 1, sc.Bushes do
		local p = groundSpot()
		if p then
			local s = Vector3.new(rng:range(4, 7), rng:range(2.4, 4), rng:range(4, 7))
			block(plants, "Bush", s, CFrame.new(p.X, s.Y * 0.3, p.Z), S.Bush, false, Enum.PartType.Ball)
		end
	end
	for _ = 1, sc.GroundCover do
		local p = trailSide()
		if p then
			for k = 1, 3 do
				local size = rng:range(1.4, 2.6)
				local o = Vector3.new(rng:range(-1.6, 1.6), 0, rng:range(-1.6, 1.6))
				block(
					plants,
					"Leaf" .. k,
					Vector3.new(0.12, size, size),
					CFrame.new(p.X + o.X, 0.08 + k * 0.02, p.Z + o.Z)
						* CFrame.Angles(0, 0, rng:range(-0.1, 0.1))
						* UPRIGHT,
					S.LilyPad,
					false,
					Enum.PartType.Cylinder
				)
			end
		end
	end
	for _ = 1, sc.Flowers do
		local p = trailSide()
		if p then
			block(
				plants,
				"Flower",
				Vector3.new(0.3, 0.3, 0.3),
				CFrame.new(p.X, 0.3, p.Z),
				S.Flower,
				false,
				Enum.PartType.Ball
			)
		end
	end

	-- Puddles on the trails.
	for _ = 1, sc.Puddles do
		local trail = L.Trails[rng:int(1, #L.Trails)]
		local i = rng:int(1, #trail - 1)
		local p = trail[i]:Lerp(trail[i + 1], rng:range(0.15, 0.85))
		if not ZoneBuilder.inRect(p, L.SafeZone, 2) then
			local s = rng:range(2.5, 5)
			block(
				plants,
				"Puddle",
				Vector3.new(0.06, s, s * rng:range(0.6, 1)),
				CFrame.new(p.X + rng:range(-1.5, 1.5), 0.22, p.Z + rng:range(-1.5, 1.5)) * UPRIGHT,
				S.Puddle,
				false,
				Enum.PartType.Cylinder
			)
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

	buildPowerLine(model, L)
	buildFences(model, L)
	scatter(model, L)

	-- Light at each spawn point: 1 next to a lamp, falling to 0 at LightReach studs.
	local lamps: { Vector3 } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Light") and d.Enabled and d.Parent and d.Parent:IsA("BasePart") then
			table.insert(lamps, (d.Parent :: BasePart).CFrame.Position)
		end
	end
	local points: { SpawnPoint } = {}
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
			Depth = math.max(0, L.Bounds.MaxZ - def.Position.Z),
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

return ZoneBuilder
