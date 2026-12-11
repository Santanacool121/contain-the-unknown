-- Abandoned research outpost on the pad: lab module, breached containment tank, container,
-- generator yard, floodlight, perimeter fence. Built from parts; all text is original.
local folder = section("Outpost")
local G = PAD_H
local M = Enum.Material
local rng = Random.new(7)
local parts = 0
local RGB = Color3.fromRGB
local STEEL, DARK, RUST, CONCRETE = RGB(74, 82, 84), RGB(36, 40, 42), RGB(96, 54, 30), RGB(104, 104, 98)
local WALL, WALL2, AMBER = RGB(72, 88, 86), RGB(60, 72, 72), RGB(110, 54, 10)

local function P(size, cf, mat, color, props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf
	p.Material = mat
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props or {} do
		p[key] = value
	end
	p.Parent = parent or folder
	parts += 1
	return p
end

local function beam(a, b, thick, mat, color, props)
	return P(Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), mat, color, props)
end

local function cyl(pos, radius, tall, mat, color, tilt, props)
	local p = P(Vector3.new(tall, radius * 2, radius * 2), CFrame.new(pos) * (tilt or CFrame.new()) * CFrame.Angles(0, 0, math.pi / 2), mat, color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function light(class, parent, props)
	local l = Instance.new(class)
	for key, value in props do
		l[key] = value
	end
	l.Parent = parent
	return l
end

local function label(part, face, text, color, back)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = back or RGB(0, 0, 0)
	t.BackgroundTransparency = if back then 0 else 1
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	t.Font = Enum.Font.RobotoMono
	t.TextTransparency = 0.12
	t.Parent = gui
	gui.Parent = part
end

-- concrete apron, cracked into slabs
for ix = -2, 2 do
	for iz = -1, 2 do
		P(Vector3.new(11.6, 0.6, 11.6), CFrame.new(-6 + ix * 12, G + 0.05 + rng:NextNumber(-0.12, 0.1), -2 + iz * 12) * CFrame.Angles(rng:NextNumber(-0.012, 0.012), rng:NextNumber(-0.02, 0.02), rng:NextNumber(-0.012, 0.012)), M.Concrete, CONCRETE:Lerp(RGB(60, 62, 58), rng:NextNumber()))
	end
end

------------------------------------------------------------------ lab module
local L = Vector3.new(-8, G, -14)
local FLOOR = G + 3.4
for _, o in { { -17, -7 }, { -17, 7 }, { -6, -7 }, { -6, 7 }, { 6, -7 }, { 6, 7 }, { 17, -7 }, { 17, 7 } } do
	P(Vector3.new(2.2, 3.2, 2.2), L + Vector3.new(o[1], 1.6, o[2]), M.Concrete, CONCRETE)
end
beam(L + Vector3.new(-17, 0.6, 7), L + Vector3.new(-6, 3.0, 7), 0.3, M.Metal, RUST)
beam(L + Vector3.new(6, 0.6, 7), L + Vector3.new(17, 3.0, 7), 0.3, M.Metal, RUST)
P(Vector3.new(38.6, 0.7, 17.4), L + Vector3.new(0, 3.05, 0), M.Metal, DARK)
local WALL_H, T = 10, 0.6
local wallY = FLOOR + WALL_H / 2
-- solid walls: back and the two ends
P(Vector3.new(38, WALL_H, T), L + Vector3.new(0, wallY - G, -8.2), M.Metal, WALL)
P(Vector3.new(T, WALL_H, 16.4), L + Vector3.new(-19, wallY - G, 0), M.Metal, WALL2)
P(Vector3.new(T, WALL_H, 16.4), L + Vector3.new(19, wallY - G, 0), M.Metal, WALL2)
-- front wall with a door and two windows: {x0, x1, y0, y1} openings above the floor
local holes = { { -13, -8.4, 0, 7.6 }, { -3, 4.5, 3.2, 7.4 }, { 8.5, 16, 3.2, 7.4 } }
local cursor = -19
local function front(x0, x1, y0, y1, color)
	if x1 - x0 > 0.05 and y1 - y0 > 0.05 then
		P(Vector3.new(x1 - x0, y1 - y0, T), Vector3.new(L.X + (x0 + x1) / 2, FLOOR + (y0 + y1) / 2, L.Z + 8.2), M.Metal, color or WALL)
	end
end
for _, h in holes do
	front(cursor, h[1], 0, WALL_H)
	front(h[1], h[2], 0, h[3])
	front(h[1], h[2], h[4], WALL_H)
	cursor = h[2]
end
front(cursor, 19, 0, WALL_H)
-- rust skirt and streaks
for _, w in { { 0, 8.56, 38.4, 0.12 }, { 0, -8.56, 38.4, 0.12 }, { -19.36, 0, 0.12, 17 }, { 19.36, 0, 0.12, 17 } } do
	P(Vector3.new(w[3], 2.2, w[4]), Vector3.new(L.X + w[1], FLOOR + 1.1, L.Z + w[2]), M.CorrodedMetal, RUST, { Transparency = 0 })
end
for _ = 1, 16 do
	local x = rng:NextNumber(-18, 18)
	local skip = false
	for _, h in holes do
		if x > h[1] - 0.6 and x < h[2] + 0.6 then
			skip = true
		end
	end
	if not skip then
		local len = rng:NextNumber(1.5, 6)
		P(Vector3.new(rng:NextNumber(0.3, 0.9), len, 0.1), Vector3.new(L.X + x, FLOOR + WALL_H - len / 2, L.Z + 8.55), M.CorrodedMetal, RUST:Lerp(RGB(50, 34, 26), rng:NextNumber()))
	end
end
-- roof: single pitch with an overhang, moss on the low edge
local roofCF = CFrame.new(L.X, FLOOR + WALL_H + 0.9, L.Z) * CFrame.Angles(math.rad(-5), 0, 0)
P(Vector3.new(41.5, 0.5, 20.5), roofCF, M.Metal, DARK)
P(Vector3.new(38, 1.4, 0.5), Vector3.new(L.X, FLOOR + WALL_H + 0.4, L.Z - 8.2), M.Metal, WALL2)
for _ = 1, 9 do
	P(Vector3.new(rng:NextNumber(2, 7), 0.25, rng:NextNumber(1.2, 3.5)), roofCF * CFrame.new(rng:NextNumber(-18, 18), 0.35, rng:NextNumber(5.5, 9.3)), M.Grass, RGB(40, 62, 30), { CastShadow = false })
end
-- interior
P(Vector3.new(37.4, 0.2, 15.8), Vector3.new(L.X, FLOOR + 0.1, L.Z), M.Plastic, RGB(88, 92, 86))
P(Vector3.new(37.4, 0.2, 15.8), Vector3.new(L.X, FLOOR + WALL_H - 0.3, L.Z), M.Plastic, RGB(120, 122, 114))
P(Vector3.new(0.4, WALL_H, 11), Vector3.new(L.X + 6.5, wallY, L.Z - 2.7), M.Plastic, RGB(126, 128, 118)) -- partition
local lamp = P(Vector3.new(5, 0.25, 0.8), Vector3.new(L.X - 4, FLOOR + WALL_H - 0.6, L.Z + 1), M.Neon, RGB(255, 220, 160))
light("PointLight", lamp, { Color = RGB(255, 206, 140), Brightness = 2.4, Range = 30, Shadows = true })
local red = P(Vector3.new(0.7, 0.7, 0.7), Vector3.new(L.X + 13, FLOOR + WALL_H - 0.9, L.Z - 6), M.Neon, RGB(255, 40, 30), { Shape = Enum.PartType.Ball })
light("PointLight", red, { Color = RGB(255, 40, 30), Brightness = 1.6, Range = 22, Shadows = true })
P(Vector3.new(9, 0.4, 3.2), Vector3.new(L.X + 1, FLOOR + 3, L.Z - 6.2), M.Metal, STEEL) -- bench
for _, x in { -3, 5 } do
	P(Vector3.new(0.4, 3, 3), Vector3.new(L.X + x, FLOOR + 1.5, L.Z - 6.2), M.Metal, DARK)
end
local screen = P(Vector3.new(2.6, 1.8, 0.2), CFrame.new(L.X + 2.5, FLOOR + 4.3, L.Z - 6.9) * CFrame.Angles(0, math.rad(12), 0), M.Neon, RGB(60, 170, 150))
light("SurfaceLight", screen, { Face = Enum.NormalId.Back, Color = RGB(70, 200, 170), Brightness = 1.2, Range = 12, Angle = 120 })
P(Vector3.new(6, 9, 1.8), Vector3.new(L.X - 14.5, FLOOR + 4.5, L.Z - 6.8), M.Metal, RGB(70, 76, 70)) -- lockers
P(Vector3.new(2, 2.6, 2), CFrame.new(L.X - 6, FLOOR + 1.0, L.Z + 2) * CFrame.Angles(math.rad(90), 0.4, 0), M.Fabric, RGB(52, 56, 62)) -- overturned chair
for i = 1, 7 do
	P(Vector3.new(1.1, 0.05, 1.5), CFrame.new(L.X + rng:NextNumber(-10, 4), FLOOR + 0.25, L.Z + rng:NextNumber(-4, 6)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), M.Plastic, RGB(196, 192, 176), { CastShadow = false })
end
-- windows: frames, one pane left, one smashed
for i, h in { holes[2], holes[3] } do
	local cx, cy = L.X + (h[1] + h[2]) / 2, FLOOR + (h[3] + h[4]) / 2
	local w, hh = h[2] - h[1], h[4] - h[3]
	P(Vector3.new(w + 0.6, 0.35, 0.9), Vector3.new(cx, cy - hh / 2, L.Z + 8.3), M.Metal, DARK)
	P(Vector3.new(w + 0.6, 0.35, 0.9), Vector3.new(cx, cy + hh / 2, L.Z + 8.3), M.Metal, DARK)
	P(Vector3.new(0.3, hh, 0.8), Vector3.new(cx, cy, L.Z + 8.3), M.Metal, DARK)
	if i == 1 then
		P(Vector3.new(w, hh, 0.15), Vector3.new(cx, cy, L.Z + 8.2), M.Glass, RGB(150, 180, 176), { Transparency = 0.55, Reflectance = 0.2 })
	else
		for _ = 1, 5 do
			P(Vector3.new(rng:NextNumber(0.5, 1.6), rng:NextNumber(0.6, 1.8), 0.12), CFrame.new(cx + rng:NextNumber(-w / 2, w / 2), cy - hh / 2 + 0.6, L.Z + 8.2) * CFrame.Angles(0, 0, rng:NextNumber(-0.6, 0.6)), M.Glass, RGB(150, 180, 176), { Transparency = 0.5, Reflectance = 0.25 })
		end
	end
end
-- door hanging open, steps, rails, sign
local hinge = Vector3.new(L.X - 13, FLOOR + 3.8, L.Z + 8.4)
local door = P(Vector3.new(4.5, 7.5, 0.3), CFrame.new(hinge) * CFrame.Angles(0, math.rad(-68), math.rad(2)) * CFrame.new(2.25, 0, 0), M.Metal, RGB(88, 96, 90))
P(Vector3.new(1.4, 1.6, 0.36), door.CFrame * CFrame.new(0, 1.6, 0), M.Glass, RGB(120, 150, 150), { Transparency = 0.5 })
for s = 1, 4 do
	P(Vector3.new(5.4, 0.3, 1.7), Vector3.new(L.X - 10.7, G + s * 0.82, L.Z + 8.6 + (5 - s) * 1.6), M.DiamondPlate, STEEL)
end
P(Vector3.new(6, 0.3, 2.2), Vector3.new(L.X - 10.7, FLOOR - 0.2, L.Z + 9.5), M.DiamondPlate, STEEL)
for _, x in { -13.6, -7.8 } do
	beam(Vector3.new(L.X + x, G + 3.2, L.Z + 15.2), Vector3.new(L.X + x, FLOOR + 3.2, L.Z + 9), 0.2, M.Metal, RUST)
	P(Vector3.new(0.2, 3.2, 0.2), Vector3.new(L.X + x, G + 1.7, L.Z + 15.2), M.Metal, RUST)
	P(Vector3.new(0.2, 3.3, 0.2), Vector3.new(L.X + x, FLOOR + 1.6, L.Z + 9), M.Metal, RUST)
end
local sign = P(Vector3.new(11, 1.5, 0.2), Vector3.new(L.X - 10.7, FLOOR + 8.7, L.Z + 8.65), M.Metal, RGB(196, 190, 170))
label(sign, Enum.NormalId.Back, "BLACKWOOD FIELD STATION 04", RGB(30, 34, 34), RGB(196, 190, 170))
local placard = P(Vector3.new(4, 2.6, 0.15), CFrame.new(L.X - 4.6, FLOOR + 5.2, L.Z + 8.62) * CFrame.Angles(0, 0, math.rad(-7)), M.Metal, RGB(190, 150, 40))
label(placard, Enum.NormalId.Back, "SPECIMEN WING\nSEALED DOORS ONLY", RGB(26, 24, 18), RGB(190, 150, 40))
-- roof plant: vents, cooling unit, leaning mast with beacon and stays
P(Vector3.new(4, 2.4, 4), roofCF * CFrame.new(9, 1.4, -2), M.Metal, STEEL)
P(Vector3.new(3.6, 0.3, 3.6), roofCF * CFrame.new(9, 2.7, -2), M.DiamondPlate, DARK)
cyl((roofCF * CFrame.new(-2, 1.4, 3)).Position, 0.9, 2.4, M.Metal, STEEL)
cyl((roofCF * CFrame.new(-2, 2.8, 3)).Position, 1.3, 0.4, M.Metal, DARK)
local mastBase = (roofCF * CFrame.new(-15, 0.3, -5)).Position
local mastTop = mastBase + Vector3.new(-2.6, 26, 1.2)
beam(mastBase, mastTop, 0.5, M.Metal, STEEL)
for i, f in { 0.55, 0.75, 0.9 } do
	local c = mastBase:Lerp(mastTop, f)
	P(Vector3.new(7 - i * 1.6, 0.2, 0.2), CFrame.new(c) * CFrame.Angles(0, i * 0.9, 0.05), M.Metal, STEEL)
end
for _, corner in { Vector3.new(-19, 0, 8), Vector3.new(-19, 0, -8), Vector3.new(-4, 0, -8) } do
	beam(mastBase:Lerp(mastTop, 0.7), Vector3.new(L.X, FLOOR + WALL_H + 0.6, L.Z) + corner, 0.08, M.Metal, DARK, { CastShadow = false })
end
local beacon = P(Vector3.new(0.9, 0.9, 0.9), mastTop, M.Neon, RGB(255, 40, 30), { Shape = Enum.PartType.Ball })
light("PointLight", beacon, { Color = RGB(255, 40, 30), Brightness = 3, Range = 48 })
local dish = cyl(mastBase:Lerp(mastTop, 0.4) + Vector3.new(1.6, 0, 0.4), 2.2, 0.3, M.Metal, RGB(170, 172, 164), CFrame.Angles(math.rad(50), 0, math.rad(20)))
-- overgrowth creeping in
for i = 1, 14 do
	local x, z = L.X + rng:NextNumber(-21, 21), L.Z + (if i % 2 == 0 then 9.5 else -9.5) + rng:NextNumber(-1.5, 1.5)
	stamp("Fern", CFrame.new(x, G - 0.1, z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), rng:NextNumber(0.6, 1.1), folder).CastShadow = false
end
stamp("Sapling", CFrame.new(L.X + 21.5, G - 0.3, L.Z + 5) * CFrame.Angles(0.06, 1, 0), 1.5, folder)
stamp("Sapling", CFrame.new(L.X - 22, G - 0.3, L.Z - 6) * CFrame.Angles(0, 2, -0.08), 1.9, folder)

------------------------------------------------------------------ breached containment tank
local TANK = Vector3.new(26, G, -4)
P(Vector3.new(14, 1.2, 14), TANK + Vector3.new(0, 0.6, 0), M.Concrete, CONCRETE)
cyl(TANK + Vector3.new(0, 1.8, 0), 5.4, 1.2, M.Metal, DARK)
cyl(TANK + Vector3.new(0, 2.5, 0), 4.6, 0.3, M.SmoothPlastic, AMBER, nil, { Reflectance = 0.35 }) -- residue left in the base
local ringCF = CFrame.new(TANK + Vector3.new(0.9, 12.4, -0.2)) * CFrame.Angles(math.rad(7), 0, math.rad(-9))
local ring = P(Vector3.new(0.9, 10.8, 10.8), ringCF * CFrame.Angles(0, 0, math.pi / 2), M.Metal, DARK, { Shape = Enum.PartType.Cylinder })
for i = 0, 7 do
	local a = i / 8 * math.pi * 2
	local foot = TANK + Vector3.new(math.cos(a) * 5, 2.4, math.sin(a) * 5)
	local east = math.cos(a) > 0.3
	local top = if east then foot + Vector3.new(math.cos(a) * 3.2 + 0.8, 8.2, math.sin(a) * 2.2) else (ringCF * CFrame.new(math.cos(a) * 5, -0.3, math.sin(a) * 5)).Position
	beam(foot, top, 0.45, M.Metal, if east then RUST else STEEL)
	if not east and i ~= 4 then
		local a2 = (i + 1) / 8 * math.pi * 2
		local mid = TANK + Vector3.new((math.cos(a) + math.cos(a2)) * 2.5, 7.2, (math.sin(a) + math.sin(a2)) * 2.5)
		P(Vector3.new(3.9, 9.6, 0.2), CFrame.lookAt(mid, Vector3.new(TANK.X, mid.Y, TANK.Z)), M.Glass, RGB(150, 190, 186), { Transparency = 0.6, Reflectance = 0.25 })
	end
end
for _ = 1, 22 do -- glass thrown outward to the east
	local d = rng:NextNumber(5, 15)
	local a = rng:NextNumber(-0.9, 0.7)
	P(Vector3.new(rng:NextNumber(0.4, 1.8), 0.1, rng:NextNumber(0.3, 1.3)), CFrame.new(TANK.X + math.cos(a) * d, G + 0.45, TANK.Z + math.sin(a) * d) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)), M.Glass, RGB(90, 120, 120), { Transparency = 0.7, Reflectance = 0.35, CastShadow = false })
end
for i = 1, 5 do -- dried strands of resin on the bent posts
	local a = rng:NextNumber(-0.8, 0.8)
	local top = TANK + Vector3.new(math.cos(a) * 7, rng:NextNumber(6, 10), math.sin(a) * 6)
	beam(top, top - Vector3.new(rng:NextNumber(-0.6, 0.6), rng:NextNumber(3, 6), rng:NextNumber(-0.6, 0.6)), 0.16, M.SmoothPlastic, AMBER, { Reflectance = 0.3, CastShadow = false })
end
-- feed pipes back to the lab, and a control pedestal
beam(TANK + Vector3.new(-5, 3, -3), Vector3.new(L.X + 19.4, G + 3, TANK.Z - 3), 0.9, M.Metal, STEEL)
beam(Vector3.new(L.X + 19.9, G + 3, TANK.Z - 3), Vector3.new(L.X + 19.9, FLOOR + 6, TANK.Z - 3), 0.9, M.Metal, STEEL)
beam(TANK + Vector3.new(-5, 4.6, 2), Vector3.new(L.X + 19.4, G + 4.6, TANK.Z + 2), 0.5, M.Metal, RUST)
local ped = P(Vector3.new(2.2, 4, 1.6), CFrame.new(TANK + Vector3.new(-3, 2, 8.6)) * CFrame.Angles(0, 0.3, 0), M.Metal, RGB(70, 76, 70))
local warn = P(Vector3.new(0.5, 0.5, 0.2), ped.CFrame * CFrame.new(0.4, 1.4, 0.85), M.Neon, RGB(255, 150, 30))
light("PointLight", warn, { Color = RGB(255, 150, 30), Brightness = 0.8, Range = 9 })
local tsign = P(Vector3.new(4.4, 2.4, 0.15), CFrame.new(TANK + Vector3.new(-6.9, 4, 7.2)) * CFrame.Angles(0, math.rad(20), math.rad(5)), M.Metal, RGB(186, 182, 168))
label(tsign, Enum.NormalId.Back, "TANK C-1\nKEEP SEALED\nNO LIGHT AFTER DUSK", RGB(150, 30, 24), RGB(186, 182, 168))
P(Vector3.new(0.3, 4.4, 0.3), tsign.CFrame * CFrame.new(0, -3.2, -0.2), M.Metal, RUST)

------------------------------------------------------------------ shipping container and stores
local C = CFrame.new(-34, G + 0.3, 22) * CFrame.Angles(0, math.rad(24), 0)
local CON = RGB(118, 60, 40)
P(Vector3.new(22, 0.5, 9), C * CFrame.new(0, 0.3, 0), M.Metal, DARK)
P(Vector3.new(22, 0.4, 9), C * CFrame.new(0, 9.4, 0), M.Metal, CON)
local side = P(Vector3.new(22, 9, 0.4), C * CFrame.new(0, 4.9, 4.3), M.Metal, CON)
P(Vector3.new(22, 9, 0.4), C * CFrame.new(0, 4.9, -4.3), M.Metal, CON)
P(Vector3.new(0.4, 9, 9), C * CFrame.new(-10.8, 4.9, 0), M.Metal, CON)
P(Vector3.new(0.3, 8.8, 4.4), C * CFrame.new(11, 4.9, 4.4) * CFrame.Angles(0, math.rad(-105), 0) * CFrame.new(0, 0, 2.2), M.Metal, CON)
P(Vector3.new(0.3, 8.8, 4.4), C * CFrame.new(11, 4.9, -4.4) * CFrame.Angles(0, math.rad(40), 0) * CFrame.new(0, 0, -2.2), M.Metal, CON)
local stencil = P(Vector3.new(9, 2, 0.1), C * CFrame.new(-3, 6.4, 4.56), M.Metal, CON)
label(stencil, Enum.NormalId.Back, "CTU FIELD SUPPLY 7714", RGB(214, 206, 186))
for _, s in { { 4, 1.6, 1, 3 }, { 7, 1.6, -1.5, 3 }, { 5.5, 4.6, 0, 2.6 }, { 15, 1.4, 9, 2.6 }, { 17, 1.4, 5.6, 2.4 }, { 15.5, 3.7, 7.4, 2.2 } } do
	P(Vector3.new(s[4], s[4], s[4]), C * CFrame.new(s[1], s[2] + 0.4, s[3]) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), M.WoodPlanks, RGB(96, 78, 54))
end
P(Vector3.new(7, 0.3, 5.4), C * CFrame.new(16, 4.9, 7.2) * CFrame.Angles(math.rad(8), 0.2, math.rad(-12)), M.Fabric, RGB(52, 60, 44)) -- tarp

------------------------------------------------------------------ generator yard behind the lab
local GEN = Vector3.new(10, G, -34)
P(Vector3.new(10, 6, 5.5), GEN + Vector3.new(0, 3.3, 0), M.Metal, RGB(64, 74, 58))
for i = 0, 5 do
	P(Vector3.new(6, 0.2, 0.5), CFrame.new(GEN + Vector3.new(-1, 1.6 + i * 0.7, 2.8)) * CFrame.Angles(math.rad(-35), 0, 0), M.Metal, DARK)
end
beam(GEN + Vector3.new(4, 6, -1), GEN + Vector3.new(4, 10, -1), 0.6, M.Metal, RUST)
for i, o in { { -8, 0, 0 }, { -10.8, 1.5, 0 }, { -9, 3.6, 0 }, { -12.5, -1.4, 0 }, { -7, -4, 1 } } do
	local drumColor = ({ RGB(54, 78, 92), RUST, RGB(150, 124, 40), RGB(54, 78, 92), RUST })[i]
	if o[3] == 1 then
		cyl(GEN + Vector3.new(o[1], 1.55, o[2]), 1.45, 4.2, M.Metal, drumColor, CFrame.Angles(0, 0.5, math.pi / 2))
	else
		cyl(GEN + Vector3.new(o[1], 2.3, o[2]), 1.45, 4.2, M.Metal, drumColor)
	end
end
-- cables snaking over the apron
local function cable(points)
	for i = 1, #points - 1 do
		beam(points[i], points[i + 1], 0.22, M.Plastic, RGB(14, 14, 16), { CastShadow = false })
	end
end
cable({ GEN + Vector3.new(5, 0.4, 1), Vector3.new(20, G + 0.45, -24), Vector3.new(27, G + 0.45, -12), TANK + Vector3.new(-2, 1.4, -6.6) })
cable({ GEN + Vector3.new(5, 0.4, 2), Vector3.new(24, G + 0.45, -20), Vector3.new(36, G + 0.45, 4), Vector3.new(37, G + 0.45, 22) })

------------------------------------------------------------------ floodlight tower (one lamp still burning)
local FL = Vector3.new(38, G, 24)
local head = FL + Vector3.new(0, 21, 0)
for a = 0, 2 do
	local ang = a / 3 * math.pi * 2
	beam(FL + Vector3.new(math.cos(ang) * 4, 0.3, math.sin(ang) * 4), FL + Vector3.new(0, 7, 0), 0.4, M.Metal, STEEL)
end
beam(FL + Vector3.new(0, 6, 0), head, 0.55, M.Metal, STEEL)
P(Vector3.new(6, 0.4, 0.4), CFrame.new(head) * CFrame.Angles(0, math.rad(40), 0), M.Metal, STEEL)
local aim = TANK + Vector3.new(2, 3, 0)
local lampOn = P(Vector3.new(2.4, 1.8, 1), CFrame.lookAt(head + Vector3.new(-1.8, -0.3, -1.6), aim), M.Metal, DARK, { CastShadow = false })
P(Vector3.new(2.1, 1.5, 0.1), lampOn.CFrame * CFrame.new(0, 0, -0.52), M.Neon, RGB(220, 236, 255), { CastShadow = false })
light("SpotLight", lampOn, { Face = Enum.NormalId.Front, Color = RGB(206, 226, 255), Brightness = 9, Range = 60, Angle = 70, Shadows = true })
P(Vector3.new(2.4, 1.8, 1), CFrame.lookAt(head + Vector3.new(1.9, -0.9, 1.6), FL + Vector3.new(20, 0, 30)), M.Metal, DARK) -- dead lamp, drooping
-- a second tower, down
beam(Vector3.new(-26, G + 0.8, 40), Vector3.new(-6, G + 1.6, 34), 0.55, M.Metal, RUST)
P(Vector3.new(2.4, 1.8, 1), CFrame.new(-5, G + 1.2, 33.6) * CFrame.Angles(0.4, 0.8, 0.3), M.Metal, DARK)

------------------------------------------------------------------ perimeter fence, gate to the south, breach to the east
local corners = { Vector3.new(-52, 0, -46), Vector3.new(50, 0, -46), Vector3.new(50, 0, 46), Vector3.new(-52, 0, 46) }
local function ground(v)
	return Vector3.new(v.X, height(v.X, v.Z), v.Z)
end
for side = 1, 4 do
	local a, b = corners[side], corners[side % 4 + 1]
	local n = math.floor((b - a).Magnitude / 9)
	for i = 0, n - 1 do
		local p0, p1 = ground(a:Lerp(b, i / n)), ground(a:Lerp(b, (i + 1) / n))
		local mid = (p0 + p1) / 2
		local gate = side == 3 and mid.X > 8 and mid.X < 26
		local breach = side == 2 and mid.Z > -22 and mid.Z < 2
		if not gate and not breach then
			local lean = CFrame.Angles(rng:NextNumber(-0.05, 0.05), 0, rng:NextNumber(-0.05, 0.05))
			P(Vector3.new(0.5, 9.5, 0.5), CFrame.new(p0 + Vector3.new(0, 4.2, 0)) * lean, M.Metal, STEEL)
			for _, y in { 1.2, 4.2, 7.6, 8.6 } do
				beam(p0 + Vector3.new(0, y, 0), p1 + Vector3.new(0, y, 0), 0.12, M.Metal, DARK, { CastShadow = false })
			end
			P(Vector3.new(0.08, 7.4, (p1 - p0).Magnitude), CFrame.lookAt(mid + Vector3.new(0, 4.4, 0), p1 + Vector3.new(0, 4.4, 0)), M.Metal, RGB(70, 78, 80), { Transparency = 0.84, CastShadow = false })
		elseif breach then
			-- flattened outward
			P(Vector3.new(0.5, 9.5, 0.5), CFrame.new(p0 + Vector3.new(4.4, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(-82)), M.Metal, RUST)
			P(Vector3.new(0.08, 7.4, (p1 - p0).Magnitude), CFrame.lookAt(mid + Vector3.new(4.6, 0.75, 0), p1 + Vector3.new(4.6, 0.75, 0)) * CFrame.Angles(0, 0, math.rad(-84)), M.Metal, RGB(70, 78, 80), { Transparency = 0.84, CastShadow = false })
		end
	end
end
local gateL, gateR = ground(Vector3.new(8, 0, 46)), ground(Vector3.new(26, 0, 46))
for _, g in { { gateL, 62 }, { gateR, 180 - 38 } } do
	P(Vector3.new(0.8, 11, 0.8), g[1] + Vector3.new(0, 5, 0), M.Metal, STEEL)
	local leaf = CFrame.new(g[1] + Vector3.new(0, 4.6, 0)) * CFrame.Angles(0, math.rad(g[2]), 0) * CFrame.new(4.4, 0, 0)
	P(Vector3.new(8.6, 0.3, 0.3), leaf * CFrame.new(0, 3.9, 0), M.Metal, STEEL)
	P(Vector3.new(8.6, 0.3, 0.3), leaf * CFrame.new(0, -3.9, 0), M.Metal, STEEL)
	P(Vector3.new(0.3, 8, 0.3), leaf * CFrame.new(4.2, 0, 0), M.Metal, STEEL)
	P(Vector3.new(8.4, 7.6, 0.08), leaf, M.Metal, RGB(70, 78, 80), { Transparency = 0.84, CastShadow = false })
end
local gsign = P(Vector3.new(7, 3.2, 0.15), CFrame.new(gateL + Vector3.new(-4.2, 5.6, 0.4)) * CFrame.Angles(0, 0, math.rad(4)), M.Metal, RGB(190, 150, 40))
label(gsign, Enum.NormalId.Back, "BLACKWOOD RESEARCH RESERVE\nNO ENTRY PAST THIS FENCE\nREPORT ALL SOUNDS", RGB(24, 22, 16), RGB(190, 150, 40))
local pole = gateR + Vector3.new(3, 0, 1)
P(Vector3.new(0.5, 14, 0.5), CFrame.new(pole + Vector3.new(0, 6.6, 0)) * CFrame.Angles(0, 0, math.rad(3)), M.Wood, RGB(60, 48, 38))
local sodium = P(Vector3.new(1.6, 0.5, 0.9), pole + Vector3.new(-0.9, 13.2, 0), M.Neon, RGB(255, 170, 80))
light("PointLight", sodium, { Color = RGB(255, 160, 80), Brightness = 1.6, Range = 34, Shadows = true })

folder:SetAttribute("Parts", parts)
return `outpost built: {parts} parts`
