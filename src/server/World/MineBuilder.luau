--!strict
-- Builds The Hollow Mines (Phase 7B) from MineLayout: an enclosed grid of rock
-- tunnels, a high central cavern, a research station, a machinery hall, a crystal
-- grotto and a hidden pocket, with timber supports, caged lamps, rails, carts,
-- glowing crystals, story signs and the safe lift checkpoint. Also builds the
-- hub-side lift headframe (buildHubLift).
--
-- Performance: walls, ceilings and floors are merged into long runs (one part per
-- straight stretch of the same height); one floor slab and one cap slab cover the
-- whole mine; decoration has no collision; lamps are PointLights without shadows,
-- only on every other timber support. Returns the same BuiltZone shape as
-- ZoneBuilder, so AnomalyService treats both zones alike.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Hazard = require(script.Parent.Components.Hazard)
local MineLayout = require(script.Parent.MineLayout)
local Parts = require(script.Parent.Components.Parts)
local Rng = require(script.Parent.Parent.Util.Rng)
local Sign = require(script.Parent.Components.Sign)
local Theme = require(script.Parent.Theme)
local ZoneBuilder = require(script.Parent.ZoneBuilder)

type Layout = typeof(MineLayout)

local S = Theme.Styles
local LIFT_TAG_ATTRIBUTE = "LiftTo" -- on lift call parts: the zone (or "Hub") it goes to

local MineBuilder = {}
MineBuilder.LiftAttribute = LIFT_TAG_ATTRIBUTE

local function block(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	style: Theme.Style,
	collide: boolean?
): Part
	return Parts.block({
		Name = name,
		Size = size,
		CFrame = cf,
		Style = style,
		Parent = parent,
		CanCollide = collide ~= false,
		CastShadow = if collide == false then false else nil,
	})
end

local function pointLight(part: BasePart, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = part
end

-- Grid helpers -------------------------------------------------------------

local function kindAt(L: Layout, r: number, c: number): string
	local row = L.Map[r + 1]
	if row == nil or c < 0 or c >= #row then
		return "#"
	end
	return string.sub(row, c + 1, c + 1)
end

local function isOpen(L: Layout, r: number, c: number): boolean
	return kindAt(L, r, c) ~= "#"
end

local function heightAt(L: Layout, r: number, c: number): number
	return L.Heights[kindAt(L, r, c)] or 0
end

-- West / north edges of a cell in world coordinates.
local function cellWest(L: Layout, c: number): number
	return L.Origin.X + c * L.Cell
end
local function cellNorth(L: Layout, r: number): number
	return L.Origin.Z - r * L.Cell
end

-- Rock shell: floor, cap, ceilings, walls ----------------------------------

-- Styles of the shell's parts. Site Zero (Phase 7C) passes concrete ones.
export type ShellStyles = { Floor: Theme.Style, Cap: Theme.Style, Ceiling: Theme.Style, Wall: Theme.Style }
local MINE_SHELL: ShellStyles =
	{ Floor = S.MineFloor, Cap = S.MineRockDark, Ceiling = S.MineRockDark, Wall = S.MineRock }

local function buildShell(parent: Instance, L: any, styles: ShellStyles?)
	local st = styles or MINE_SHELL
	local shell = Parts.model("Shell", parent)
	local b = L.Bounds
	local w, d = b.MaxX - b.MinX, b.MaxZ - b.MinZ
	local cx, cz = (b.MinX + b.MaxX) / 2, (b.MinZ + b.MaxZ) / 2
	block(shell, "Floor", Vector3.new(w + 8, 2, d + 8), CFrame.new(cx, -1, cz), st.Floor)
	block(shell, "Cap", Vector3.new(w + 8, 4, d + 8), CFrame.new(cx, L.CapHeight + 2, cz), st.Cap)
	local rows, cols = #L.Map, #L.Map[1]
	local T = L.WallThickness

	-- Ceilings: runs of open cells in a row with the same height below the cap.
	for r = 0, rows - 1 do
		local c = 0
		while c < cols do
			local h = heightAt(L, r, c)
			if isOpen(L, r, c) and h < L.CapHeight then
				local start = c
				while c + 1 < cols and isOpen(L, r, c + 1) and heightAt(L, r, c + 1) == h do
					c += 1
				end
				local x0, x1 = cellWest(L, start), cellWest(L, c + 1)
				local z = cellNorth(L, r) - L.Cell / 2
				block(
					shell,
					"Ceiling",
					Vector3.new(x1 - x0, 2, L.Cell),
					CFrame.new((x0 + x1) / 2, h + 1, z),
					st.Ceiling
				)
			end
			c += 1
		end
	end

	-- Walls along north/south cell edges (run along X), then west/east (run along Z).
	-- Between an open cell and rock: a full wall in the rock. Between two open cells
	-- of different heights: a header from the lower ceiling up to the higher one.
	local function edgeRuns(alongX: boolean)
		local outer = if alongX then rows else cols
		local inner = if alongX then cols else rows
		for e = 0, outer do -- edge line index between e-1 and e
			local i = 0
			while i < inner do
				local function sideInfo(k: number): (boolean, number, boolean, number)
					local ra, ca, rb, cb
					if alongX then
						ra, ca, rb, cb = e - 1, k, e, k
					else
						ra, ca, rb, cb = k, e - 1, k, e
					end
					return isOpen(L, ra, ca), heightAt(L, ra, ca), isOpen(L, rb, cb), heightAt(L, rb, cb)
				end
				local oa, ha, ob, hb = sideInfo(i)
				local kind, height, bottom, side
				if oa ~= ob then
					kind, height, bottom, side = "Wall", if oa then ha else hb, 0, if oa then 1 else -1
				elseif oa and ob and ha ~= hb then
					kind, height, bottom, side = "Header", math.max(ha, hb), math.min(ha, hb), 0
				end
				if kind == nil then
					i += 1
					continue
				end
				local start = i
				while i + 1 < inner do
					local oa2, ha2, ob2, hb2 = sideInfo(i + 1)
					local same
					if kind == "Wall" then
						same = oa2 ~= ob2 and (if oa2 then ha2 else hb2) == height and (if oa2 then 1 else -1) == side
					else
						same = oa2 and ob2 and math.max(ha2, hb2) == height and math.min(ha2, hb2) == bottom
					end
					if not same then
						break
					end
					i += 1
				end
				local len = (i - start + 1) * L.Cell
				local thick = if kind == "Wall" then T else 1
				-- `side` 1: rock is on the far side (b); -1: rock is on the near side (a).
				local offset = side * thick / 2
				local h = height - bottom
				local cf
				if alongX then
					local x = cellWest(L, start) + len / 2
					local z = cellNorth(L, e) - offset
					cf = CFrame.new(x, bottom + h / 2, z)
					block(shell, kind, Vector3.new(len + (if kind == "Wall" then T * 2 else 0), h, thick), cf, st.Wall)
				else
					local z = cellNorth(L, start) - len / 2
					local x = cellWest(L, e) + offset
					cf = CFrame.new(x, bottom + h / 2, z)
					block(shell, kind, Vector3.new(thick, h, len), cf, st.Wall)
				end
				i += 1
			end
		end
	end
	edgeRuns(true)
	edgeRuns(false)
end

-- Supports and lamps --------------------------------------------------------

local function buildSupports(parent: Instance, L: Layout): number
	local folder = Parts.model("Supports", parent)
	local rows, cols = #L.Map, #L.Map[1]
	local lamps = 0
	for r = 0, rows - 1 do
		for c = 0, cols - 1 do
			local k = kindAt(L, r, c)
			if (k == "." or k == "S") and (r + c) % 2 == 0 then
				local n, s, e, w = isOpen(L, r - 1, c), isOpen(L, r + 1, c), isOpen(L, r, c + 1), isOpen(L, r, c - 1)
				local alongZ = n and s and not e and not w
				local alongX = e and w and not n and not s
				if alongZ or alongX then
					local h = heightAt(L, r, c)
					local centre = L.cell(r, c)
					local axis = if alongZ then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
					local half = L.Cell / 2 - 1
					for _, sgn in { -1, 1 } do
						block(
							folder,
							"Post",
							Vector3.new(1.2, h, 1.2),
							CFrame.new(centre + axis * sgn * half + Vector3.new(0, h / 2, 0)),
							S.Timber
						)
					end
					local beamSize = if alongZ then Vector3.new(L.Cell, 1.2, 1.4) else Vector3.new(1.4, 1.2, L.Cell)
					block(folder, "Beam", beamSize, CFrame.new(centre + Vector3.new(0, h - 0.6, 0)), S.Timber, false)
					if (r + c) % 4 == 0 or k == "S" then
						lamps += 1
						local bulb = block(
							folder,
							"MineLamp",
							Vector3.new(0.7, 0.7, 0.7),
							CFrame.new(centre + Vector3.new(0, h - 1.6, 0)),
							S.LightWarm,
							false
						)
						bulb.Shape = Enum.PartType.Ball
						block(
							folder,
							"LampCage",
							Vector3.new(1, 0.25, 1),
							CFrame.new(centre + Vector3.new(0, h - 1.15, 0)),
							S.MetalDark,
							false
						)
						pointLight(bulb, Color3.fromRGB(255, 196, 140), 22, if k == "S" then 1.6 else 1.1)
						if (r * 7 + c) % 5 == 0 then
							bulb:AddTag(Keys.Tags.FlickerLight)
						end
					end
				end
			end
		end
	end
	return lamps
end

-- Rails ----------------------------------------------------------------------

local function buildRails(parent: Instance, L: Layout)
	local folder = Parts.model("Rails", parent)
	for _, rail in L.Rails do
		for i = 1, #rail - 1 do
			local a = L.cell(rail[i][1], rail[i][2])
			local b = L.cell(rail[i + 1][1], rail[i + 1][2])
			local dir = (b - a).Unit
			local len = (b - a).Magnitude + 1.4
			local mid = (a + b) / 2
			local side = Vector3.new(-dir.Z, 0, dir.X)
			local cf = CFrame.lookAt(mid, mid + dir)
			for _, sgn in { -1, 1 } do
				block(
					folder,
					"Rail",
					Vector3.new(0.3, 0.3, len),
					cf + side * sgn * 1.6 + Vector3.new(0, 0.35, 0),
					S.RailSteel,
					false
				)
			end
			-- Sleepers every 8 studs (Phase 7B performance pass: was 6; same look).
			local steps = math.floor(len / 8)
			for k = 0, steps do
				local p = a + dir * (k * 8)
				block(
					folder,
					"Sleeper",
					Vector3.new(4.6, 0.25, 0.9),
					CFrame.lookAt(p, p + dir) + Vector3.new(0, 0.12, 0),
					S.Timber,
					false
				)
			end
		end
	end
end

-- Crystals ------------------------------------------------------------------

local function crystal(parent: Instance, rng: Rng.Rng, base: Vector3, size: number, color: Color3, light: boolean)
	local m = Parts.model("Crystal", parent)
	local shards = 3 + math.floor(size * 2)
	for i = 1, shards do
		local h = rng:range(2.5, 5) * size
		local w = rng:range(0.8, 1.4) * size
		local offset = if i == 1 then Vector3.zero else rng:inDisc(Vector3.zero, 2.2 * size)
		local tilt = CFrame.Angles(rng:range(-0.45, 0.45), rng:range(0, 6.28), rng:range(-0.45, 0.45))
		local part = block(
			m,
			"Shard",
			Vector3.new(w, h, w),
			CFrame.new(base + offset) * tilt * CFrame.new(0, h / 2 - 0.3, 0),
			if i == 1 then S.CrystalCore else S.CrystalGlass,
			i == 1 and size >= 2.5 -- only the great formation blocks the way
		)
		part.Color = color
		if i == 1 and light then
			pointLight(part, color, 14 + size * 6, 1.4)
		end
	end
	return m
end

-- Notes -----------------------------------------------------------------------

-- Map directions in world space. Row 0 is the north edge at the largest Z (rows
-- count towards -Z), so north is +Z here. (Phase 7C fix: N and S were swapped,
-- which hung north/south notes on the opposite side of their cell.)
local WALL_DIRS = {
	N = Vector3.new(0, 0, 1),
	S = Vector3.new(0, 0, -1),
	E = Vector3.new(1, 0, 0),
	W = Vector3.new(-1, 0, 0),
}

local function note(parent: Instance, L: any, n: any, textColor: Color3?)
	local dir = WALL_DIRS[n.Wall]
	local centre = L.cell(n.Cell[1], n.Cell[2])
	local p = centre + dir * (L.Cell / 2 - 0.3) + Vector3.new(0, 5, 0)
	Sign.build(parent, "Note", CFrame.lookAt(p, p - dir), 9, 3.4, n.Text, {
		Stripe = false,
		TextColor = textColor or Color3.fromRGB(214, 196, 168),
	})
end

-- Sites -------------------------------------------------------------------------

local sites: { [string]: (m: Model, L: Layout, at: Vector3, site: any, rng: Rng.Rng) -> () } = {}

sites.Checkpoint = function(m, L, at)
	local r = L.SafeZone
	local w, d = r.MaxX - r.MinX, r.MaxZ - r.MinZ
	local centre = Vector3.new((r.MinX + r.MaxX) / 2, 0, (r.MinZ + r.MaxZ) / 2)
	block(m, "Pad", Vector3.new(w - 2, 0.3, d - 2), CFrame.new(centre + Vector3.new(0, 0.15, 0)), S.Concrete)
	Hazard.lineBorder(m, CFrame.new(centre + Vector3.new(0, 0.32, 0)), w - 4, d - 4, 0.8)
	-- Sandbags across the checkpoint exit (east side), leaving the tunnel mouth open.
	block(m, "Sandbags", Vector3.new(2.4, 2.4, 10), CFrame.new(r.MaxX - 4, 1.2, r.MinZ + 8), S.Canvas)
	block(m, "Crate", Vector3.new(4, 4, 4), CFrame.new(at + Vector3.new(4, 2, -8)) * CFrame.Angles(0, 0.3, 0), S.Rust)
	block(m, "Crate", Vector3.new(3, 3, 3), CFrame.new(at + Vector3.new(8, 1.5, -10)), S.MetalPanel)
	-- Extraction square in front of the lift.
	local lift = L.MineLift.Position
	Hazard.floorBorder(m, CFrame.new(lift + L.MineLift.Facing * 10 + Vector3.new(0, 0.32, 0)), 12, 12, 1, 2)
	local signPos = lift + L.MineLift.Facing * 10 + Vector3.new(0, 7, 13)
	Sign.build(
		m,
		"ExtractionSign",
		CFrame.lookAt(signPos, signPos + Vector3.new(0, 0, -1)),
		12,
		3.2,
		"EXTRACTION POINT\nTAKE THE LIFT TO THE SURFACE"
	)
end

sites.ResearchStation = function(m, _L, at, _site, rng)
	-- Abandoned field lab: benches, cabinets, a dead terminal and a cracked sample tube.
	for i = -1, 1 do
		local p = at + Vector3.new(i * 7, 0, -4)
		block(m, "Bench", Vector3.new(5, 3, 2.4), CFrame.new(p + Vector3.new(0, 1.5, 0)), S.MetalPanel)
		block(
			m,
			"Clutter",
			Vector3.new(1.2, 0.8, 0.8),
			CFrame.new(p + Vector3.new(rng:range(-1.5, 1.5), 3.4, 0)),
			S.Rust,
			false
		)
	end
	local screen =
		block(m, "Terminal", Vector3.new(3, 2, 0.3), CFrame.new(at + Vector3.new(0, 4.6, -5.1)), S.Screen, false)
	screen.Transparency = 0.35
	block(m, "Cabinet", Vector3.new(3, 7, 2), CFrame.new(at + Vector3.new(-13, 3.5, 4)), S.MetalDark)
	block(
		m,
		"Cabinet",
		Vector3.new(3, 7, 2),
		CFrame.new(at + Vector3.new(13, 3.5, 4)) * CFrame.Angles(0, 0, 0.12),
		S.MetalDark
	)
	local tube =
		block(m, "SampleTube", Vector3.new(3, 6, 3), CFrame.new(at + Vector3.new(0, 3, 6)), S.TintedGlass, true)
	tube.Shape = Enum.PartType.Cylinder
	tube.CFrame = CFrame.new(at + Vector3.new(0, 3, 6)) * CFrame.Angles(0, 0, math.pi / 2)
	tube.Size = Vector3.new(6, 3, 3)
	block(m, "TubeBase", Vector3.new(4, 0.6, 4), CFrame.new(at + Vector3.new(0, 0.3, 6)), S.MetalDark)
	local residue =
		block(m, "Residue", Vector3.new(2.4, 0.2, 2.4), CFrame.new(at + Vector3.new(0, 0.7, 6)), S.CrystalCore, false)
	residue.Color = Color3.fromRGB(70, 220, 200)
	Hazard.floorStripes(m, CFrame.new(at + Vector3.new(0, 0.05, 10)), 12, 1.4, 1.5)
end

sites.Machinery = function(m, _L, at)
	-- Generator room: a big ore crusher, two control cabinets with orange dials.
	block(m, "Crusher", Vector3.new(10, 8, 7), CFrame.new(at + Vector3.new(-6, 4, 2)), S.RustDark)
	block(m, "Hopper", Vector3.new(8, 3, 6), CFrame.new(at + Vector3.new(-6, 9.5, 2)), S.Rust)
	local wheel = block(m, "Flywheel", Vector3.new(1, 8, 8), CFrame.new(at + Vector3.new(0, 4.5, 2)), S.MetalDark)
	wheel.Shape = Enum.PartType.Cylinder
	for i = 0, 1 do
		local p = at + Vector3.new(8 + i * 4, 0, -8)
		block(m, "ControlCabinet", Vector3.new(3.4, 8, 2), CFrame.new(p + Vector3.new(0, 4, 0)), S.MetalPanel)
		for row = 0, 2 do
			block(
				m,
				"Dial",
				Vector3.new(2.4, 0.5, 0.2),
				CFrame.new(p + Vector3.new(0, 5.5 - row * 1.4, 1.05)),
				S.DialGlow,
				false
			)
		end
	end
	local alarm =
		block(m, "AlarmLamp", Vector3.new(0.8, 0.8, 0.8), CFrame.new(at + Vector3.new(14, 10, -9)), S.Emergency, false)
	alarm:AddTag(Keys.Tags.EmergencyLight)
	pointLight(alarm, Color3.fromRGB(255, 40, 28), 16, 1)
end

sites.Collapse = function(m, _L, at, _site, rng)
	-- Fallen roof: a heap of slabs and a snapped support blocking part of the tunnel.
	for _ = 1, 6 do
		local size = Vector3.new(rng:range(3, 6), rng:range(1.5, 3.5), rng:range(3, 6))
		block(
			m,
			"Rubble",
			size,
			CFrame.new(at + rng:inDisc(Vector3.zero, 4) + Vector3.new(0, size.Y / 2 - 0.3, 0))
				* CFrame.Angles(rng:range(-0.3, 0.3), rng:range(0, 6.28), rng:range(-0.3, 0.3)),
			S.MineRock
		)
	end
	block(
		m,
		"BrokenPost",
		Vector3.new(1.2, 9, 1.2),
		CFrame.new(at + Vector3.new(3, 2.5, 3)) * CFrame.Angles(0.9, 0, 0.4),
		S.Timber,
		false
	)
end

sites.Cart = function(m, _L, at, site)
	local cf = CFrame.new(at + Vector3.new(0, 1.9, 0))
	if site.Tipped then
		cf = CFrame.new(at + Vector3.new(2, 1.6, 0)) * CFrame.Angles(0, 0.5, 1.3)
	end
	block(m, "CartBody", Vector3.new(4, 2.6, 5.5), cf, S.Rust)
	block(m, "CartLoad", Vector3.new(3.4, 0.8, 4.8), cf * CFrame.new(0, 1.3, 0), S.MineRockDark, false)
	for _, z in { -1.8, 1.8 } do
		local wheel = block(m, "Wheel", Vector3.new(4.4, 1.2, 1.2), cf * CFrame.new(0, -1.4, z), S.MetalDark, false)
		wheel.Shape = Enum.PartType.Cylinder
	end
end

sites.Camp = function(m, _L, at)
	-- Someone stayed here: a cot, a lantern that is out, tins.
	block(m, "Cot", Vector3.new(3, 1.2, 7), CFrame.new(at + Vector3.new(-3, 0.6, 0)), S.Canvas)
	block(m, "Lantern", Vector3.new(0.7, 1.1, 0.7), CFrame.new(at + Vector3.new(0, 0.55, 2)), S.MetalDark, false)
	block(m, "Crate", Vector3.new(2.5, 2.5, 2.5), CFrame.new(at + Vector3.new(3, 1.25, -2)), S.OldWood)
	for i = 0, 2 do
		block(
			m,
			"Tin",
			Vector3.new(0.5, 0.6, 0.5),
			CFrame.new(at + Vector3.new(2.5 + i * 0.6, 2.8, -2)),
			S.RustDark,
			false
		)
	end
end

sites.Barricade = function(m, _L, at)
	-- Half-open barricade across the haulage side tunnel: hazard planks, a gap to pass.
	for i, y in { 1.2, 3.2 } do
		local plank = block(
			m,
			"Plank",
			Vector3.new(8, 0.6, 0.5),
			CFrame.new(at + Vector3.new(-3.5, y, 0)) * CFrame.Angles(0, 0, if i == 1 then 0.1 else -0.08),
			S.HazardYellow,
			false
		)
		plank.Name = "Barricade"
	end
	block(m, "BarricadePost", Vector3.new(0.8, 5, 0.8), CFrame.new(at + Vector3.new(-7.4, 2.5, 0)), S.Timber)
	Sign.build(m, "KeepOut", CFrame.new(at + Vector3.new(-3.5, 5.6, 0.4)), 5, 1.6, "NO ENTRY", { Stripe = false })
end

sites.Drill = function(m, _L, at)
	-- An abandoned tunnelling drill nosed into the cavern wall.
	local cf = CFrame.new(at + Vector3.new(0, 3.2, 0)) * CFrame.Angles(0, math.pi / 2, 0)
	block(m, "DrillBody", Vector3.new(6, 5, 12), cf, S.HazardYellow)
	block(m, "DrillCab", Vector3.new(5, 3, 4), cf * CFrame.new(0, 3.6, 3), S.MetalDark)
	local bit = block(m, "DrillBit", Vector3.new(4, 5, 5), cf * CFrame.new(0, 0, -8), S.RailSteel)
	bit.Shape = Enum.PartType.Cylinder
	bit.CFrame = cf * CFrame.new(0, 0, -8) * CFrame.Angles(0, math.pi / 2, 0)
	for _, x in { -3.4, 3.4 } do
		block(m, "Track", Vector3.new(1.4, 1.6, 12), cf * CFrame.new(x, -2.4, 0), S.MetalDark)
	end
end

-- Lifts -------------------------------------------------------------------------

-- A cage lift with a call panel. `to` is where the panel's prompt sends players.
local function liftCage(
	parent: Instance,
	at: Vector3,
	facing: Vector3,
	to: string,
	label: string,
	object: string?
): Model
	local m = Parts.model("Lift", parent)
	local cf = CFrame.lookAt(at, at + facing)
	block(m, "CageFloor", Vector3.new(8, 0.6, 8), cf * CFrame.new(0, 0.3, 0), S.Grate)
	for _, x in { -4, 4 } do
		for _, z in { -4, 4 } do
			block(m, "CagePost", Vector3.new(0.6, 10, 0.6), cf * CFrame.new(x, 5, z), S.Rust)
		end
	end
	block(m, "CageRoof", Vector3.new(8.6, 0.6, 8.6), cf * CFrame.new(0, 10.2, 0), S.RustDark)
	-- Bars on three sides; the front (facing) is the open gate.
	for _, side in { -1, 1 } do
		for k = -1, 1 do
			block(m, "Bar", Vector3.new(0.2, 9.4, 0.2), cf * CFrame.new(side * 4, 5, k * 2), S.RailSteel, false)
		end
	end
	for k = -1, 1 do
		block(m, "Bar", Vector3.new(0.2, 9.4, 0.2), cf * CFrame.new(k * 2, 5, 4), S.RailSteel, false)
	end
	block(m, "BackWall", Vector3.new(8, 10, 0.4), cf * CFrame.new(0, 5, 4.4), S.MetalDark)
	local panel = block(m, "LiftCall", Vector3.new(1.6, 2.2, 0.6), cf * CFrame.new(5.6, 4, -3.6), S.MetalPanel)
	panel:SetAttribute(LIFT_TAG_ATTRIBUTE, to)
	panel:SetAttribute("LiftLabel", label)
	panel:SetAttribute("LiftObject", object or "Mine lift")
	local button =
		block(m, "CallLight", Vector3.new(0.6, 0.6, 0.2), cf * CFrame.new(5.6, 4.4, -3.95), S.DialGlow, false)
	pointLight(button, Color3.fromRGB(255, 150, 60), 6, 0.8)
	local lamp = block(m, "CageLamp", Vector3.new(0.8, 0.8, 0.8), cf * CFrame.new(0, 9.4, 0), S.LightWarm, false)
	pointLight(lamp, Color3.fromRGB(255, 210, 160), 16, 1.3)
	return m
end

-- Arrival points: in front of each cage, facing out of it.
function MineBuilder.arrival(L: Layout?, where: string): CFrame
	local layout: Layout = L or MineLayout
	local lift = if where == "Hub" then layout.HubLift else layout.MineLift
	local p = lift.Position + lift.Facing * 9 + Vector3.new(0, 3, 0)
	return CFrame.lookAt(p, p + lift.Facing)
end

-- The headframe over the shaft in the hub: a steel tower, the cage and a sign.
function MineBuilder.buildHubLift(parent: Instance, layout: Layout?): Model
	local L: Layout = layout or MineLayout
	local at, facing = L.HubLift.Position, L.HubLift.Facing
	local m = Parts.model("MineHead", parent)
	local cf = CFrame.lookAt(at, at + facing)
	block(m, "Pad", Vector3.new(16, 0.4, 16), cf * CFrame.new(0, 0.2, 0), S.Concrete)
	Hazard.lineBorder(m, cf * CFrame.new(0, 0.42, -2), 14, 18, 0.8)
	for _, x in { -6, 6 } do
		for _, z in { -6, 6 } do
			block(m, "Leg", Vector3.new(1.2, 30, 1.2), cf * CFrame.new(x * 0.8, 15, z * 0.8), S.Rust)
		end
		block(m, "Brace", Vector3.new(0.8, 1, 10), cf * CFrame.new(x * 0.8, 14, 0), S.RustDark, false)
		block(m, "Brace", Vector3.new(0.8, 1, 10), cf * CFrame.new(x * 0.8, 24, 0), S.RustDark, false)
	end
	block(m, "Head", Vector3.new(11, 2, 11), cf * CFrame.new(0, 30, 0), S.RustDark)
	local wheel = block(m, "Sheave", Vector3.new(1, 7, 7), cf * CFrame.new(0, 33, 0), S.MetalDark, false)
	wheel.Shape = Enum.PartType.Cylinder
	liftCage(m, at, facing, "HollowMines", "Descend to The Hollow Mines")
	local signPos = at + facing * 6 + Vector3.new(0, 13, 0)
	Sign.build(
		m,
		"MineSign",
		CFrame.lookAt(signPos, signPos + facing),
		14,
		3.6,
		"THE HOLLOW MINES\nFIELD INVESTIGATORS ONLY",
		{ Post = 13 }
	)
	return m
end

-- Build ---------------------------------------------------------------------------

function MineBuilder.build(parent: Instance, layout: Layout?): ZoneBuilder.BuiltZone
	local L: Layout = layout or MineLayout
	local rng = Rng.new(7007)
	local model = Instance.new("Model")
	model.Name = L.Name .. "Zone"
	model:SetAttribute(Keys.Attributes.Zone, L.Name)

	buildShell(model, L)
	buildSupports(model, L)
	buildRails(model, L)

	-- Work-light towers in the cavern: a lattice mast, a cross-arm and two
	-- caged lamps aimed down (one PointLight per tower, no shadows).
	local towers = Parts.model("WorkLights", model)
	for _, ref in L.WorkLights do
		local base = L.cell(ref[1], ref[2])
		block(towers, "Mast", Vector3.new(1, 16, 1), CFrame.new(base + Vector3.new(0, 8, 0)), S.Rust)
		block(towers, "MastFoot", Vector3.new(3, 0.6, 3), CFrame.new(base + Vector3.new(0, 0.3, 0)), S.MetalDark)
		block(
			towers,
			"CrossArm",
			Vector3.new(5, 0.6, 0.6),
			CFrame.new(base + Vector3.new(0, 15.6, 0)),
			S.RustDark,
			false
		)
		for _, side in { -1, 1 } do
			local lamp = block(
				towers,
				"WorkLamp",
				Vector3.new(1.4, 1, 1),
				CFrame.new(base + Vector3.new(side * 2.2, 15, 0)),
				S.LightWarm,
				false
			)
			if side == 1 then
				pointLight(lamp, Color3.fromRGB(255, 200, 150), 42, 1.25)
			end
		end
	end

	local crystals = Parts.model("Crystals", model)
	for _, c in L.Crystals do
		crystal(crystals, rng, L.cell(c.Cell[1], c.Cell[2]), c.Size, L.CrystalColors[c.Color], c.Light == true)
	end

	local siteFolder = Parts.model("Sites", model)
	for _, site in L.Sites do
		local builder = sites[site.Kind]
		assert(builder, `No mine site builder "{site.Kind}"`)
		builder(Parts.model(site.Kind, siteFolder), L, L.cell(site.Cell[1], site.Cell[2]), site, rng)
	end
	liftCage(siteFolder, L.MineLift.Position, L.MineLift.Facing, "Hub", "Ride the lift to the surface")

	local notes = Parts.model("Notes", model)
	for _, n in L.Notes do
		note(notes, L, n)
	end

	-- Loose rocks along the tunnels (decoration).
	local loose = Parts.model("LooseRocks", model)
	local rows, cols = #L.Map, #L.Map[1]
	for r = 0, rows - 1 do
		for c = 0, cols - 1 do
			-- About one tunnel cell in four (Phase 7B performance pass: was 0.35).
			if kindAt(L, r, c) == "." and rng:range(0, 1) < 0.25 then
				local p = L.cell(r, c) + Vector3.new(rng:range(-5, 5), 0, rng:range(-5, 5))
				local size = rng:range(0.8, 2.2)
				block(
					loose,
					"Rock",
					Vector3.new(size * 1.3, size, size),
					CFrame.new(p + Vector3.new(0, size / 2 - 0.2, 0)) * CFrame.Angles(0, rng:range(0, 6.28), 0.2),
					S.MineRockDark,
					false
				)
			end
		end
	end

	-- Spawn point light and depth (same rules as ZoneBuilder; depth from the lift).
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

-- For tests and layout checks.
MineBuilder.kindAt = kindAt
MineBuilder.isOpen = isOpen
-- Shared with SiteZeroBuilder (Phase 7C): same grid shell, lift car and wall notes.
MineBuilder.block = block
MineBuilder.pointLight = pointLight
MineBuilder.buildShell = buildShell
MineBuilder.liftCage = liftCage
MineBuilder.note = note
MineBuilder.WallDirs = WALL_DIRS

return MineBuilder
