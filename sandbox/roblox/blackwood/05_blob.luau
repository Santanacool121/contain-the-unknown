-- The Blob at the pond shore, east of the breached fence, with the resin trail it left.
-- Pose comes from the Blackwood folder's "BlobPose" attribute: rest, rear, surge or wrench.
local pose = root():GetAttribute("BlobPose") or "rest"
local folder = section("Blob")
local RGB = Color3.fromRGB
local SPOT = Vector3.new(64, 0, -21)
local at = CFrame.new(SPOT.X, height(SPOT.X, SPOT.Z) - 0.15, SPOT.Z) * CFrame.Angles(0, math.rad(205), 0)

-- clear the spot
local forest = root():FindFirstChild("Forest")
if forest then
	for _, item in forest:GetChildren() do
		local d = (item:GetPivot().Position - at.Position) * Vector3.new(1, 0, 1)
		if d.Magnitude < (if item.Name == "Fern" then 13 else 15) then
			item:Destroy()
		end
	end
end

local model = Instance.new("Model")
model.Name = "PitchBlob_" .. pose
local body = stamp("Blob_LOD0_" .. pose, at, 1, model)
body.Name = "Body"
body.Material = Enum.Material.SmoothPlastic
body.Transparency = 0.3
body.Reflectance = 0.3
body.Color = RGB(160, 118, 86)
body.CastShadow = false
local strands = stamp("Blob_Strands_" .. pose, at, 1, model)
strands.Name = "Strands"
strands.Material = Enum.Material.SmoothPlastic
strands.Transparency = 0.15
strands.Color = RGB(150, 112, 84)
strands.Reflectance = 0.15
strands.CastShadow = false
local core = stamp("Blob_Core_" .. pose, at, 1, model)
core.Name = "Core"
core.Material = Enum.Material.Neon
core.Color = RGB(255, 240, 230)
core.CastShadow = false
local glow = Instance.new("PointLight")
glow.Color = RGB(255, 120, 40)
glow.Brightness = 2.4
glow.Range = 20
glow.Shadows = true
glow.Parent = core
-- skin: a faint dark second surface just inside, so the body keeps depth where the glass thins out
local inner = stamp("Blob_LOD1_rest", at * CFrame.new(0, -0.1, 0), 0.9, model)
inner.Name = "Depth"
inner.Material = Enum.Material.SmoothPlastic
inner.Transparency = 1
inner.Color = RGB(34, 16, 8)
inner.CastShadow = true
model.Parent = folder

-- resin trail from the tank, through the breach, to the shore
local rng = Random.new(3)
local from = Vector3.new(33, 0, -6)
local n = 15
for i = 0, n do
	local t = i / n
	local p = from:Lerp(SPOT, t) + Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2.5, 2.5) + math.sin(t * 6) * 3)
	local r = rng:NextNumber(0.7, 1.9) * (0.6 + t * 0.7)
	local puddle = Instance.new("Part")
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Anchored = true
	puddle.CanCollide = false
	puddle.Size = Vector3.new(0.12, r * 2, r * 2 * rng:NextNumber(0.6, 1))
	local y = math.max(height(p.X, p.Z), if p.X < 46 then PAD_H + 0.36 else 0)
	puddle.CFrame = CFrame.new(p.X, y + 0.06, p.Z) * CFrame.Angles(0, rng:NextNumber(0, 6), math.pi / 2)
	puddle.Material = Enum.Material.SmoothPlastic
	puddle.Color = RGB(34, 15, 5)
	puddle.Transparency = 0
	puddle.Reflectance = 0.4
	puddle.CastShadow = false
	puddle.Parent = folder
end
local t = 0
for _, d in model:GetChildren() do
	if d.Name ~= "Depth" or d.Transparency < 1 then
		t += d:GetAttribute("Triangles")
	end
end
return `Blob placed in pose {pose} at {at.Position}; {t} triangles drawn`
