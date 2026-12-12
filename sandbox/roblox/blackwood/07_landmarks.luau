-- Landmarks and story beats outside the fence, so the forest has places to steer by and things to read:
-- a dead supply truck on the track, a camp left in a hurry, a lookout tower, a sampling jetty,
-- numbered sample stakes round the pond, and the "larder": a snag the Blob has hung with resin sacs.
local folder = section("Landmarks")
local M = Enum.Material
local RGB = Color3.fromRGB
local rng = Random.new(19)
local parts = 0
local WOOD, WOOD_D, STEEL, DARK, RUST, CANVAS = RGB(92, 70, 48), RGB(52, 40, 30), RGB(74, 82, 84), RGB(30, 33, 35), RGB(96, 54, 30), RGB(74, 82, 60)

local function P(size, cf, mat, color, props)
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
	p.Parent = folder
	parts += 1
	return p
end
local function beam(a, b, thick, mat, color, props)
	return P(Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), mat, color, props)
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
	t.Parent = gui
	gui.Parent = part
end
local function at(x, z, yaw)
	return CFrame.new(x, height(x, z), z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end

-- ------------------------------------------------------------------ 1. supply truck, dead on the track
do
	local z = 118
	local T = at(pathX(z) + 1.5, z, 14) * CFrame.new(0, -0.9, 0) * CFrame.Angles(0, 0, math.rad(-3))
	P(Vector3.new(7.2, 1.0, 19), T * CFrame.new(0, 2.6, 0), M.Metal, DARK)
	P(Vector3.new(7.4, 5.2, 6.0), T * CFrame.new(0, 5.6, -6.2), M.Metal, RGB(70, 84, 78)) -- cab
	P(Vector3.new(6.6, 2.2, 0.2), T * CFrame.new(0, 6.6, -9.25), M.Glass, RGB(60, 80, 84), { Transparency = 0.55, Reflectance = 0.2 })
	P(Vector3.new(7.6, 6.6, 12.2), T * CFrame.new(0, 6.4, 3.2), M.Metal, RGB(88, 92, 86)) -- box
	local side = P(Vector3.new(0.1, 3.2, 9), T * CFrame.new(-3.86, 6.6, 3.2), M.Metal, RGB(88, 92, 86))
	label(side, Enum.NormalId.Left, "CTU FIELD SUPPLY\nUNIT 3", RGB(20, 26, 28))
	for _, w in { { -3.4, -6.4 }, { 3.4, -6.4 }, { -3.4, 4.2 }, { 3.4, 4.2 }, { -3.4, 7.0 }, { 3.4, 7.0 } } do
		local wheel = P(Vector3.new(1.3, 3.2, 3.2), T * CFrame.new(w[1], 1.7, w[2]), M.Rubber, RGB(18, 18, 18))
		wheel.Shape = Enum.PartType.Cylinder
	end
	-- driver's door hanging open, rear doors burst outward from inside
	P(Vector3.new(0.25, 4.2, 3.2), T * CFrame.new(-4.9, 5.2, -5.4) * CFrame.Angles(0, math.rad(62), 0), M.Metal, RGB(70, 84, 78))
	P(Vector3.new(3.7, 6.2, 0.25), T * CFrame.new(-4.6, 6.3, 10.6) * CFrame.Angles(0, math.rad(-74), math.rad(4)), M.Metal, RGB(88, 92, 86))
	P(Vector3.new(3.7, 6.2, 0.25), T * CFrame.new(3.2, 1.2, 12.6) * CFrame.Angles(math.rad(84), math.rad(20), 0), M.Metal, RGB(88, 92, 86))
	P(Vector3.new(7.0, 0.3, 11.6), T * CFrame.new(0, 3.3, 3.2), M.SmoothPlastic, RGB(26, 12, 5), { Reflectance = 0.3 }) -- resin film on the cargo floor
	for i = 1, 4 do -- empty specimen cradles
		P(Vector3.new(1.6, 1.8, 1.6), T * CFrame.new(-2.2 + (i % 2) * 4.4, 4.3, 0.4 + math.floor((i - 1) / 2) * 4.2), M.Metal, STEEL)
	end
	local hazard = P(Vector3.new(0.8, 0.5, 0.3), T * CFrame.new(3.0, 3.9, -9.3), M.Neon, RGB(255, 150, 40))
	light("PointLight", hazard, { Color = RGB(255, 140, 40), Brightness = 1.6, Range = 22, Shadows = false })
	local dome = P(Vector3.new(3.0, 0.3, 2.0), T * CFrame.new(0, 8.0, -5.6), M.Neon, RGB(190, 220, 210), { Transparency = 0.3 })
	light("SpotLight", dome, { Face = Enum.NormalId.Bottom, Color = RGB(170, 210, 200), Brightness = 2.2, Range = 16, Angle = 110, Shadows = true })
	clearForest(T.Position, 13)
end

-- ------------------------------------------------------------------ 2. camp left in a hurry
do
	local cx, cz = -36, 166
	clearForest(Vector3.new(cx, 0, cz), 17)
	local C = at(cx, cz, 30)
	for i, off in { Vector3.new(-6, 0, -3), Vector3.new(5, 0, 5) } do -- two ridge tents, one slashed open
		local T = at(cx + off.X, cz + off.Z, 30 + i * 70)
		for s = -1, 1, 2 do
			P(Vector3.new(0.15, 6.4, 9), T * CFrame.new(s * 2.2, 2.6, 0) * CFrame.Angles(0, 0, math.rad(s * 40)), M.Fabric, CANVAS:Lerp(RGB(40, 44, 36), i * 0.25))
		end
		beam((T * CFrame.new(0, 5.0, -4.6)).Position, (T * CFrame.new(0, 5.0, 4.6)).Position, 0.25, M.Wood, WOOD_D)
		P(Vector3.new(3.2, 0.35, 6.5), T * CFrame.new(0.3, 0.3, 0), M.Fabric, RGB(60, 30, 26)) -- bedroll
	end
	for k = 1, 9 do -- fire ring, long cold
		local a = k / 9 * math.pi * 2
		P(Vector3.new(1.2, 0.9, 1.0), C * CFrame.new(math.cos(a) * 2.2, 0.2, math.sin(a) * 2.2) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), M.Slate, RGB(58, 60, 62))
	end
	P(Vector3.new(3.4, 0.3, 3.4), C * CFrame.new(0, 0.1, 0), M.Sand, RGB(22, 20, 19))
	local lantern = P(Vector3.new(0.9, 1.3, 0.9), C * CFrame.new(3.6, 0.9, -2.4) * CFrame.Angles(0, 0, math.rad(78)), M.Neon, RGB(255, 196, 120))
	light("PointLight", lantern, { Color = RGB(255, 180, 100), Brightness = 2.0, Range = 30, Shadows = true })
	P(Vector3.new(2.2, 2.6, 2.2), C * CFrame.new(-3.4, 1.2, 3.0) * CFrame.Angles(0, 0.4, math.rad(90)), M.Fabric, RGB(40, 62, 80)) -- tipped camp chair
	local crate = P(Vector3.new(3.4, 2.2, 2.4), C * CFrame.new(6.6, 1.0, -5.0) * CFrame.Angles(0, 0.5, 0), M.WoodPlanks, WOOD)
	label(crate, Enum.NormalId.Front, "SAMPLE JARS\n24 CT", RGB(22, 18, 14))
	for k = 1, 5 do
		local jar = P(Vector3.new(0.9, 0.7, 0.7), C * CFrame.new(5.0 + rng:NextNumber(-2, 2), 0.4, -2.6 + rng:NextNumber(-1.5, 1.5)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), M.Glass, RGB(190, 120, 50), { Transparency = 0.4 })
		jar.Shape = Enum.PartType.Cylinder
	end
	local board = P(Vector3.new(4.6, 3.2, 0.2), C * CFrame.new(-7.5, 3.0, 6.5) * CFrame.Angles(0, math.rad(-140), 0), M.WoodPlanks, RGB(170, 160, 130))
	label(board, Enum.NormalId.Front, "NIGHT COUNT\nMON 2\nTUE 2\nWED 3\nTHU —", RGB(24, 22, 20))
	beam((C * CFrame.new(-7.5, 0, 6.5)).Position, (C * CFrame.new(-7.5, 3, 6.5)).Position, 0.3, M.Wood, WOOD_D)
end

-- ------------------------------------------------------------------ 3. lookout tower above the trees
do
	local x, z = -104, -58
	clearForest(Vector3.new(x, 0, z), 12)
	local T = at(x, z, 18)
	local H = 62
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			beam((T * CFrame.new(sx * 5, -1, sz * 5)).Position, (T * CFrame.new(sx * 2.8, H, sz * 2.8)).Position, 0.8, M.Wood, WOOD_D)
		end
	end
	for level = 1, 5 do
		local y, w = level * H / 6, 5 - 2.2 * level / 6
		for k = 0, 3 do
			local a, b = k * math.pi / 2, (k + 1) * math.pi / 2
			local p0 = T * CFrame.new(math.cos(a + 0.785) * w * 1.414, y, math.sin(a + 0.785) * w * 1.414)
			local p1 = T * CFrame.new(math.cos(b + 0.785) * w * 1.414, y + (if level % 2 == 0 then 0 else H / 6), math.sin(b + 0.785) * w * 1.414)
			beam(p0.Position, p1.Position, 0.4, M.Wood, WOOD)
		end
	end
	P(Vector3.new(9, 0.5, 9), T * CFrame.new(0, H, 0), M.WoodPlanks, WOOD)
	for k = 0, 3 do
		local R = T * CFrame.Angles(0, k * math.pi / 2, 0)
		P(Vector3.new(8, 2.2, 0.3), R * CFrame.new(0, H + 1.4, 4), M.WoodPlanks, WOOD_D)
		P(Vector3.new(0.4, 6, 0.4), R * CFrame.new(3.8, H + 3, 3.8), M.Wood, WOOD_D)
	end
	P(Vector3.new(11, 0.5, 11), T * CFrame.new(0, H + 6.2, 0) * CFrame.Angles(math.rad(6), 0, 0), M.Metal, RUST)
	local lamp = P(Vector3.new(1.2, 1.2, 1.2), T * CFrame.new(0, H + 4.6, 0), M.Neon, RGB(170, 255, 190))
	lamp.Shape = Enum.PartType.Ball
	light("PointLight", lamp, { Color = RGB(150, 255, 180), Brightness = 1.2, Range = 44, Shadows = false })
	local sign = P(Vector3.new(4, 1.6, 0.2), T * CFrame.new(0, 6, 5.3), M.Metal, RGB(190, 190, 170))
	label(sign, Enum.NormalId.Back, "LOOKOUT 2\nLADDER REMOVED", RGB(20, 20, 20))
end

-- ------------------------------------------------------------------ 4. sampling jetty and a swamped boat
do
	local x = POND.X + 2
	local deck = WATER_Y + 1.3
	for i = 0, 6 do
		local z = POND.Y + 33 - i * 2.9
		local gone = i == 4 -- one span missing
		if not gone then
			P(Vector3.new(5, 0.35, 2.7), CFrame.new(x, deck + rng:NextNumber(-0.08, 0.08), z) * CFrame.Angles(0, rng:NextNumber(-0.04, 0.04), rng:NextNumber(-0.03, 0.03)), M.WoodPlanks, WOOD:Lerp(WOOD_D, rng:NextNumber()))
		end
		for s = -1, 1, 2 do
			P(Vector3.new(0.5, 6.5, 0.5), CFrame.new(x + s * 2.4, deck - 2.2, z), M.Wood, WOOD_D)
		end
	end
	local zEnd = POND.Y + 33 - 6 * 2.9
	beam(Vector3.new(x + 1.8, deck, zEnd), Vector3.new(x + 1.8, deck + 5.5, zEnd - 0.6), 0.4, M.Metal, STEEL) -- winch arm
	beam(Vector3.new(x + 1.8, deck + 5.5, zEnd - 0.6), Vector3.new(x + 1.8, deck + 5.2, zEnd - 3.6), 0.3, M.Metal, STEEL)
	beam(Vector3.new(x + 1.8, deck + 5.2, zEnd - 3.6), Vector3.new(x + 1.8, WATER_Y - 0.5, zEnd - 3.6), 0.08, M.Metal, DARK)
	local cage = P(Vector3.new(1.6, 1.8, 1.6), CFrame.new(x + 1.8, WATER_Y + 0.4, zEnd - 3.6), M.Metal, RUST, { Transparency = 0.25 })
	local sign = P(Vector3.new(3.6, 2.2, 0.2), CFrame.new(x - 3.6, height(x - 3.6, POND.Y + 36) + 4, POND.Y + 36) * CFrame.Angles(0, math.rad(8), 0), M.Metal, RGB(196, 190, 150))
	label(sign, Enum.NormalId.Back, "POND 3\nNO SAMPLING\nAFTER DUSK", RGB(120, 24, 16))
	beam(sign.Position - Vector3.new(0, 4.5, 0), sign.Position - Vector3.new(0, 1, 0), 0.3, M.Wood, WOOD_D)
	local B = CFrame.new(x - 9, WATER_Y - 0.3, POND.Y + 16) * CFrame.Angles(math.rad(-9), math.rad(40), math.rad(16)) -- boat, half under
	P(Vector3.new(4.4, 0.3, 11), B, M.WoodPlanks, WOOD_D)
	for s = -1, 1, 2 do
		P(Vector3.new(0.3, 1.8, 11), B * CFrame.new(s * 2.3, 0.9, 0) * CFrame.Angles(0, 0, math.rad(-s * 14)), M.WoodPlanks, WOOD)
	end
	P(Vector3.new(4.4, 1.8, 0.3), B * CFrame.new(0, 0.9, 5.4), M.WoodPlanks, WOOD)
	P(Vector3.new(0.3, 0.3, 8), B * CFrame.new(1.2, 1.6, -1) * CFrame.Angles(0, 0.3, 0.2), M.Wood, RGB(120, 100, 70)) -- oar
	local _ = cage
end

-- ------------------------------------------------------------------ 5. numbered sample stakes round the pond
for i = 1, 7 do
	local a = math.rad(200 + i * 34)
	local r = POND_R * 1.12 + rng:NextNumber(-2, 2)
	local x, z = POND.X + math.cos(a) * r, POND.Y + math.sin(a) * r
	local lean = if i == 3 then math.rad(48) else rng:NextNumber(-0.08, 0.08)
	local S = at(x, z, rng:NextNumber(0, 360)) * CFrame.Angles(lean, 0, 0)
	P(Vector3.new(0.3, 5, 0.3), S * CFrame.new(0, 2.2, 0), M.Wood, RGB(150, 130, 96))
	local flag = P(Vector3.new(1.5, 0.9, 0.06), S * CFrame.new(0.85, 4.2, 0), M.Fabric, RGB(214, 96, 30))
	label(flag, Enum.NormalId.Front, string.format("S-%02d", i), RGB(20, 16, 12))
	if i == 3 then -- the bent one is coated
		P(Vector3.new(0.7, 3.2, 0.7), S * CFrame.new(0, 2.0, 0), M.SmoothPlastic, RGB(40, 17, 6), { Reflectance = 0.3, Transparency = 0.15 })
	end
end

-- ------------------------------------------------------------------ 6. the larder
do
	local x, z = 132, 30
	clearForest(Vector3.new(x, 0, z), 11)
	local base = at(x, z, 40)
	local snag = stamp("Snag", base * CFrame.new(0, -0.6, 0), 1.7, folder)
	snag.Name = "LarderSnag"
	P(Vector3.new(0.2, 9, 9), base * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2), M.SmoothPlastic, RGB(26, 12, 5), { Shape = Enum.PartType.Cylinder, Reflectance = 0.3, CastShadow = false })
	for i = 1, 6 do
		local a = i * 1.1
		local reach = rng:NextNumber(3, 7)
		local top = base * CFrame.new(math.cos(a) * reach, rng:NextNumber(15, 24), math.sin(a) * reach)
		local drop = rng:NextNumber(4, 9)
		beam(top.Position, top.Position - Vector3.new(0, drop, 0), 0.22, M.SmoothPlastic, RGB(60, 26, 8), { Reflectance = 0.25, CastShadow = false })
		local sac = P(Vector3.new(1, 1, 1) * rng:NextNumber(1.8, 3.0), CFrame.new(top.Position - Vector3.new(0, drop + 1.0, 0)), M.Glass, RGB(150, 70, 20), { Shape = Enum.PartType.Ball, Transparency = 0.35, Reflectance = 0.1, CastShadow = false })
		P(sac.Size * Vector3.new(0.45, 0.6, 0.4), sac.CFrame * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0), M.SmoothPlastic, RGB(16, 12, 10), { CastShadow = false }) -- something kept inside
		if i % 3 == 0 then
			light("PointLight", sac, { Color = RGB(255, 130, 40), Brightness = 0.9, Range = 14, Shadows = false })
		end
	end
	local tag = P(Vector3.new(2.6, 1.4, 0.15), base * CFrame.new(4.5, 3.2, 4.5) * CFrame.Angles(0, math.rad(225), math.rad(7)), M.Metal, RGB(196, 190, 150))
	label(tag, Enum.NormalId.Front, "DO NOT CUT DOWN\n— M.", RGB(30, 26, 22))
	beam(tag.Position - Vector3.new(0, 3.4, 0), tag.Position, 0.25, M.Wood, WOOD_D)
end

-- ------------------------------------------------------------------ 7. reflective markers along the track
local lit = 0
for z = 60, 232, 19 do
	local side = if (z // 19) % 2 == 0 then 6.5 else -6.5
	local S = at(pathX(z) + side, z, rng:NextNumber(0, 360)) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), 0, rng:NextNumber(-0.1, 0.1))
	P(Vector3.new(0.35, 4.2, 0.35), S * CFrame.new(0, 1.8, 0), M.Metal, DARK)
	local cap = P(Vector3.new(0.5, 0.7, 0.5), S * CFrame.new(0, 4.1, 0), M.Neon, RGB(255, 176, 70))
	if z % 2 == 0 then
		light("PointLight", cap, { Color = RGB(255, 170, 80), Brightness = 0.7, Range = 18, Shadows = false })
		lit += 1
	else
		cap.Material = M.SmoothPlastic -- dead marker
		cap.Color = RGB(70, 50, 30)
	end
end
return `landmarks built: {parts} parts, {lit} lit track markers`
