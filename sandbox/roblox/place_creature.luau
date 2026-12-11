-- Phase 8A sandbox: move the test creature into the open and give it a soft glow.
assert(game.PlaceId == 0, "Sandbox script: refuse to run in a published place")
local model = workspace.Phase8Demo.TidewickTest
local cf, size = model:GetBoundingBox()
model:PivotTo(model:GetPivot() + (Vector3.new(-4, 1 + size.Y / 2, 27) - cf.Position))
local sac = model.TW_Sac
local light = sac:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
light.Color = Color3.fromRGB(255, 150, 50)
light.Range = 22
light.Brightness = 2.2
light.Shadows = true
light.Parent = sac
local _, s2 = model:GetBoundingBox()
return `creature at {model:GetPivot().Position}, size {s2}, parts {#model:GetChildren()}`
