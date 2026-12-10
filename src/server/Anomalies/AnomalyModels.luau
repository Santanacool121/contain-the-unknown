--!strict
-- Original procedural placeholder models for anomalies (no Toolbox assets).
--
-- Every model has the same structure, which AnomalyService relies on:
--   Model (tag Anomaly, PrimaryPart = Root)
--     Root        invisible hitbox, unanchored, the only part raycasts can hit
--       Mover     Attachment with AlignPosition + AlignOrientation (server sets targets)
--     ...visual parts, welded to Root, massless, no collision/touch/query
-- Movement is physics-driven (AlignPosition), so clients see it interpolated
-- smoothly while the server only updates targets a few times per second.
--
-- Mobile: few parts (at most 20 per model), at most one light, shadows off, and at
-- most one small particle emitter.
--
-- Animation (Phase 7A): parts built with `Joint = true` hang on a Motor6D from the
-- Root (or from the part named in `To`) instead of a weld. Clients animate those
-- joints locally (Controllers/AnomalyAnimationController sets Motor6D.Transform), so
-- animation costs the server and the network nothing.
--
-- Forms (Mimic): parts with a `Form` attribute ("Disguise" / "True") are shown or
-- hidden by AnomalyModels.setDisguised.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyDefinitions = require(Shared.Anomalies.AnomalyDefinitions)
local Keys = require(Shared.Keys)

type Definition = AnomalyDefinitions.Definition

local rgb = Color3.fromRGB
local M = Enum.Material

local AnomalyModels = {}

type PartSpec = {
	Name: string,
	Size: Vector3,
	Offset: CFrame, -- relative to Root
	Color: Color3,
	Material: Enum.Material,
	Shape: Enum.PartType?,
	Transparency: number?,
	Reflectance: number?,
	CastShadow: boolean?,
	Joint: boolean?, -- Motor6D the client animates (see the header)
	To: BasePart?, -- attach to this part instead of the Root
	Form: string?, -- "Disguise" / "True" (Mimic)
}

local function visual(model: Model, root: BasePart, spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.Name
	if spec.Shape then
		part.Shape = spec.Shape
	end
	part.Size = spec.Size
	part.CFrame = root.CFrame * spec.Offset
	part.Color = spec.Color
	part.Material = spec.Material
	part.Transparency = spec.Transparency or 0
	part.Reflectance = spec.Reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = spec.CastShadow == true
	part.Locked = true
	local anchor = spec.To or root
	if spec.Joint then
		local motor = Instance.new("Motor6D")
		motor.Name = "Joint"
		motor.Part0 = anchor
		motor.Part1 = part
		motor.C0 = anchor.CFrame:ToObjectSpace(part.CFrame)
		motor.Parent = part
	else
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = anchor
		weld.Part1 = part
		weld.Parent = part
	end
	if spec.Form then
		part:SetAttribute("Form", spec.Form)
		part:SetAttribute("BaseTransparency", part.Transparency)
	end
	part.Parent = model
	return part
end

local function light(className: string, parent: Instance, color: Color3, range: number, brightness: number)
	local l = Instance.new(className) :: PointLight
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

-- Cylinders in Roblox run along X; this turns one upright.
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)
-- ...and this points one forward (-Z).
local FORWARD = CFrame.Angles(0, math.pi / 2, 0)

local builders: { [string]: (model: Model, root: BasePart, def: Definition) -> () } = {}

-- Hitbox (Root) size per builder.
local HITBOX: { [string]: Vector3 } = {
	Blob = Vector3.new(4.4, 4.4, 4.4),
	Watcher = Vector3.new(2.8, 9, 2),
	Void = Vector3.new(4.8, 6, 4.8),
	Shade = Vector3.new(2.6, 7, 2),
	Shard = Vector3.new(4.6, 4.6, 6),
	Mimic = Vector3.new(2.4, 6, 1.6),
	Echo = Vector3.new(3, 7.5, 3),
	Colossus = Vector3.new(6, 9, 4.5),
	Eclipse = Vector3.new(6, 6, 6),
	Unknown = Vector3.new(5, 6, 5),
}

-- CTU-001: glowing green goo with two glossy black eyes, dripping onto a puddle.
builders.Blob = function(model, root, def)
	local goo = def.Model.Color
	local body = visual(model, root, {
		Name = "Body",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4.4, 4.4, 4.4),
		Offset = CFrame.new(0, 0, 0),
		Color = goo,
		Material = M.Neon,
		Transparency = 0.2,
	})
	visual(model, root, {
		Name = "Neck",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.4, 2.4, 2.4),
		Offset = CFrame.new(0, 2.1, 0.1),
		Color = goo,
		Material = M.Neon,
		Transparency = 0.25,
		Joint = true,
	})
	-- A darker nucleus drifting inside the translucent body.
	visual(model, root, {
		Name = "Nucleus",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.5, 1.5, 1.5),
		Offset = CFrame.new(0.4, -0.2, 0.5),
		Color = rgb(30, 120, 20),
		Material = M.SmoothPlastic,
		Transparency = 0.15,
		Joint = true,
	})
	for i, offset in
		{
			Vector3.new(-1.3, -1.9, -0.6),
			Vector3.new(1.4, -1.8, -0.3),
			Vector3.new(-0.4, -2.0, 1.1),
			Vector3.new(0.6, -2.2, -1.2),
		}
	do
		visual(model, root, {
			Name = "Drip" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2 + i * 0.15, 0.5, 0.5),
			Offset = CFrame.new(offset) * UPRIGHT,
			Color = goo,
			Material = M.Neon,
			Transparency = 0.2,
			Joint = true,
		})
	end
	visual(model, root, {
		Name = "Puddle",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 5.5, 5.5),
		Offset = CFrame.new(0, -def.Model.HoverHeight + 0.08, 0) * UPRIGHT,
		Color = goo,
		Material = M.Neon,
		Transparency = 0.35,
	})
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.15, 1.15, 1.15),
			Offset = CFrame.new(side * 0.8, 0.45, -1.75),
			Color = rgb(8, 8, 10),
			Material = M.SmoothPlastic,
			Reflectance = 0.35,
		})
		visual(model, root, {
			Name = "EyeGlint",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.28, 0.28, 0.28),
			Offset = CFrame.new(side * 0.8 + 0.2, 0.7, -2.27),
			Color = rgb(255, 255, 255),
			Material = M.Neon,
		})
	end
	light("PointLight", body, goo, 12, 1.2)
end

-- CTU-002: tall, gaunt figure under a torn grey tarp shroud, with overlong arms and
-- an old surveillance camera where a face should be. A red iris glows in the lens.
builders.Watcher = function(model, root, _def)
	local shroud = rgb(92, 90, 84)
	local skin = rgb(170, 166, 152)
	local dark = rgb(24, 24, 26)
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Leg",
			Size = Vector3.new(0.55, 4.4, 0.55),
			Offset = CFrame.new(side * 0.45, -2.4, 0),
			Color = dark,
			Material = M.Slate,
		})
		visual(model, root, {
			Name = "UpperArm",
			Size = Vector3.new(0.35, 3.1, 0.35),
			Offset = CFrame.new(side * 1.45, 1.25, -0.1) * CFrame.Angles(0, 0, side * 0.08),
			Color = skin,
			Material = M.Slate,
			Joint = true,
		})
		visual(model, root, {
			Name = "Forearm",
			Size = Vector3.new(0.3, 3.3, 0.3),
			Offset = CFrame.new(side * 1.62, -1.9, -0.25) * CFrame.Angles(0.12, 0, side * 0.03),
			Color = skin,
			Material = M.Slate,
		})
		visual(model, root, {
			Name = "Hand",
			Size = Vector3.new(0.55, 1.2, 0.15),
			Offset = CFrame.new(side * 1.7, -4.0, -0.45) * CFrame.Angles(0.15, 0, 0),
			Color = skin,
			Material = M.Slate,
		})
	end
	visual(model, root, {
		Name = "Shroud",
		Size = Vector3.new(2.3, 3.8, 1.2),
		Offset = CFrame.new(0, 0.9, 0),
		Color = shroud,
		Material = M.Fabric,
		CastShadow = true,
	})
	visual(model, root, {
		Name = "ShroudHem",
		Size = Vector3.new(2.7, 1.3, 1.4),
		Offset = CFrame.new(0, -1.5, 0.05) * CFrame.Angles(0, 0, 0.05),
		Color = rgb(70, 68, 62),
		Material = M.Fabric,
	})
	visual(model, root, {
		Name = "Shoulders",
		Size = Vector3.new(2.9, 0.5, 1.1),
		Offset = CFrame.new(0, 2.85, -0.1) * CFrame.Angles(-0.2, 0, 0),
		Color = shroud,
		Material = M.Fabric,
	})
	visual(model, root, {
		Name = "Neck",
		Size = Vector3.new(0.35, 0.8, 0.35),
		Offset = CFrame.new(0, 3.35, -0.25) * CFrame.Angles(-0.35, 0, 0),
		Color = skin,
		Material = M.Slate,
	})
	local headCf = CFrame.new(0, 4.05, -0.45) * CFrame.Angles(-0.15, 0, 0.12)
	local head = visual(model, root, {
		Name = "CameraHead",
		Size = Vector3.new(1.3, 1.1, 1.6),
		Offset = headCf,
		Color = dark,
		Material = M.Metal,
		Joint = true, -- the lens twitches and tracks (client animation)
	})
	visual(model, root, {
		Name = "Lens",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.45, 0.95, 0.95),
		Offset = headCf * CFrame.new(0, 0, -0.95) * FORWARD,
		Color = rgb(10, 10, 12),
		Material = M.Glass,
		Reflectance = 0.4,
		To = head,
	})
	local iris = visual(model, root, {
		Name = "Iris",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.32, 0.32, 0.32),
		Offset = headCf * CFrame.new(0, 0, -1.2),
		Color = rgb(255, 30, 20),
		Material = M.Neon,
		To = head,
	})
	visual(model, root, {
		Name = "Cable",
		Size = Vector3.new(0.12, 1.8, 0.12),
		Offset = CFrame.new(0.45, 3.0, 0.35) * CFrame.Angles(0.2, 0, -0.1),
		Color = dark,
		Material = M.SmoothPlastic,
	})
	light("PointLight", iris, rgb(255, 40, 30), 9, 1.1)
end

-- CTU-003: egg-shaped shell of glossy black-violet around a dark core, with a
-- faint violet halo and crackling sparks.
builders.Void = function(model, root, def)
	local violet = def.Model.Color
	local shell = visual(model, root, {
		Name = "Shell",
		Size = Vector3.new(4.6, 5.8, 4.6),
		Offset = CFrame.new(),
		Color = rgb(28, 14, 70),
		Material = M.Glass,
		Transparency = 0.12,
		Reflectance = 0.3,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = shell
	visual(model, root, {
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.6, 2.6, 2.6),
		Offset = CFrame.new(0, -0.3, 0),
		Color = rgb(6, 0, 16),
		Material = M.SmoothPlastic,
	})
	local glow = visual(model, root, {
		Name = "Glow",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.1, 1.1, 1.1),
		Offset = CFrame.new(0, -1.1, -1.4),
		Color = violet,
		Material = M.Neon,
		Joint = true, -- orbits the core (client animation)
	})
	visual(model, root, {
		Name = "Halo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 8.5, 8.5),
		Offset = CFrame.Angles(0.35, 0, math.pi / 2 + 0.25),
		Color = violet,
		Material = M.Neon,
		Transparency = 0.7,
		Joint = true, -- spins (client animation)
	})

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Discharge"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(rgb(210, 150, 255), violet)
	sparks.LightEmission = 1
	sparks.Rate = 10
	sparks.Lifetime = NumberRange.new(0.25, 0.55)
	sparks.Speed = NumberRange.new(4, 9)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Parent = shell
	light("PointLight", glow, violet, 16, 2)
end

-- CTU-004: a tall, thin figure of layered dark smoke. The legs dissolve into
-- trailing wisps, the arms end in long hooked hands, and two pale eyes are the
-- only bright thing about it. No light of its own: it is meant to be hard to see.
builders.Shade = function(model, root, def)
	local smoke = def.Model.Color
	local haze = rgb(38, 42, 54)
	local function wisp(name: string, size: Vector3, offset: CFrame, transparency: number, joint: boolean?)
		return visual(model, root, {
			Name = name,
			Size = size,
			Offset = offset,
			Color = if transparency > 0.4 then haze else smoke,
			Material = M.SmoothPlastic,
			Transparency = transparency,
			Joint = joint,
		})
	end
	wisp("Chest", Vector3.new(1.5, 2.2, 0.8), CFrame.new(0, 1.3, 0) * CFrame.Angles(0.12, 0, 0), 0.1)
	wisp("Ribs", Vector3.new(1.9, 1.4, 1), CFrame.new(0, 1.6, 0.05) * CFrame.Angles(0.12, 0, 0), 0.55)
	wisp("Waist", Vector3.new(0.9, 1.6, 0.6), CFrame.new(0, -0.3, 0.1), 0.2)
	wisp("Neck", Vector3.new(0.35, 0.7, 0.35), CFrame.new(0, 2.65, -0.2) * CFrame.Angles(-0.4, 0, 0), 0.15)
	local headPart = visual(model, root, {
		Name = "Head",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.05, 1.3, 1.1),
		Offset = CFrame.new(0, 3.2, -0.45),
		Color = smoke,
		Material = M.SmoothPlastic,
		Joint = true,
	})
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.2, 0.14, 0.12),
			Offset = CFrame.new(side * 0.22, 3.28, -0.98),
			Color = rgb(170, 220, 255),
			Material = M.Neon,
			To = headPart,
		})
		-- Legs dissolve into smoke trails.
		wisp(
			"Trail",
			Vector3.new(0.45, 2.6, 0.45),
			CFrame.new(side * 0.35, -2.1, 0.25) * CFrame.Angles(0.25, 0, side * 0.12),
			0.35,
			true
		)
		local upper = wisp(
			"UpperArm",
			Vector3.new(0.3, 2.3, 0.3),
			CFrame.new(side * 1.05, 1.3, -0.1) * CFrame.Angles(0.1, 0, side * 0.35),
			0.15,
			true
		)
		visual(model, root, {
			Name = "Forearm",
			Size = Vector3.new(0.24, 2.4, 0.24),
			Offset = CFrame.new(side * 1.75, -0.6, -0.4) * CFrame.Angles(0.35, 0, side * 0.12),
			Color = smoke,
			Material = M.SmoothPlastic,
			Transparency = 0.2,
			To = upper,
		})
		visual(model, root, {
			Name = "Hand",
			Size = Vector3.new(0.5, 1.3, 0.12),
			Offset = CFrame.new(side * 1.95, -2.05, -0.9) * CFrame.Angles(0.6, 0, side * 0.2),
			Color = smoke,
			Material = M.SmoothPlastic,
			Transparency = 0.1,
			To = upper,
		})
	end
	wisp("Veil", Vector3.new(2.4, 3.2, 0.2), CFrame.new(0, 0.6, 0.55) * CFrame.Angles(0.2, 0, 0), 0.7, true)

	local drift = Instance.new("ParticleEmitter")
	drift.Name = "Drift"
	drift.Texture = "rbxasset://textures/particles/smoke_main.dds"
	drift.Color = ColorSequence.new(rgb(20, 22, 30))
	drift.LightInfluence = 1
	drift.Transparency = NumberSequence.new(0.55, 1)
	drift.Rate = 4
	drift.Lifetime = NumberRange.new(1.2, 2)
	drift.Speed = NumberRange.new(0.5, 1.5)
	drift.Size = NumberSequence.new(1.2, 2.6)
	drift.SpreadAngle = Vector2.new(30, 30)
	drift.Parent = root
end

-- CTU-005: a hunched, four-legged creature built from red crystal plates around a
-- glowing core, with a heavy angular head and a crown of jagged spines.
builders.Shard = function(model, root, def)
	local crystal = def.Model.Color
	local deep = rgb(90, 14, 12)
	local amber = rgb(255, 150, 60)
	local body = visual(model, root, {
		Name = "Body",
		Size = Vector3.new(3.4, 2.6, 4.6),
		Offset = CFrame.new(0, 0.2, 0.3) * CFrame.Angles(-0.12, 0, 0),
		Color = deep,
		Material = M.Glass,
		Transparency = 0.15,
		Reflectance = 0.2,
	})
	local core = visual(model, root, {
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.6, 1.6, 1.6),
		Offset = CFrame.new(0, 0.3, 0),
		Color = amber,
		Material = M.Neon,
		Joint = true, -- pulses (client animation)
	})
	local head = visual(model, root, {
		Name = "Head",
		Size = Vector3.new(2, 1.5, 1.8),
		Offset = CFrame.new(0, 0.1, -2.6) * CFrame.Angles(0.2, 0, 0),
		Color = crystal,
		Material = M.Glass,
		Transparency = 0.1,
		Joint = true,
	})
	visual(model, root, {
		Name = "Jaw",
		Size = Vector3.new(1.6, 0.5, 1.5),
		Offset = CFrame.new(0, -0.75, -2.75) * CFrame.Angles(0.05, 0, 0),
		Color = deep,
		Material = M.Glass,
		To = head,
	})
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Eye",
			Size = Vector3.new(0.4, 0.18, 0.1),
			Offset = CFrame.new(side * 0.5, 0.3, -3.52) * CFrame.Angles(0, 0, side * -0.3),
			Color = amber,
			Material = M.Neon,
			To = head,
		})
		for _, z in { -1.4, 1.6 } do
			visual(model, root, {
				Name = "Leg",
				Size = Vector3.new(0.7, 2.6, 0.8),
				Offset = CFrame.new(side * 1.45, -1.6, z) * CFrame.Angles(0, 0, side * -0.18),
				Color = deep,
				Material = M.Glass,
				Joint = true,
			})
		end
		visual(model, root, {
			Name = "ShoulderSpike",
			Shape = Enum.PartType.Wedge,
			Size = Vector3.new(0.5, 2.2, 1.2),
			Offset = CFrame.new(side * 1.8, 1.4, -1.2) * CFrame.Angles(-0.2, 0, side * -0.5),
			Color = crystal,
			Material = M.Glass,
			Transparency = 0.1,
		})
	end
	for i, spec in
		{
			{ 0, 2.4, -0.9, 2.8 },
			{ 0.7, 2.1, 0.3, 2.3 },
			{ -0.7, 2.2, 0.6, 2.5 },
			{ 0.2, 1.8, 1.8, 1.9 },
			{ -0.4, 2.9, -1.8, 3.1 },
		}
	do
		visual(model, root, {
			Name = "Spine" .. i,
			Shape = Enum.PartType.Wedge,
			Size = Vector3.new(0.5, spec[4], 1.1),
			Offset = CFrame.new(spec[1], spec[2], spec[3]) * CFrame.Angles(-0.25, 0, spec[1] * -0.3),
			Color = if i % 2 == 0 then crystal else rgb(255, 110, 70),
			Material = M.Glass,
			Transparency = 0.05,
		})
	end
	light("PointLight", core, rgb(255, 90, 40), 12, 1.6)
	local _ = body
end

-- CTU-006: two forms in one model.
--   Disguise: generic research staff in a white lab coat with a plain blue staff
--             badge. No name anywhere. Small mistakes: arms a touch too long, eyes
--             that glint, a head that turns too far (client animation).
--   True:     the coat splits; a tall dark body with long jointed arms, hooked hands
--             and a narrow face split by a glowing seam.
builders.Mimic = function(model, root, _def)
	local coat = rgb(226, 226, 220)
	local trousers = rgb(48, 52, 60)
	local skinTone = rgb(196, 160, 130)
	local dark = rgb(30, 28, 32)
	local seam = rgb(255, 196, 120)
	local function part(spec: PartSpec)
		return visual(model, root, spec)
	end
	-- Disguise
	local head = part({
		Name = "Head",
		Size = Vector3.new(1, 1.1, 1),
		Offset = CFrame.new(0, 2.35, 0),
		Color = skinTone,
		Material = M.SmoothPlastic,
		Joint = true,
		Form = "Disguise",
	})
	part({
		Name = "Hair",
		Size = Vector3.new(1.05, 0.35, 1.05),
		Offset = CFrame.new(0, 2.95, 0.05),
		Color = rgb(60, 44, 34),
		Material = M.SmoothPlastic,
		To = head,
		Form = "Disguise",
	})
	for _, side in { -1, 1 } do
		part({
			Name = "Eye",
			Size = Vector3.new(0.14, 0.1, 0.05),
			Offset = CFrame.new(side * 0.22, 2.45, -0.51),
			Color = rgb(235, 245, 255),
			Material = M.Neon, -- the eyes catch the light: a clue
			To = head,
			Form = "Disguise",
		})
		part({
			Name = "Sleeve",
			Size = Vector3.new(0.5, 2.6, 0.55), -- a little too long for a person
			Offset = CFrame.new(side * 1.05, 0.55, 0),
			Color = coat,
			Material = M.Fabric,
			Joint = true,
			Form = "Disguise",
		})
		part({
			Name = "Leg",
			Size = Vector3.new(0.55, 2.3, 0.6),
			Offset = CFrame.new(side * 0.35, -1.85, 0),
			Color = trousers,
			Material = M.Fabric,
			Joint = true,
			Form = "Disguise",
		})
	end
	part({
		Name = "Coat",
		Size = Vector3.new(1.6, 2.4, 0.8),
		Offset = CFrame.new(0, 0.6, 0),
		Color = coat,
		Material = M.Fabric,
		Form = "Disguise",
	})
	part({
		Name = "Badge",
		Size = Vector3.new(0.35, 0.22, 0.05),
		Offset = CFrame.new(0.42, 1.2, -0.42),
		Color = rgb(70, 130, 210),
		Material = M.SmoothPlastic,
		Form = "Disguise",
	})
	-- True form
	local body = part({
		Name = "TrueBody",
		Size = Vector3.new(1.3, 3.4, 0.8),
		Offset = CFrame.new(0, 0.4, 0.1) * CFrame.Angles(0.15, 0, 0),
		Color = dark,
		Material = M.Slate,
		Form = "True",
	})
	local face = part({
		Name = "TrueHead",
		Size = Vector3.new(0.8, 1.8, 0.8),
		Offset = CFrame.new(0, 2.7, -0.35) * CFrame.Angles(-0.3, 0, 0),
		Color = rgb(70, 66, 70),
		Material = M.Slate,
		Joint = true,
		Form = "True",
	})
	local slit = part({
		Name = "Seam",
		Size = Vector3.new(0.12, 1.5, 0.06),
		Offset = CFrame.new(0, 2.75, -0.78) * CFrame.Angles(-0.3, 0, 0),
		Color = seam,
		Material = M.Neon,
		To = face,
		Form = "True",
	})
	for _, side in { -1, 1 } do
		local arm = part({
			Name = "TrueArm",
			Size = Vector3.new(0.3, 4.4, 0.3),
			Offset = CFrame.new(side * 1.2, -0.3, -0.3) * CFrame.Angles(0.25, 0, side * 0.22),
			Color = dark,
			Material = M.Slate,
			Joint = true,
			Form = "True",
		})
		part({
			Name = "Claw",
			Shape = Enum.PartType.Wedge,
			Size = Vector3.new(0.2, 1.2, 0.6),
			Offset = CFrame.new(side * 1.7, -2.7, -0.9) * CFrame.Angles(0.9, 0, side * 0.2),
			Color = rgb(200, 196, 186),
			Material = M.SmoothPlastic,
			To = arm,
			Form = "True",
		})
	end
	light("PointLight", slit, seam, 8, 1.2)
	local _ = body
end

-- CTU-007: a floating spectral figure. A long translucent mantle narrowing to a
-- wisp, a bright core where a heart would be, a smooth faceless head crowned with a
-- fan of thin glowing filaments, and a resonance ring that turns around it.
builders.Echo = function(model, root, def)
	local glow = def.Model.Color
	local pale = rgb(200, 230, 255)
	local mantle = rgb(110, 150, 210)
	visual(model, root, {
		Name = "Mantle",
		Size = Vector3.new(2.4, 3.6, 1.6),
		Offset = CFrame.new(0, 0.8, 0),
		Color = mantle,
		Material = M.Glass,
		Transparency = 0.45,
		Reflectance = 0.1,
	})
	-- The lower body tapers into a wisp in two narrowing pieces.
	for i, w in { 1.4, 0.6 } do
		visual(model, root, {
			Name = "Wisp",
			Size = Vector3.new(w, 1.4, w * 0.8),
			Offset = CFrame.new(0, -1.6 - (i - 1) * 1.2, 0.12 * i) * CFrame.Angles(0.08 * i, 0, 0),
			Color = mantle,
			Material = M.Glass,
			Transparency = 0.5 + i * 0.12,
			Joint = i == 2,
		})
	end
	local core = visual(model, root, {
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.9, 0.9, 0.9),
		Offset = CFrame.new(0, 1.2, -0.2),
		Color = glow,
		Material = M.Neon,
		Joint = true,
	})
	light("PointLight", core, glow, 14, 1.3)
	local head = visual(model, root, {
		Name = "Head",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.3, 1.5, 1.3),
		Offset = CFrame.new(0, 3.35, 0),
		Color = pale,
		Material = M.SmoothPlastic,
		Transparency = 0.2,
		Joint = true,
	})
	-- A dark hollow where a face would be.
	visual(model, root, {
		Name = "Hollow",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.75, 0.9, 0.3),
		Offset = CFrame.new(0, 3.3, -0.55),
		Color = rgb(12, 18, 30),
		Material = M.SmoothPlastic,
		To = head,
	})
	-- Filaments fanning out behind and above the head.
	for i = -1, 1 do
		visual(model, root, {
			Name = "Filament",
			Size = Vector3.new(0.12, 2.2 - math.abs(i) * 0.4, 0.12),
			Offset = CFrame.new(0, 3.5, 0.25) * CFrame.Angles(0.35, 0, i * 0.55) * CFrame.new(0, 1.3, 0),
			Color = glow,
			Material = M.Neon,
			Transparency = 0.15,
			To = head,
		})
	end
	-- Long thin arms that fade towards the hands.
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Arm",
			Size = Vector3.new(0.3, 3.2, 0.3),
			Offset = CFrame.new(side * 1.55, 0.9, -0.1) * CFrame.Angles(0.15, 0, side * 0.22),
			Color = pale,
			Material = M.Glass,
			Transparency = 0.5,
			Joint = true,
		})
	end
	-- The resonance ring: a tilted hexagon of glowing bars on one turning joint.
	local hub = visual(model, root, {
		Name = "Ring",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Offset = CFrame.new(0, 1.2, 0) * CFrame.Angles(0.25, 0, 0),
		Color = glow,
		Material = M.Neon,
		Transparency = 1,
		Joint = true,
	})
	local radius, count = 2.2, 6
	for k = 1, count do
		local a = (k / count) * math.pi * 2
		visual(model, root, {
			Name = "RingSegment",
			Size = Vector3.new(2 * radius * math.sin(math.pi / count) + 0.1, 0.16, 0.16),
			Offset = CFrame.new(0, 1.2, 0)
				* CFrame.Angles(0.25, 0, 0)
				* CFrame.Angles(0, a, 0)
				* CFrame.new(0, 0, -radius * math.cos(math.pi / count)),
			Color = glow,
			Material = M.Neon,
			Transparency = 0.2 + (k % 2) * 0.2,
			To = hub,
		})
	end
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "Motes"
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(glow)
	motes.LightEmission = 0.8
	motes.Transparency = NumberSequence.new(0.3, 1)
	motes.Rate = 5
	motes.Lifetime = NumberRange.new(1.5, 2.5)
	motes.Speed = NumberRange.new(0.3, 1)
	motes.Size = NumberSequence.new(0.25, 0)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = root
end

-- CTU-008: a hulking figure of stacked mine rock. Seams of molten orange light run
-- through the chest, arms and brow. Arms and legs hang on joints: the client swings
-- them as it walks and raises both arms overhead for the wind-up of a slam.
builders.Colossus = function(model, root, def)
	local glow = def.Model.Color
	local rock = rgb(74, 68, 62)
	local dark = rgb(48, 44, 41)
	visual(model, root, {
		Name = "Torso",
		Size = Vector3.new(5.2, 4, 3.4),
		Offset = CFrame.new(0, 0.9, 0) * CFrame.Angles(0.08, 0, 0),
		Color = rock,
		Material = M.Slate,
	})
	visual(model, root, {
		Name = "Hips",
		Size = Vector3.new(4.2, 1.3, 2.8),
		Offset = CFrame.new(0, -1.55, 0.1),
		Color = dark,
		Material = M.Slate,
	})
	local core = visual(model, root, {
		Name = "Core",
		Size = Vector3.new(2.2, 1.8, 0.3),
		Offset = CFrame.new(0, 1.1, -1.72) * CFrame.Angles(0.08, 0, 0.12),
		Color = glow,
		Material = M.Neon,
		Joint = true, -- glows brighter before a slam (client)
	})
	light("PointLight", core, glow, 16, 1.4)
	local head = visual(model, root, {
		Name = "Head",
		Size = Vector3.new(1.9, 1.4, 1.7),
		Offset = CFrame.new(0, 3.45, -0.5),
		Color = dark,
		Material = M.Slate,
		Joint = true,
	})
	visual(model, root, {
		Name = "Brow",
		Size = Vector3.new(1.4, 0.18, 0.12),
		Offset = CFrame.new(0, 3.55, -1.37),
		Color = glow,
		Material = M.Neon,
		To = head,
	})
	for _, side in { -1, 1 } do
		visual(model, root, {
			Name = "Shoulder",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2.3, 2.3, 2.3),
			Offset = CFrame.new(side * 2.8, 2.4, 0),
			Color = rock,
			Material = M.Slate,
		})
		local arm = visual(model, root, {
			Name = "Arm",
			Size = Vector3.new(1.5, 4.2, 1.5),
			Offset = CFrame.new(side * 3.45, 0.35, -0.1) * CFrame.Angles(0, 0, side * 0.08),
			Color = rock,
			Material = M.Slate,
			Joint = true,
		})
		visual(model, root, {
			Name = "Fist",
			Size = Vector3.new(2, 1.8, 2),
			Offset = CFrame.new(side * 3.6, -2.4, -0.2),
			Color = dark,
			Material = M.Slate,
			To = arm,
		})
		visual(model, root, {
			Name = "ArmSeam",
			Size = Vector3.new(0.16, 3, 0.16),
			Offset = CFrame.new(side * 3.45, 0.5, -0.88) * CFrame.Angles(0, 0, side * 0.2),
			Color = glow,
			Material = M.Neon,
			To = arm,
		})
		visual(model, root, {
			Name = "Leg",
			Size = Vector3.new(1.9, 2.8, 1.9),
			Offset = CFrame.new(side * 1.35, -3.15, 0.1),
			Color = dark,
			Material = M.Slate,
			Joint = true,
		})
		visual(model, root, {
			Name = "Crag",
			Shape = Enum.PartType.Wedge,
			Size = Vector3.new(0.9, 2.2, 1.6),
			Offset = CFrame.new(side * 1.1, 3.1, 1.2) * CFrame.Angles(-0.5, 0, side * -0.35),
			Color = rock,
			Material = M.Slate,
		})
	end
	visual(model, root, {
		Name = "Seam",
		Size = Vector3.new(3.6, 0.16, 0.12),
		Offset = CFrame.new(0, -0.6, -1.66) * CFrame.Angles(0.08, 0, -0.18),
		Color = glow,
		Material = M.Neon,
	})
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(rgb(120, 110, 100))
	dust.Transparency = NumberSequence.new(0.7, 1)
	dust.Rate = 2
	dust.Lifetime = NumberRange.new(1.5, 2.5)
	dust.Speed = NumberRange.new(0.5, 1.2)
	dust.Size = NumberSequence.new(1, 2.5)
	dust.SpreadAngle = Vector2.new(60, 60)
	dust.EmissionDirection = Enum.NormalId.Bottom
	dust.Parent = root
end

-- CTU-009: a sphere of perfect dark inside a burning corona ring, a thinner outer
-- ring on another tilt, and four motes orbiting. Every glow part is Neon; the
-- client spins the rings and motes (Joint), and dims the corona before a blackout.
builders.Eclipse = function(model, root, def)
	local flame = def.Model.Color
	visual(model, root, {
		Name = "Disc",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4.4, 4.4, 4.4),
		Offset = CFrame.new(),
		Color = rgb(3, 2, 6),
		Material = M.SmoothPlastic,
	})
	local corona = visual(model, root, {
		Name = "Corona",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.25, 6.2, 6.2),
		Offset = FORWARD * UPRIGHT,
		Color = flame,
		Material = M.Neon,
		Transparency = 0.15,
		Joint = true, -- swells before a flare, dims before a blackout (client)
	})
	visual(model, root, {
		Name = "Halo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 9, 9),
		Offset = CFrame.Angles(0.5, 0, math.pi / 2 + 0.3),
		Color = rgb(255, 230, 170),
		Material = M.Neon,
		Transparency = 0.6,
		Joint = true, -- spins (client)
	})
	for i = 1, 4 do
		local a = i * math.pi / 2
		visual(model, root, {
			Name = "Mote",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.5, 0.5, 0.5),
			Offset = CFrame.new(math.cos(a) * 4, math.sin(a) * 0.8, math.sin(a) * 4),
			Color = flame,
			Material = M.Neon,
			Joint = true, -- orbits (client)
		})
	end
	light("PointLight", corona, flame, 18, 1.6)
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(rgb(255, 230, 160), flame)
	embers.LightEmission = 1
	embers.Rate = 6
	embers.Lifetime = NumberRange.new(0.6, 1.2)
	embers.Speed = NumberRange.new(1, 3)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Size = NumberSequence.new(0.35, 0)
	embers.Parent = corona
end

-- CTU-010: a hole in the world (a black core in a red rim) with angular fragments
-- hanging around it at odd angles. The client jitters the fragments and turns the
-- frame (skipped with Reduce Motion): it never quite holds one shape.
builders.Unknown = function(model, root, def)
	local rim = def.Model.Color
	visual(model, root, {
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.6, 2.6, 2.6),
		Offset = CFrame.new(),
		Color = rgb(0, 0, 0),
		Material = M.SmoothPlastic,
	})
	local glow = visual(model, root, {
		Name = "Rim",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3.1, 3.1, 3.1),
		Offset = CFrame.new(),
		Color = rim,
		Material = M.Neon,
		Transparency = 0.65,
		Joint = true, -- flickers (client)
	})
	local frame = visual(model, root, {
		Name = "Frame",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Offset = CFrame.new(),
		Color = rim,
		Material = M.Neon,
		Transparency = 1,
		Joint = true, -- turns slowly; the fragments hang from it (client)
	})
	-- Fixed irregular placement (radius, height, size, tilt): the same shape every
	-- time, so it reads as one creature that will not stay still.
	local R = { 3.1, 2.7, 3.6, 2.9, 3.4, 2.6, 3.8, 3.0, 2.8 }
	local Y = { 1.6, -1.2, 0.4, 2.1, -2.0, 0.9, -0.5, 1.9, -1.7 }
	local T = { 0.6, -0.8, 0.3, -0.4, 0.9, -0.2, 0.7, -0.9, 0.1 }
	for i = 1, 9 do
		local a = i * 2 * math.pi / 9
		local s = 0.5 + (i % 4) * 0.4
		visual(model, root, {
			Name = if i % 3 == 0 then "Glint" else "Fragment",
			Shape = if i % 2 == 0 then Enum.PartType.Wedge else Enum.PartType.Block,
			Size = Vector3.new(0.4 + (i % 3) * 0.2, 0.9 + s, 0.25 + (i % 2) * 0.2),
			Offset = CFrame.new(math.cos(a) * R[i], Y[i], math.sin(a) * R[i]) * CFrame.Angles(T[i], a, -T[i]),
			Color = if i % 3 == 0 then rim else rgb(22, 18, 30),
			Material = if i % 3 == 0 then M.Neon else M.Glass,
			Reflectance = if i % 3 == 0 then 0 else 0.4,
			Joint = true, -- jitters (client)
			To = frame,
		})
	end
	light("PointLight", glow, rim, 16, 1.5)
end

-- Shows the Mimic's disguise (true) or its true form (false). Safe on any model.
function AnomalyModels.setDisguised(model: Model, disguised: boolean)
	local hasForms = false
	for _, d in model:GetDescendants() do
		if d:GetAttribute("Form") ~= nil then
			hasForms = true
			break
		end
	end
	if not hasForms then
		-- A concealed Echo or Echo decoy looks the same as ever; only the attribute
		-- (read by the scanner as "unverified signal") changes.
		model:SetAttribute(Keys.Attributes.Disguised, if disguised then true else nil)
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local form = d:GetAttribute("Form")
			if form == "Disguise" or form == "True" then
				local base = d:GetAttribute("BaseTransparency") or 0
				local visible = (form == "Disguise") == disguised
				d.Transparency = if visible then base else 1
			end
		elseif d:IsA("Light") then
			d.Enabled = not disguised
		end
	end
	model:SetAttribute(Keys.Attributes.Disguised, if disguised then true else nil)
end

-- A small cluster of red crystal (Shard growth). Anchored scenery: no tag, no
-- prompt and no value of its own. Containment adds a prompt to remove it.
function AnomalyModels.crystalGrowth(cf: CFrame, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "CrystalGrowth"
	local main: BasePart? = nil
	for i, spec in
		{
			{ Vector3.new(0.9, 2.6, 0.9), CFrame.new(0, 1.2, 0) * CFrame.Angles(0.1, 0, 0.12) },
			{ Vector3.new(0.6, 1.7, 0.6), CFrame.new(0.7, 0.75, 0.3) * CFrame.Angles(-0.2, 0.4, -0.5) },
			{ Vector3.new(0.5, 1.3, 0.5), CFrame.new(-0.6, 0.55, -0.3) * CFrame.Angles(0.3, 0.8, 0.45) },
		}
	do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "Crystal" else "Splinter"
		p.Size = spec[1] * scale
		p.CFrame = cf * CFrame.new(spec[2].Position * scale) * spec[2].Rotation
		p.Color = if i == 1 then rgb(230, 60, 40) else rgb(255, 120, 70)
		p.Material = M.Glass
		p.Transparency = 0.1
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = i == 1
		p.CastShadow = false
		p.Locked = true
		p.Parent = model
		if i == 1 then
			main = p
		end
	end
	model.PrimaryPart = main
	return model
end

-- A glowing fracture in the chamber floor (Colossus integrity need). Anchored
-- scenery with no value; containment adds a prompt to repair it.
function AnomalyModels.structuralCrack(cf: CFrame, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "StructuralCrack"
	local main: BasePart? = nil
	for i, spec in
		{
			{ Vector3.new(0.35, 0.12, 3.2), CFrame.new(0, 0.06, 0) },
			{ Vector3.new(0.25, 0.12, 1.6), CFrame.new(0.55, 0.06, -1.1) * CFrame.Angles(0, 0.7, 0) },
			{ Vector3.new(1.2, 0.5, 1), CFrame.new(-0.6, 0.25, 0.9) * CFrame.Angles(0.2, 0.5, 0.1) },
		}
	do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "Crack" elseif i == 2 then "Fork" else "Rubble"
		p.Size = spec[1] * scale
		p.CFrame = cf * CFrame.new(spec[2].Position * scale) * spec[2].Rotation
		p.Color = if i == 3 then rgb(74, 68, 62) else rgb(255, 120, 40)
		p.Material = if i == 3 then M.Slate else M.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = i == 1
		p.CastShadow = false
		p.Locked = true
		p.Parent = model
		if i == 1 then
			main = p
		end
	end
	model.PrimaryPart = main
	return model
end

-- A reality tear (Phase 7C, the Unknown's last maintenance stage): a thin upright
-- slit of red light with a black centre, hanging just above the floor. Scenery only:
-- anchored, no collision, never an anomaly, no value.
function AnomalyModels.realityTear(cf: CFrame, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "RealityTear"
	local main: BasePart? = nil
	for i, spec in
		{
			{ Vector3.new(0.3, 3.4, 1.1), rgb(255, 80, 110), M.Neon, 0.2 },
			{ Vector3.new(0.34, 2.6, 0.5), rgb(0, 0, 0), M.SmoothPlastic, 0 },
		}
	do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "Tear" else "TearCore"
		p.Size = spec[1] * scale
		p.CFrame = cf * CFrame.new(0, 2.4 * scale, 0) * CFrame.Angles(0, 0, 0.12)
		p.Color = spec[2]
		p.Material = spec[3]
		p.Transparency = spec[4]
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = i == 1
		p.CastShadow = false
		p.Locked = true
		p.Parent = model
		if i == 1 then
			main = p
		end
	end
	model.PrimaryPart = main
	return model
end

AnomalyModels.Builders = builders

-- Builds the model for `def` with its Root at `cf`. The caller parents it.
function AnomalyModels.build(def: Definition, cf: CFrame, uid: string): Model
	local builder = builders[def.Model.Builder]
	assert(builder, `No model builder "{def.Model.Builder}" for {def.Id}`)

	local model = Instance.new("Model")
	model.Name = `{def.Key}_{uid}`

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = HITBOX[def.Model.Builder] or Vector3.new(4, 4, 4)
	root.CFrame = cf
	root.Transparency = 1
	root.Anchored = false
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = true -- capture and sight raycasts hit this
	root.CastShadow = false
	root.Locked = true
	root.Parent = model
	model.PrimaryPart = root

	local mover = Instance.new("Attachment")
	mover.Name = "Mover"
	mover.Parent = root
	local align = Instance.new("AlignPosition")
	align.Name = "AlignPosition"
	align.Mode = Enum.PositionAlignmentMode.OneAttachment
	align.Attachment0 = mover
	align.MaxForce = 1e6
	align.MaxVelocity = def.MoveSpeed
	align.Responsiveness = 25
	align.Position = cf.Position
	align.Parent = root
	local orient = Instance.new("AlignOrientation")
	orient.Name = "AlignOrientation"
	orient.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orient.Attachment0 = mover
	orient.MaxTorque = 1e6
	orient.Responsiveness = 12
	orient.CFrame = cf.Rotation
	orient.Parent = root

	builder(model, root, def)

	local A = Keys.Attributes
	model:SetAttribute(A.AnomalyId, def.Id)
	model:SetAttribute(A.AnomalyUid, uid)
	model:SetAttribute(A.AnomalyState, "Idle")
	model:SetAttribute(A.CapturingUserId, 0)
	model:SetAttribute(A.PulseCount, 0)
	model:AddTag(Keys.Tags.Anomaly)
	return model
end

return AnomalyModels
