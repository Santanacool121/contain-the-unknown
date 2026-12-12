-- Night in Blackwood: cold moon through cloud, pale moonlit mist so trees read as dark shapes
-- against it, warm man-made light only where people were.
local Lighting = game:GetService("Lighting")
for _, child in Lighting:GetChildren() do
	if child:IsA("PostEffect") or child:IsA("Atmosphere") or child:IsA("Sky") then
		child:Destroy()
	end
end
local notes = {}
for _, try in {
	function() Lighting.Technology = Enum.Technology.Future end,
	function() Lighting.LightingStyle = Enum.LightingStyle.Realistic end,
	function() Lighting.PrioritizeLightingQuality = true end,
} do
	local ok, err = pcall(try)
	table.insert(notes, if ok then "ok" else tostring(err):sub(1, 40))
end
Lighting.ClockTime = 23.4
Lighting.GeographicLatitude = 22
Lighting.Brightness = 3.2
Lighting.Ambient = Color3.fromRGB(76, 90, 100)
Lighting.OutdoorAmbient = Color3.fromRGB(132, 152, 168)
Lighting.ColorShift_Top = Color3.fromRGB(70, 90, 110)
Lighting.ColorShift_Bottom = Color3.fromRGB(10, 14, 18)
Lighting.EnvironmentDiffuseScale = 0.25
Lighting.EnvironmentSpecularScale = 0.4
Lighting.ShadowSoftness = 0.35
Lighting.ExposureCompensation = 1.5
Lighting.GlobalShadows = true

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in props do
		inst[key] = value
	end
	inst.Parent = parent or Lighting
	return inst
end
make("Atmosphere", { Density = 0.33, Offset = 0, Color = Color3.fromRGB(106, 124, 134), Decay = Color3.fromRGB(44, 56, 64), Glare = 0, Haze = 2.0 })
make("Sky", { StarCount = 1800, MoonAngularSize = 9, SunAngularSize = 0, CelestialBodiesShown = true })
make("ColorCorrectionEffect", { Contrast = 0.14, Saturation = -0.16, Brightness = 0.02, TintColor = Color3.fromRGB(214, 232, 238) })
make("BloomEffect", { Intensity = 0.75, Size = 30, Threshold = 1.05 })
make("DepthOfFieldEffect", { FarIntensity = 0.22, FocusDistance = 30, InFocusRadius = 70, NearIntensity = 0 })
local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
if clouds then
	clouds:Destroy()
end
make("Clouds", { Cover = 0.66, Density = 0.55, Color = Color3.fromRGB(60, 74, 86) }, workspace.Terrain)
workspace.CurrentCamera.FieldOfView = 70
return "lighting set; " .. table.concat(notes, " | ") .. "; style " .. tostring(Lighting.LightingStyle)
