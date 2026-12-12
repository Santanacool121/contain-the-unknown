-- The Pitch Blob at the pond shore: skinned, textured and animated, plus the resin trail it left.
-- Needs tools/blob_to_studio.py to have built ReplicatedStorage.Phase8Kit.PitchBlob_LOD0..2 and BlobAnims.
-- After running, drive it from other scripts through _G.ctuBlob:
--   .play(name)           Idle, Crawl, Flee or Capture, running live
--   .poseAt(name, t)      stop and hold one moment of an animation (for stills)
--   .place(cframe)        move it; .lod(n) forces a detail level, .lod(nil) goes back to distance
local folder = section("Blob")
local RGB = Color3.fromRGB
local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local SPOT = Vector3.new(64, 0, -21)
local home = CFrame.new(SPOT.X, height(SPOT.X, SPOT.Z) - 0.15, SPOT.Z) * CFrame.Angles(0, math.rad(205), 0)

clearForest(home.Position, 14)

-- ------------------------------------------------------------------ the creature
if _G.ctuBlob and _G.ctuBlob.conn then
	_G.ctuBlob.conn:Disconnect()
end
local A = require(Kit.BlobAnims:Clone())
local rest, restInv = {}, {}
for i, head in A.heads do
	rest[i] = CFrame.new(head)
	restInv[i] = rest[i]:Inverse()
end
local clips = {}
for name, anim in A.anims do
	local frames = table.create(#anim.frames)
	for f, row in anim.frames do
		local list = table.create(#A.bones)
		for i = 1, #A.bones do
			local o = (i - 1) * 7
			list[i] = CFrame.new(row[o + 1], row[o + 2], row[o + 3], row[o + 4], row[o + 5], row[o + 6], row[o + 7])
		end
		frames[f] = list
	end
	clips[name] = { frames = frames, glow = anim.glow, length = anim.length, loop = anim.loop, fps = anim.fps }
end
local CORE = table.find(A.bones, "Core")

local model = Instance.new("Model")
model.Name = "PitchBlob"
model.Parent = folder
local levels = {}
for k = 0, 2 do
	local m = Kit["PitchBlob_LOD" .. k]:Clone()
	m.Name = "LOD" .. k
	local bones, tris = {}, 0
	for _, part in m:GetChildren() do
		part.CFrame = home
		tris += part:GetAttribute("Triangles")
		for i, name in A.bones do
			bones[#bones + 1] = { part[name], i }
		end
	end
	levels[k] = { model = m, bones = bones, triangles = tris, core = m.Core }
end
local lamp = Instance.new("Part")
lamp.Name = "CoreLight"
lamp.Size = Vector3.new(0.2, 0.2, 0.2)
lamp.Transparency = 1
lamp.Anchored = true
lamp.CanCollide = false
lamp.CanQuery = false
lamp.Parent = model
local glow = Instance.new("PointLight")
glow.Color = RGB(255, 120, 40)
glow.Range = 22
glow.Shadows = true
glow.Parent = lamp

local S = { anim = "Idle", t = 0, at = home, live = true, forced = nil, level = -1, speed = { Crawl = 1.3, Flee = 7 } }
local HOT, COLD = RGB(255, 236, 224), RGB(70, 22, 8)

local function useLevel(k)
	if k == S.level then
		return
	end
	for j, level in levels do
		level.model.Parent = if j == k then model else nil
	end
	S.level = k
end

local function apply()
	local clip = clips[S.anim]
	local n = #clip.frames
	local f = S.t * clip.fps
	local i0, i1, a
	if clip.loop then
		i0 = math.floor(f) % n
		i1 = (i0 + 1) % n
		a = f - math.floor(f)
	else
		i0 = math.min(math.floor(f), n - 1)
		i1 = math.min(i0 + 1, n - 1)
		a = if i0 == i1 then 0 else f - math.floor(f)
	end
	local f0, f1 = clip.frames[i0 + 1], clip.frames[i1 + 1]
	local level = levels[S.level]
	local posed = table.create(#A.bones)
	for i = 1, #A.bones do
		posed[i] = restInv[i] * f0[i]:Lerp(f1[i], a) * rest[i]
	end
	for _, pair in level.bones do
		pair[1].Transform = posed[pair[2]]
	end
	local g = clip.glow[i0 + 1] + (clip.glow[i1 + 1] - clip.glow[i0 + 1]) * a
	glow.Brightness = 2.2 * g
	level.core.Color = COLD:Lerp(HOT, math.clamp(g, 0, 1))
	lamp.CFrame = S.at * rest[CORE] * posed[CORE]
end

local function place(cf)
	S.at = cf
	for _, level in levels do
		for _, part in level.model:GetChildren() do
			part.CFrame = cf
		end
	end
end

local function pickLevel()
	if S.forced then
		return S.forced
	end
	local low = root():GetAttribute("Detail") == "low"
	local d = (workspace.CurrentCamera.CFrame.Position - S.at.Position).Magnitude
	return if d < (if low then 30 else 55) then 0 elseif d < (if low then 80 else 130) then 1 else 2
end

local function step(dt)
	useLevel(pickLevel())
	if S.live then
		S.t += dt
		local clip = clips[S.anim]
		if not clip.loop and S.t > clip.length then
			S.t = clip.length
		end
		local v = S.speed[S.anim]
		if v then
			local phase = (S.t / clip.length) % 1
			local heave = if S.anim == "Crawl" then 0.35 + 1.3 * math.sin(math.pi * ((phase + 0.72) % 1)) ^ 2 else 1
			local p = S.at.Position + S.at.RightVector * (v * heave * dt)
			place(CFrame.new(p.X, height(p.X, p.Z) - 0.15, p.Z) * S.at.Rotation)
		end
	end
	apply()
end

_G.ctuBlob = {
	conn = RunService.Heartbeat:Connect(step),
	home = home,
	state = S,
	levels = levels,
	play = function(name)
		S.anim, S.t, S.live = name, 0, true
	end,
	poseAt = function(name, t)
		S.anim, S.t, S.live = name, t, false
		step(0)
	end,
	place = place,
	lod = function(k)
		S.forced = k
		step(0)
	end,
}
place(home)
step(0)
game:GetService("Selection"):Set({})

-- ------------------------------------------------------------------ the resin trail
-- Irregular pools that follow the ground, with a raised rim and a dry dark edge, joined by drag smears.
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Exclude
ray.FilterDescendantsInstances = { folder, root():FindFirstChild("Forest") }
local function ground(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -80, 0), ray)
	return if hit then hit.Position.Y else height(x, z)
end

local trail = Instance.new("Folder")
trail.Name = "ResinTrail"
trail.Parent = folder
local function pool(cx, cz, rx, rz, yaw, seed)
	local mesh = AssetService:CreateEditableMesh()
	local SEG, RINGS = 18, { 0.45, 0.82, 1.0 }
	local rim = {}
	for s = 1, SEG do
		local a = (s - 1) / SEG * math.pi * 2
		rim[s] = 0.82 + 0.30 * math.noise(math.cos(a) * 1.3 + seed, math.sin(a) * 1.3, seed * 0.37) + 0.08 * math.sin(a * 3 + seed)
	end
	local cy = ground(cx, cz)
	local function vert(x, z, lift, shade)
		local wx = cx + x * math.cos(yaw) - z * math.sin(yaw)
		local wz = cz + x * math.sin(yaw) + z * math.cos(yaw)
		local v = mesh:AddVertex(Vector3.new(wx - cx, ground(wx, wz) + lift - cy, wz - cz))
		return { v, mesh:AddColor(shade, 1) }
	end
	local wet, mid, dry = Color3.new(0.085, 0.030, 0.008), Color3.new(0.05, 0.02, 0.007), Color3.new(0.018, 0.011, 0.007)
	local centre = vert(0, 0, 0.06, wet)
	local rings = {}
	for r, f in RINGS do
		rings[r] = {}
		for s = 1, SEG do
			local a = (s - 1) / SEG * math.pi * 2
			local k = f * rim[s]
			rings[r][s] = vert(math.cos(a) * rx * k, math.sin(a) * rz * k, ({ 0.055, 0.045, 0.01 })[r], ({ wet, mid, dry })[r])
		end
	end
	local count = 0
	local function tri(a, b, c)
		local face = mesh:AddTriangle(a[1], c[1], b[1])
		mesh:SetFaceColors(face, { a[2], c[2], b[2] })
		count += 1
	end
	for s = 1, SEG do
		local n = s % SEG + 1
		tri(centre, rings[1][s], rings[1][n])
		for r = 1, #RINGS - 1 do
			tri(rings[r][s], rings[r + 1][s], rings[r + 1][n])
			tri(rings[r][s], rings[r + 1][n], rings[r][n])
		end
	end
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box })
	part.Name = "Resin"
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic -- flat wet film; the gloss comes from reflectance
	part.Reflectance = 0.18
	part.Transparency = 0.25 -- lets the ground show through the film
	part.Color = Color3.new(1, 1, 1)
	part.CFrame = CFrame.new(cx, cy, cz)
	part:SetAttribute("Triangles", count)
	part.Parent = trail
	return count
end

local rng = Random.new(3)
local from = Vector3.new(33, 0, -6)
local n, total, last = 11, 0, nil
for i = 0, n do
	local t = i / n
	local p = from:Lerp(SPOT, t) + Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.5, 1.5) + math.sin(t * 6) * 3)
	local r = rng:NextNumber(0.9, 1.9) * (0.7 + t * 0.7)
	total += pool(p.X, p.Z, r * rng:NextNumber(1.0, 1.5), r * rng:NextNumber(0.6, 0.9), rng:NextNumber(0, 6), i * 3.7)
	if last then -- a thin smear dragged between pools
		local mid = (last + p) / 2
		local d = p - last
		total += pool(mid.X, mid.Z, d.Magnitude * 0.55, rng:NextNumber(0.25, 0.5), math.atan2(d.Z, d.X), i * 9.1)
	end
	last = p
end
total += pool(SPOT.X, SPOT.Z, 5.0, 4.0, 0.4, 77) -- the wallow it sits in
root():SetAttribute("ResinTriangles", total)
return `Blob at {home.Position}: LOD0 {levels[0].triangles}, LOD1 {levels[1].triangles}, LOD2 {levels[2].triangles} triangles; resin trail {total} triangles`
