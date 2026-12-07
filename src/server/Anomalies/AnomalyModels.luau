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
-- Mobile: few parts (5-17 per model), one light each, shadows off, one small
-- particle emitter (Void only).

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
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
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
	visual(model, root, {
		Name = "CameraHead",
		Size = Vector3.new(1.3, 1.1, 1.6),
		Offset = headCf,
		Color = dark,
		Material = M.Metal,
	})
	visual(model, root, {
		Name = "Lens",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.45, 0.95, 0.95),
		Offset = headCf * CFrame.new(0, 0, -0.95) * FORWARD,
		Color = rgb(10, 10, 12),
		Material = M.Glass,
		Reflectance = 0.4,
	})
	local iris = visual(model, root, {
		Name = "Iris",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.32, 0.32, 0.32),
		Offset = headCf * CFrame.new(0, 0, -1.2),
		Color = rgb(255, 30, 20),
		Material = M.Neon,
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
	})
	visual(model, root, {
		Name = "Halo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.1, 8.5, 8.5),
		Offset = CFrame.Angles(0.35, 0, math.pi / 2 + 0.25),
		Color = violet,
		Material = M.Neon,
		Transparency = 0.7,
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
