--!strict
-- Light fixtures: industrial ceiling strips, red emergency beacons, street lamps.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)

local Lights = {}

export type CeilingOptions = {
	Cold: boolean?,
	Shadows: boolean?, -- default false: one shadow-casting fixture per room is enough
	Brightness: number?,
	Range: number?,
}

-- Strip light hanging under a ceiling. cf: centre of the fixture, X along the strip.
function Lights.ceiling(parent: Instance, cf: CFrame, length: number, options: CeilingOptions?)
	local opts: CeilingOptions = options or {}
	Parts.block({
		Name = "LightHousing",
		Size = Vector3.new(length, 0.4, 1.4),
		CFrame = cf * CFrame.new(0, 0.2, 0),
		Style = Theme.Styles.MetalDark,
		Parent = parent,
		CanCollide = false,
	})
	local strip = Parts.block({
		Name = "LightStrip",
		Size = Vector3.new(length - 0.4, 0.15, 0.7),
		CFrame = cf * CFrame.new(0, -0.07, 0),
		Style = if opts.Cold then Theme.Styles.LightCold else Theme.Styles.LightWarm,
		Parent = parent,
		CanCollide = false,
		CastShadow = false,
	})
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 120
	light.Range = opts.Range or 20
	light.Brightness = opts.Brightness or 1.4
	light.Color = if opts.Cold then Theme.LightColors.Cold else Theme.LightColors.Warm
	light.Shadows = opts.Shadows == true
	light.Parent = strip
end

-- Red emergency beacon mounted on a wall. cf: beacon centre; -Z points out of the wall.
function Lights.emergency(parent: Instance, cf: CFrame)
	Parts.block({
		Name = "BeaconMount",
		Size = Vector3.new(1.2, 1.2, 0.4),
		CFrame = cf * CFrame.new(0, 0, 0.3),
		Style = Theme.Styles.MetalDark,
		Parent = parent,
		CanCollide = false,
	})
	local beacon = Parts.block({
		Name = "EmergencyLight",
		Size = Vector3.new(0.8, 0.8, 0.6),
		CFrame = cf,
		Style = Theme.Styles.Emergency,
		Parent = parent,
		CanCollide = false,
		CastShadow = false,
	})
	local light = Instance.new("PointLight")
	light.Color = Theme.LightColors.Emergency
	light.Range = 14
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = beacon
	beacon:AddTag(Keys.Tags.EmergencyLight)
end

-- Street lamp. cf: base of the pole on the ground; the arm reaches toward -Z.
function Lights.streetLamp(parent: Instance, cf: CFrame, height: number?, castShadows: boolean?)
	local h = height or 16
	local model = Parts.model("StreetLamp", parent)
	Parts.block({
		Name = "Pole",
		Size = Vector3.new(0.8, h, 0.8),
		CFrame = cf * CFrame.new(0, h / 2, 0),
		Style = Theme.Styles.MetalDark,
		Parent = model,
	})
	Parts.block({
		Name = "Arm",
		Size = Vector3.new(0.5, 0.5, 4),
		CFrame = cf * CFrame.new(0, h - 0.25, -2),
		Style = Theme.Styles.MetalDark,
		Parent = model,
		CanCollide = false,
	})
	Parts.block({
		Name = "Head",
		Size = Vector3.new(1.6, 0.6, 2.4),
		CFrame = cf * CFrame.new(0, h - 0.3, -4.4),
		Style = Theme.Styles.MetalPanel,
		Parent = model,
		CanCollide = false,
	})
	local bulb = Parts.block({
		Name = "Bulb",
		Size = Vector3.new(1.2, 0.15, 2),
		CFrame = cf * CFrame.new(0, h - 0.65, -4.4),
		Style = Theme.Styles.LightWarm,
		Parent = model,
		CanCollide = false,
		CastShadow = false,
	})
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 100
	light.Range = 40
	light.Brightness = 2.2
	light.Color = Theme.LightColors.Warm
	light.Shadows = castShadows ~= false
	light.Parent = bulb
	return model
end

return Lights
