--!strict
-- Cosmetic, client-only effects. Nothing here affects the server or game state.
--   * capture beams from a capturing player's scanner to the anomaly (everyone sees them)
--   * the Void's disruption pulse ring and a flash when an anomaly is captured
--   * flickering outpost lights (tag FlickerLight)
--   * zone atmosphere: thicker, colder fog, moonlit ambient light and a light
--     drizzle inside an exploration zone, and an entering/leaving message
--   * Colossus slams (Phase 7B): a glowing ring on the ground for the whole wind-up
--     (filling up as the slam gets closer) and a warning if you stand in it; then a
--     shockwave, a shove away from the centre if you were still inside (your own
--     character only) and a short camera shake (skipped with Reduce Motion)
--   * Phase 7C: the same wind-up/strike telegraph for the Eclipse's flare and the
--     Unknown's three attacks, with the attack's own name and colour; the Unknown's
--     "Fold" draws straight bands instead of a ring (Shared/Anomalies/AttackShapes)
--   * Eclipse blackouts: its corona dims first (with a warning if you are close),
--     then every light within the radius goes out locally and the view darkens
--     for the blackout (no flashing; the server knocks scanners out on its own)
--   * zone lights (Phase 7B): the lights of a zone you are not in are switched off
--     locally (the mines are enclosed, so nothing visible changes; fewer lights to
--     render in the hub on phones)
-- Effects are single short-lived parts or Beams, so they stay cheap on mobile.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defs = require(Shared.Anomalies.AnomalyDefinitions)
local AttackShapes = require(Shared.Anomalies.AttackShapes)
local Keys = require(Shared.Keys)
local ZoneInfo = require(Shared.ZoneInfo)
local Hud = require(script.Parent.Parent.Ui.Hud)
local Theme = require(script.Parent.Parent.Ui.Theme)

local A = Keys.Attributes

local AnomalyEffectsController = {}

local beams: { [Model]: Beam } = {}
local effects: Folder

local function scannerOrigin(userId: number): Attachment?
	local capturer = Players:GetPlayerByUserId(userId)
	local character = capturer and capturer.Character
	if character == nil then
		return nil
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:HasTag(Keys.Tags.ContainmentScanner) then
			local emitter = child:FindFirstChild("Emitter")
			local origin = emitter and emitter:FindFirstChild("BeamOrigin")
			if origin and origin:IsA("Attachment") then
				return origin
			end
		end
	end
	return nil
end

local function updateBeam(model: Model)
	local old = beams[model]
	if old then
		local a1 = old.Attachment1
		old:Destroy()
		if a1 then
			a1:Destroy()
		end
		beams[model] = nil
	end
	local userId = model:GetAttribute(A.CapturingUserId)
	local root = model.PrimaryPart
	if typeof(userId) ~= "number" or userId == 0 or root == nil then
		return
	end
	local origin = scannerOrigin(userId)
	if origin == nil then
		return
	end
	local endpoint = Instance.new("Attachment")
	endpoint.Name = "CaptureBeamEnd"
	endpoint.Parent = root
	local beam = Instance.new("Beam")
	beam.Attachment0 = origin
	beam.Attachment1 = endpoint
	beam.Color = ColorSequence.new(Hud.Colors.Beam)
	beam.LightEmission = 1
	beam.Width0 = 0.25
	beam.Width1 = 1.2
	beam.FaceCamera = true
	beam.Segments = 8
	beam.CurveSize0 = 1.5
	beam.CurveSize1 = -1.5
	beam.Transparency = NumberSequence.new(0.15, 0.45)
	beam.Parent = root
	beams[model] = beam
end

local function burst(position: Vector3, color: Color3, fromSize: number, toSize: number, time: number)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.45
	part.Size = Vector3.new(fromSize, fromSize, fromSize)
	part.CFrame = CFrame.new(position)
	part.Parent = effects
	local tween = TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(toSize, toSize, toSize),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		part:Destroy()
	end)
	tween:Play()
end

-- A flat disc lying on the ground (cylinders run along X, so turn it up).
local function disc(center: Vector3, diameter: number, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(0.12, diameter, diameter)
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2)
	part.Parent = effects
	return part
end

local SLAM_COLOR = Color3.fromRGB(255, 120, 40)

-- Phase 7C attacks: colour and the warnings shown to a player standing in them.
local ATTACKS: { [string]: { Color: Color3, Warn: string, Hit: string } } = {
	[""] = { Color = SLAM_COLOR, Warn = "GROUND SLAM - GET OUT OF THE RING", Hit = "HIT BY THE SLAM" },
	Flare = {
		Color = Color3.fromRGB(255, 196, 90),
		Warn = "CORONA SWELLING - GET OUT OF THE RING",
		Hit = "CAUGHT IN THE FLARE",
	},
	Rift = { Color = Color3.fromRGB(255, 70, 110), Warn = "RIFT OPENING UNDER YOU - MOVE", Hit = "CAUGHT IN THE RIFT" },
	Fold = {
		Color = Color3.fromRGB(255, 70, 110),
		Warn = "SPACE FOLDING - STEP OUT OF THE BAND",
		Hit = "CAUGHT IN THE FOLD",
	},
	Collapse = {
		Color = Color3.fromRGB(200, 60, 255),
		Warn = "SPACE COLLAPSING - GET AWAY FROM IT",
		Hit = "CAUGHT IN THE COLLAPSE",
	},
}

local function attackOf(model: Model): (AttackShapes.Attack?, { Color: Color3, Warn: string, Hit: string })
	local center = model:GetAttribute(A.SlamCenter)
	local radius = model:GetAttribute(A.SlamRadius)
	local kind = model:GetAttribute(A.AttackKind)
	local style = ATTACKS[if typeof(kind) == "string" then kind else ""] or ATTACKS[""]
	if typeof(center) ~= "Vector3" then
		return nil, style
	end
	local lanes = AttackShapes.decodeAngles(model:GetAttribute(A.AttackLanes))
	if #lanes > 0 then
		return {
			Shape = "Lanes",
			Center = center,
			Angles = lanes,
			Width = model:GetAttribute(A.AttackLaneWidth) or 6,
			Length = model:GetAttribute(A.AttackLaneLength) or 30,
		},
			style
	end
	if typeof(radius) ~= "number" then
		return nil, style
	end
	return { Shape = "Circle", Center = center, Radius = radius }, style
end

-- A flat band on the ground from `from` along `dir` (unit, horizontal).
local function band(
	from: Vector3,
	dir: Vector3,
	width: number,
	length: number,
	color: Color3,
	transparency: number
): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(width, 0.12, length + width / 2)
	local mid = from + dir * (length - width / 2) / 2
	part.CFrame = CFrame.lookAt(mid, mid + dir)
	part.Parent = effects
	return part
end

local function localRoot(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Ground level under a point: the floor the anomaly stands on.
local function groundAt(model: Model, center: Vector3): Vector3
	local root = model.PrimaryPart
	local id = model:GetAttribute(A.AnomalyId)
	local def = typeof(id) == "string" and Defs.get(id) or nil
	local y = if root and def then root.Position.Y - def.Model.HoverHeight else 0
	return Vector3.new(center.X, y + 0.15, center.Z)
end

local function slamWarning(model: Model)
	local attack, style = attackOf(model)
	local windup = model:GetAttribute(A.SlamWindup)
	if attack == nil or typeof(windup) ~= "number" then
		return
	end
	local ground = groundAt(model, attack.Center)
	local root = localRoot()
	local inside = root ~= nil
		and AttackShapes.contains({
			Shape = attack.Shape,
			Center = ground,
			Radius = (attack.Radius or 0) + 2,
			Angles = attack.Angles,
			Width = (attack.Width or 0) + 2,
			Length = attack.Length,
		}, (root :: BasePart).Position)
	if attack.Shape == "Lanes" then
		-- Bands: an outline at once, then the band fills in over the wind-up.
		local parts = {}
		for _, angle in attack.Angles or {} do
			local dir = AttackShapes.laneDirection(angle)
			table.insert(parts, band(ground, dir, attack.Width or 6, attack.Length or 30, style.Color, 0.6))
			local fill = band(ground + Vector3.new(0, 0.02, 0), dir, 0.6, attack.Length or 30, style.Color, 0.3)
			TweenService:Create(fill, TweenInfo.new(windup, Enum.EasingStyle.Linear), {
				Size = Vector3.new(attack.Width or 6, 0.12, fill.Size.Z),
			}):Play()
			table.insert(parts, fill)
		end
		task.delay(windup + 0.15, function()
			for _, p in parts do
				p:Destroy()
			end
		end)
		if inside then
			Hud.toast(style.Warn, Hud.Colors.Bad, windup)
		end
		return
	end
	local radius = attack.Radius or 12
	local edge = disc(ground, radius * 2, style.Color, 0.55)
	local fill = disc(ground + Vector3.new(0, 0.02, 0), 1, style.Color, 0.35)
	TweenService
		:Create(
			fill,
			TweenInfo.new(windup, Enum.EasingStyle.Linear),
			{ Size = Vector3.new(0.12, radius * 2, radius * 2) }
		)
		:Play()
	task.delay(windup + 0.15, function()
		edge:Destroy()
		fill:Destroy()
	end)
	if inside then
		Hud.toast(style.Warn, Hud.Colors.Bad, windup)
	end
end

local function shake(strength: number)
	if Theme.Settings.ReduceMotion then
		return
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return
	end
	task.spawn(function()
		local stop = os.clock() + 0.45
		while os.clock() < stop and humanoid.Parent do
			local s = strength * (stop - os.clock()) / 0.45
			humanoid.CameraOffset = Vector3.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
			task.wait()
		end
		humanoid.CameraOffset = Vector3.zero
	end)
end

local function slamImpact(model: Model)
	local attack, style = attackOf(model)
	if attack == nil then
		return
	end
	local ground = groundAt(model, attack.Center)
	if attack.Shape == "Lanes" then
		for _, angle in attack.Angles or {} do
			local flash = band(
				ground,
				AttackShapes.laneDirection(angle),
				attack.Width or 6,
				attack.Length or 30,
				style.Color,
				0.1
			)
			TweenService:Create(flash, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			task.delay(0.55, function()
				flash:Destroy()
			end)
		end
		local root = localRoot()
		if
			root
			and AttackShapes.contains({
				Shape = "Lanes",
				Center = ground,
				Angles = attack.Angles,
				Width = attack.Width,
				Length = attack.Length,
			}, root.Position)
		then
			root:ApplyImpulse(Vector3.new(0, 45, 0) * root.AssemblyMass)
			Hud.toast(style.Hit, Hud.Colors.Bad, 2)
			shake(0.9)
		end
		return
	end
	local radius = attack.Radius or 12
	local wave = disc(ground, 2, style.Color, 0.2)
	local tween = TweenService:Create(wave, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.12, radius * 2.4, radius * 2.4),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		wave:Destroy()
	end)
	tween:Play()
	burst(ground, Color3.fromRGB(120, 110, 100), 4, 14, 0.8)
	local root = localRoot()
	if root == nil then
		return
	end
	local offset = Vector3.new(root.Position.X - ground.X, 0, root.Position.Z - ground.Z)
	local distance = offset.Magnitude
	if distance <= radius then
		-- Caught in it: a shove away from the centre (own character only; the
		-- server decides any damage and the scanner knock-out on its own).
		local away = if distance > 0.1 then offset.Unit else Vector3.new(1, 0, 0)
		root:ApplyImpulse((away * 55 + Vector3.new(0, 35, 0)) * root.AssemblyMass)
		Hud.toast(style.Hit, Hud.Colors.Bad, 2)
	end
	if distance <= radius * 3 then
		shake(if distance <= radius then 1.2 else 0.5)
	end
end

-- Eclipse blackouts (Phase 7C) ---------------------------------------------

local function corona(model: Model): BasePart?
	local part = model:FindFirstChild("Corona")
	return if part and part:IsA("BasePart") then part else nil
end

local function nearby(model: Model, radius: number): boolean
	local root, me = model.PrimaryPart, localRoot()
	return root ~= nil and me ~= nil and (me.Position - root.Position).Magnitude <= radius
end

local function blackoutWarning(model: Model)
	local radius = model:GetAttribute(A.BlackoutRadius) or 24
	local warn = model:GetAttribute(A.SlamWindup) or 1.2
	local ring = corona(model)
	if ring then
		TweenService:Create(ring, TweenInfo.new(warn), { Transparency = 0.85 }):Play()
	end
	if nearby(model, radius + 10) then
		Hud.toast("THE ECLIPSE IS DRAINING THE LIGHTS - SCANNERS WILL FAIL", Hud.Colors.Hazard, warn + 1)
	end
end

local dimmer: ColorCorrectionEffect? = nil
local dimUntil = 0

local function blackout(model: Model)
	local root = model.PrimaryPart
	if root == nil then
		return
	end
	local center = root.Position
	local radius = model:GetAttribute(A.BlackoutRadius) or 24
	local duration = model:GetAttribute(A.BlackoutDuration) or 6
	-- Lights of the zone (or the facilities, during a breach) within the radius.
	local zone = ZoneInfo.at(center)
	local scope: Instance? = if zone and zone.ModelName then workspace:FindFirstChild(zone.ModelName, true) else nil
	scope = scope or workspace:FindFirstChild("World")
	local out: { Light } = {}
	if scope then
		for _, d in scope:GetDescendants() do
			if d:IsA("Light") and d.Enabled then
				local part = d.Parent
				if part and part:IsA("BasePart") and (part.Position - center).Magnitude <= radius then
					d.Enabled = false
					table.insert(out, d)
				end
			end
		end
	end
	local ring = corona(model)
	local ownLight = ring and ring:FindFirstChildOfClass("PointLight")
	if ownLight then
		ownLight.Enabled = false
	end
	-- Darken the view a little while you are inside it (a steady fade, no flashing).
	if nearby(model, radius) then
		if dimmer == nil then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "EclipseBlackout"
			cc.Parent = Lighting
			dimmer = cc
		end
		local cc = dimmer :: ColorCorrectionEffect
		dimUntil = math.max(dimUntil, os.clock() + duration)
		TweenService:Create(cc, TweenInfo.new(0.6), { Brightness = -0.18, Saturation = -0.5 }):Play()
		Hud.toast("BLACKOUT - SCANNERS DOWN", Hud.Colors.Bad, 3)
	end
	task.delay(duration, function()
		-- Enclosed-zone lights stay off if you have left that zone meanwhile
		-- (setZoneLights turns them back on when you return).
		local me = localRoot()
		local here = if me then ZoneInfo.at(me.Position) else nil
		local restore = zone == nil or not zone.Enclosed or (here ~= nil and here.Name == zone.Name)
		for _, light in out do
			if light.Parent and restore then
				light.Enabled = true
			end
		end
		if ownLight and ownLight.Parent then
			ownLight.Enabled = true
		end
		if ring and ring.Parent then
			TweenService:Create(ring, TweenInfo.new(0.8), { Transparency = 0.15 }):Play()
		end
		if dimmer and os.clock() >= dimUntil - 0.05 then
			TweenService:Create(dimmer, TweenInfo.new(1), { Brightness = 0, Saturation = 0 }):Play()
		end
	end)
end

local function track(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local model = instance
	model:GetAttributeChangedSignal(A.SlamWarn):Connect(function()
		slamWarning(model)
	end)
	model:GetAttributeChangedSignal(A.SlamCount):Connect(function()
		slamImpact(model)
	end)
	model:GetAttributeChangedSignal(A.CapturingUserId):Connect(function()
		updateBeam(model)
	end)
	model:GetAttributeChangedSignal(A.BlackoutWarn):Connect(function()
		blackoutWarning(model)
	end)
	model:GetAttributeChangedSignal(A.BlackoutCount):Connect(function()
		blackout(model)
	end)
	model:GetAttributeChangedSignal(A.PulseCount):Connect(function()
		local root = model.PrimaryPart
		local id = model:GetAttribute(A.AnomalyId)
		local def = typeof(id) == "string" and Defs.get(id) or nil
		if root then
			-- The ring matches the anomaly (purple Void, red Shard splinters).
			local color = if def then def.Model.Color else Color3.fromRGB(150, 70, 255)
			local radius = if def and def.Tuning.PulseRadius then def.Tuning.PulseRadius * 2 else 52
			burst(root.Position, color, 3, radius, 0.7)
		end
	end)
	-- Echo (Phase 7B): an exposed false signal collapses; the Echo's voice ripples.
	model:GetAttributeChangedSignal(A.FalseSignal):Connect(function()
		local root = model.PrimaryPart
		if root and model:GetAttribute(A.FalseSignal) then
			burst(root.Position, Color3.fromRGB(120, 200, 255), 6, 1, 0.9)
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d ~= root then
					TweenService:Create(d, TweenInfo.new(0.9), { Transparency = 1 }):Play()
				end
			end
			local camera = workspace.CurrentCamera
			if camera and (camera.CFrame.Position - root.Position).Magnitude < 80 then
				Hud.toast("FALSE SIGNAL - it was never there. The real Echo is elsewhere.", Hud.Colors.Hazard, 4)
			end
		end
	end)
	model:GetAttributeChangedSignal(A.EchoCall):Connect(function()
		local root = model.PrimaryPart
		if root then
			burst(root.Position, Color3.fromRGB(120, 200, 255), 2, 18, 1.2)
		end
	end)
	model:GetAttributeChangedSignal(A.AnomalyState):Connect(function()
		local root = model.PrimaryPart
		if model:GetAttribute(A.AnomalyState) == "Captured" and root then
			burst(root.Position, Hud.Colors.Beam, 2, 12, 0.5)
		end
	end)
	if model:GetAttribute(A.CapturingUserId) ~= 0 then
		updateBeam(model)
	end
end

local function untrack(instance: Instance)
	if instance:IsA("Model") then
		local beam = beams[instance]
		if beam then
			beam:Destroy()
			beams[instance] = nil
		end
	end
end

-- Flickering lights: each toggles at random intervals between dim and its normal brightness.
local flickers: { [Light]: { Base: number, NextAt: number } } = {}

local function trackFlicker(instance: Instance)
	local light = instance:FindFirstChildWhichIsA("Light")
	if light then
		flickers[light] = { Base = light.Brightness, NextAt = 0 }
	else
		local connection: RBXScriptConnection
		connection = instance.ChildAdded:Connect(function(child)
			if child:IsA("Light") then
				connection:Disconnect()
				trackFlicker(instance)
			end
		end)
	end
end

local function stepFlicker(now: number)
	for light, state in flickers do
		if light.Parent == nil then
			flickers[light] = nil
		elseif now >= state.NextAt then
			local on = math.random() > 0.3
			light.Brightness = if on then state.Base * (0.7 + math.random() * 0.3) else state.Base * 0.08
			state.NextAt = now + (if on then 0.1 + math.random() * 1.2 else 0.04 + math.random() * 0.15)
		end
	end
end

-- Zone atmosphere: blend the server's hub settings toward the zone's while inside.
local hubAtmosphere: { [string]: any }? = nil
local hubColor: { [string]: any }? = nil
local hubLighting: { [string]: any }? = nil
local currentZone: ZoneInfo.Zone? = nil

-- Drizzle: one invisible emitter part kept above the camera while in a zone.
-- Streaks are stretched, velocity-aligned particles (built-in texture only).
local rainPart: Part? = nil
local rainEmitter: ParticleEmitter? = nil

local function ensureRain(): ParticleEmitter
	if rainEmitter then
		return rainEmitter
	end
	local part = Instance.new("Part")
	part.Name = "Rain"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(110, 1, 110)
	part.Parent = effects
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Speed = NumberRange.new(55, 65)
	emitter.Lifetime = NumberRange.new(0.9, 1.2)
	emitter.SpreadAngle = Vector2.new(4, 4)
	emitter.Size = NumberSequence.new(0.16)
	-- With VelocityParallel the stretch axis is the particle's X, so squash is
	-- negative to make vertical streaks.
	emitter.Squash = NumberSequence.new(-3)
	emitter.Color = ColorSequence.new(Color3.fromRGB(190, 215, 230))
	emitter.Transparency = NumberSequence.new(0.4)
	emitter.LightEmission = 0.5
	emitter.LightInfluence = 0.2
	emitter.Enabled = false
	emitter.Parent = part
	rainPart, rainEmitter = part, emitter
	return emitter
end

local function setRain(zone: ZoneInfo.Zone?)
	local rain = zone and zone.Rain
	if rain then
		local emitter = ensureRain()
		-- Lighter rain on low graphics settings (mobile).
		local quality = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
		local scale = if quality > 0 and quality <= 3 then 0.45 else 1
		emitter.Rate = rain.Rate * scale
		emitter.Enabled = true
	elseif rainEmitter then
		rainEmitter.Enabled = false
	end
end

local function stepRain()
	local part = rainPart
	if part and rainEmitter and rainEmitter.Enabled then
		local camera = workspace.CurrentCamera
		if camera then
			local p = camera.CFrame.Position
			part.CFrame = CFrame.new(p.X, p.Y + 38, p.Z)
		end
	end
end

local function capture(instance: Instance?, props: { [string]: any }): { [string]: any }?
	if instance == nil then
		return nil
	end
	local saved = {}
	for key in props do
		saved[key] = (instance :: any)[key]
	end
	return saved
end

-- Lights of enclosed zones (tag-free: every Light under the zone's model) are
-- switched off locally while you are elsewhere and back on when you arrive.
local function setZoneLights(zone: ZoneInfo.Zone?)
	for _, info in ZoneInfo.Zones do
		if not info.Enclosed then
			continue
		end
		local model = workspace:FindFirstChild(info.ModelName or "", true)
		if model == nil then
			continue
		end
		local on = zone ~= nil and zone.Name == info.Name
		for _, d in model:GetDescendants() do
			if d:IsA("Light") and d.Enabled ~= on then
				d.Enabled = on
			end
		end
	end
end

local function applyZone(zone: ZoneInfo.Zone?)
	setZoneLights(zone)
	local atmosphere = Lighting:FindFirstChild("CTU_Atmosphere")
	local color = Lighting:FindFirstChild("CTU_ColorCorrection")
	if zone and atmosphere and hubAtmosphere == nil then
		hubAtmosphere = capture(atmosphere, zone.Atmosphere)
		hubColor = capture(color, zone.ColorCorrection)
		hubLighting = capture(Lighting, zone.Lighting)
	end
	setRain(zone)
	local info = TweenInfo.new(2.5, Enum.EasingStyle.Sine)
	if zone then
		if atmosphere then
			TweenService:Create(atmosphere, info, zone.Atmosphere):Play()
		end
		if color then
			TweenService:Create(color, info, zone.ColorCorrection):Play()
		end
		TweenService:Create(Lighting, info, zone.Lighting):Play()
		Hud.toast("ENTERING " .. zone.DisplayName, Hud.Colors.Hazard, 4)
	else
		if atmosphere and hubAtmosphere then
			TweenService:Create(atmosphere, info, hubAtmosphere):Play()
		end
		if color and hubColor then
			TweenService:Create(color, info, hubColor):Play()
		end
		if hubLighting then
			TweenService:Create(Lighting, info, hubLighting):Play()
		end
		Hud.toast("LEAVING EXCLUSION ZONE", Hud.Colors.Dim, 3)
	end
end

function AnomalyEffectsController:Start()
	effects = Instance.new("Folder")
	effects.Name = "CTU_ClientEffects"
	effects.Parent = workspace

	local tag = Keys.Tags.Anomaly
	for _, instance in CollectionService:GetTagged(tag) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(track)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(untrack)

	for _, instance in CollectionService:GetTagged(Keys.Tags.FlickerLight) do
		trackFlicker(instance)
	end
	CollectionService:GetInstanceAddedSignal(Keys.Tags.FlickerLight):Connect(trackFlicker)

	RunService.Heartbeat:Connect(function()
		stepFlicker(os.clock())
		stepRain()
	end)

	task.spawn(function()
		local player = Players.LocalPlayer
		task.wait(2) -- the world replicates first
		setZoneLights(nil)
		while true do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local zone = ZoneInfo.at(root.Position)
				if zone ~= currentZone then
					currentZone = zone
					applyZone(zone)
				end
			end
			task.wait(0.5)
		end
	end)
end

return AnomalyEffectsController
