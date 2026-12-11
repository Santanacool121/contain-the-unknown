-- Phase 8A sandbox: a small original night clearing ("the hollow") for testing
-- environment, material and lighting control. Run in the SANDBOX place only.
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")

local Lighting = game:GetService("Lighting")
local old = workspace:FindFirstChild("Phase8Demo")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "Phase8Demo"

local rng = Random.new(8)
local function part(props)
	local p = Instance.new(props.Class or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = props.CastShadow ~= false
	for k, v in props do
		if k ~= "Class" and k ~= "Parent" and k ~= "CastShadow" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent or root
	return p
end

-- Ground: dark wet earth with a ring of moss.
part({ Name = "Earth", Size = Vector3.new(200, 1, 200), Position = Vector3.new(0, 0.5, 0), Material = Enum.Material.Mud, Color = Color3.fromRGB(28, 30, 26) })
for i = 1, 26 do
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(6, 70)
	part({
		Name = "Moss",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, rng:NextNumber(6, 16), rng:NextNumber(6, 16)),
		CFrame = CFrame.new(math.cos(a) * r, 1.05, math.sin(a) * r) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Grass,
		Color = Color3.fromRGB(34, 48, 34),
		CastShadow = false,
	})
end

-- Trees: leaning trunks with bare forked branches, none inside the clearing.
local trees = Instance.new("Folder")
trees.Name = "Trees"
trees.Parent = root
local function branch(parent, from: CFrame, length: number, thick: number, depth: number)
	local cf = from * CFrame.new(0, length / 2, 0)
	part({ Name = "Limb", Parent = parent, Size = Vector3.new(thick, length, thick), CFrame = cf, Material = Enum.Material.Wood, Color = Color3.fromRGB(26, 22, 20) })
	if depth <= 0 then
		return
	end
	local tip = from * CFrame.new(0, length, 0)
	for _ = 1, rng:NextInteger(2, 3) do
		local bend = CFrame.Angles(math.rad(rng:NextNumber(-42, 42)), math.rad(rng:NextNumber(0, 360)), math.rad(rng:NextNumber(-42, 42)))
		branch(parent, tip * bend, length * rng:NextNumber(0.5, 0.7), thick * 0.6, depth - 1)
	end
end
for i = 1, 30 do
	local a = (i / 30) * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
	local r = rng:NextNumber(30, 85)
	local model = Instance.new("Model")
	model.Name = "Tree" .. i
	model.Parent = trees
	local base = CFrame.new(math.cos(a) * r, 1, math.sin(a) * r) * CFrame.Angles(math.rad(rng:NextNumber(-7, 7)), rng:NextNumber(0, 6), math.rad(rng:NextNumber(-7, 7)))
	branch(model, base, rng:NextNumber(18, 30), rng:NextNumber(2.2, 3.6), 3)
	if i % 6 == 0 then
		task.wait()
	end
end

-- Rocks around a shallow black pool in the middle.
for i = 1, 14 do
	local a = (i / 14) * math.pi * 2
	local r = rng:NextNumber(11, 15)
	part({
		Name = "Rock",
		Size = Vector3.new(rng:NextNumber(3, 6), rng:NextNumber(2, 5), rng:NextNumber(3, 6)),
		CFrame = CFrame.new(math.cos(a) * r, 1.6, math.sin(a) * r) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), rng:NextNumber(0, 1)),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(52, 56, 60),
	})
end
part({ Name = "Pool", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 20, 20), CFrame = CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Glass, Color = Color3.fromRGB(8, 14, 16), Reflectance = 0.35, CastShadow = false })

-- A leaning field lamp (warm, failing) and a research beacon (cold teal).
local lamp = Instance.new("Model")
lamp.Name = "FieldLamp"
lamp.Parent = root
local pole = part({ Name = "Pole", Parent = lamp, Size = Vector3.new(0.6, 14, 0.6), CFrame = CFrame.new(-18, 7.5, 10) * CFrame.Angles(0, 0, math.rad(8)), Material = Enum.Material.CorrodedMetal, Color = Color3.fromRGB(70, 60, 52) })
local head = part({ Name = "Head", Parent = lamp, Size = Vector3.new(2.4, 0.8, 1.4), CFrame = pole.CFrame * CFrame.new(0.9, 7.2, 0), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 190, 110) })
local spot = Instance.new("SpotLight")
spot.Face = Enum.NormalId.Bottom
spot.Angle = 70
spot.Range = 42
spot.Brightness = 3.2
spot.Color = Color3.fromRGB(255, 186, 110)
spot.Shadows = true
spot.Parent = head

local beacon = Instance.new("Model")
beacon.Name = "ResearchBeacon"
beacon.Parent = root
part({ Name = "Base", Parent = beacon, Size = Vector3.new(3, 1, 3), Position = Vector3.new(16, 1.5, -12), Material = Enum.Material.DiamondPlate, Color = Color3.fromRGB(40, 44, 48) })
part({ Name = "Mast", Parent = beacon, Size = Vector3.new(0.5, 5, 0.5), Position = Vector3.new(16, 4.5, -12), Material = Enum.Material.Metal, Color = Color3.fromRGB(60, 64, 70) })
local orb = part({ Name = "Orb", Parent = beacon, Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4), Position = Vector3.new(16, 7.6, -12), Material = Enum.Material.Neon, Color = Color3.fromRGB(60, 255, 214) })
local glow = Instance.new("PointLight")
glow.Range = 26
glow.Brightness = 1.6
glow.Color = Color3.fromRGB(70, 255, 214)
glow.Shadows = true
glow.Parent = orb

-- Low ground mist.
local mistPart = part({ Name = "Mist", Size = Vector3.new(120, 1, 120), Position = Vector3.new(0, 2, 0), Transparency = 1, CanCollide = false, CastShadow = false })
local mist = Instance.new("ParticleEmitter")
mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
mist.Rate = 28
mist.Lifetime = NumberRange.new(9, 14)
mist.Speed = NumberRange.new(0.4, 1.2)
mist.SpreadAngle = Vector2.new(180, 180)
mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 9), NumberSequenceKeypoint.new(1, 18) })
mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.9), NumberSequenceKeypoint.new(1, 1) })
mist.Color = ColorSequence.new(Color3.fromRGB(150, 175, 180))
mist.LightInfluence = 1
mist.Rotation = NumberRange.new(0, 360)
mist.RotSpeed = NumberRange.new(-6, 6)
mist.Parent = mistPart

root.Parent = workspace

-- Lighting: moonlit night with dense blue-green fog.
for _, child in Lighting:GetChildren() do
	if child:GetAttribute("Phase8Demo") then
		child:Destroy()
	end
end
Lighting.ClockTime = 0.6
Lighting.GeographicLatitude = 38
Lighting.Brightness = 1.4
Lighting.Ambient = Color3.fromRGB(14, 20, 24)
Lighting.OutdoorAmbient = Color3.fromRGB(22, 32, 38)
Lighting.ColorShift_Top = Color3.fromRGB(120, 160, 190)
Lighting.EnvironmentDiffuseScale = 0.3
Lighting.EnvironmentSpecularScale = 0.6
Lighting.ExposureCompensation = 0.2
Lighting.GlobalShadows = true
local function effect(class, props)
	local e = Instance.new(class)
	e:SetAttribute("Phase8Demo", true)
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = Lighting
end
effect("Atmosphere", { Density = 0.46, Offset = 0.1, Color = Color3.fromRGB(96, 122, 128), Decay = Color3.fromRGB(34, 52, 58), Glare = 0, Haze = 2.4 })
effect("ColorCorrectionEffect", { Brightness = -0.02, Contrast = 0.18, Saturation = -0.22, TintColor = Color3.fromRGB(214, 232, 240) })
effect("BloomEffect", { Intensity = 0.7, Size = 30, Threshold = 1.1 })
effect("Sky", { StarCount = 1200, MoonAngularSize = 9, CelestialBodiesShown = true })

local count = 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		count += 1
	end
end
return `Phase8Demo built: {count} parts, {#trees:GetChildren()} trees`
