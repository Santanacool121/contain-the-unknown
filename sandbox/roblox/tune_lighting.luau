-- Phase 8A sandbox: second lighting pass (readable darkness, visible light pools).
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")
local Lighting = game:GetService("Lighting")
local demo = workspace.Phase8Demo

Lighting.Brightness = 2.4
Lighting.Ambient = Color3.fromRGB(34, 46, 54)
Lighting.OutdoorAmbient = Color3.fromRGB(46, 62, 72)
Lighting.ExposureCompensation = 0.7
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
atmosphere.Density = 0.36
atmosphere.Haze = 1.8
atmosphere.Color = Color3.fromRGB(104, 136, 142)

local spot = demo.FieldLamp.Head:FindFirstChildOfClass("SpotLight")
spot.Range = 60
spot.Brightness = 9
spot.Angle = 85
local glow = demo.ResearchBeacon.Orb:FindFirstChildOfClass("PointLight")
glow.Range = 48
glow.Brightness = 5

-- Material pass: wet bark on the trees, glossy black rock by the pool.
local changed = 0
for _, d in demo.Trees:GetDescendants() do
	if d:IsA("BasePart") then
		d.Material = Enum.Material.Slate
		d.Color = Color3.fromRGB(38, 34, 32)
		changed += 1
	end
end
for _, d in demo:GetChildren() do
	if d.Name == "Rock" then
		d.Material = Enum.Material.Basalt
		d.Reflectance = 0.08
		changed += 1
	end
end
return `lighting tuned; {changed} parts re-materialled; technology {tostring(Lighting.LightingStyle)}`
