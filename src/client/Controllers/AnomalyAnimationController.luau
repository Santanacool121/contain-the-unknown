--!strict
-- Client-only anomaly animation (Phase 7A). Cosmetic: nothing here reaches the server.
--
-- Anomaly models hang some parts on Motor6Ds named "Joint" (see AnomalyModels).
-- Every frame this sets Motor6D.Transform on models near the camera, so each species
-- moves in its own way without any server or network cost:
--   Blob     neck wobble, nucleus bob, drips swaying
--   Watcher  camera head scanning with sudden twitches, arm sway
--   Void     glow breathing, halo spinning
--   Shade    head tilting, arms drifting, veil rippling (slow, like smoke)
--   Shard    core pulsing, head jaw-snapping, legs stepping
--   Mimic    disguise: almost human, but the head turns too far and the over-long
--            sleeves sway when nothing moves them (the clues); true form: arms flex
--   Echo     resonance ring turning, core beating, head tilting as if listening
--   Colossus heavy stride; before a slam both arms rise overhead for the whole
--            wind-up (the telegraph, kept at full size even with Reduce Motion), then
--            crash down when it lands
--   Eclipse  (Phase 7C) corona and halo turning, motes orbiting; the corona spins up
--            through a flare wind-up and stutters to a stop before a blackout
--   Unknown  (Phase 7C) fragments drifting round a slowly turning frame, with glitch
--            jumps (none with Reduce Motion); everything pulls in during a wind-up
-- Sounds: nearby anomalies make their species' sounds (Shared.Anomalies.AnomalyAudio).
-- Anomalies far away are not animated (cheap on mobile). With Reduce Motion on,
-- movement is smaller and slower and the sudden twitches are skipped.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnomalyAudio = require(Shared.Anomalies.AnomalyAudio)
local Defs = require(Shared.Anomalies.AnomalyDefinitions)
local Keys = require(Shared.Keys)
local Theme = require(script.Parent.Parent.Ui.Theme)

local A = Keys.Attributes

local AnomalyAnimationController = {}

local RANGE = 140 -- studs from the camera
local CONTAINED_NAME = "ContainedAnomaly"

type Joint = { Motor: Motor6D, Name: string, Side: number, Half: number, Phase: number, Index: number }
type Entry = {
	Model: Model,
	Builder: string,
	Key: string,
	Joints: { Joint },
	Seed: number,
	NextIdle: number,
	WindupStart: number?, -- Colossus: wind-up began (os.clock) and lasts WindupLen
	WindupLen: number,
	SlamAt: number?, -- Colossus: the slam landed
	DimStart: number?, -- Eclipse: a blackout warning began
}

local entries: { [Model]: Entry } = {}

local function collect(model: Model): Entry?
	local id = model:GetAttribute(A.AnomalyId)
	local def = typeof(id) == "string" and Defs.get(id) or nil
	if def == nil then
		return nil
	end
	local joints = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Name == "Joint" and d.Part1 then
			local part = d.Part1 :: BasePart
			table.insert(joints, {
				Motor = d,
				Name = part.Name,
				Side = if d.C0.Position.X < -0.05 then -1 elseif d.C0.Position.X > 0.05 then 1 else 0,
				Half = part.Size.Y / 2,
				Phase = #joints * 1.7,
				Index = #joints + 1,
			})
		end
	end
	if #joints == 0 then
		return nil
	end
	return {
		Model = model,
		Builder = def.Model.Builder,
		Key = def.Key,
		Joints = joints,
		Seed = math.random() * 100,
		NextIdle = os.clock() + math.random() * 6,
		WindupStart = nil,
		WindupLen = 1.5,
		SlamAt = nil,
	}
end

local function play(model: Model, sound: AnomalyAudio.Sound?)
	local root = model.PrimaryPart
	if sound == nil or root == nil then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = sound.Id
	s.Volume = sound.Volume
	s.PlaybackSpeed = sound.Pitch[1] + math.random() * (sound.Pitch[2] - sound.Pitch[1])
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = AnomalyAudio.MinDistance
	s.RollOffMaxDistance = sound.MaxDistance or AnomalyAudio.MaxDistance
	s.Parent = root
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
	task.delay(8, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function soundsFor(entry: Entry): AnomalyAudio.Set?
	return AnomalyAudio.Species[entry.Key]
end

local function listen(entry: Entry)
	local model = entry.Model
	model:GetAttributeChangedSignal(A.PulseCount):Connect(function()
		local set = soundsFor(entry)
		play(model, set and set.Pulse)
	end)
	model:GetAttributeChangedSignal(A.EchoCall):Connect(function()
		local set = soundsFor(entry)
		play(model, set and set.Call)
	end)
	model:GetAttributeChangedSignal(A.FalseSignal):Connect(function()
		local set = soundsFor(entry)
		play(model, set and set.Dissolve)
	end)
	model:GetAttributeChangedSignal(A.SlamWarn):Connect(function()
		local set = soundsFor(entry)
		entry.WindupStart = os.clock()
		entry.WindupLen = model:GetAttribute(A.SlamWindup) or 1.5
		entry.SlamAt = nil
		play(model, set and set.Windup)
	end)
	model:GetAttributeChangedSignal(A.SlamCount):Connect(function()
		local set = soundsFor(entry)
		entry.WindupStart = nil
		entry.SlamAt = os.clock()
		play(model, set and set.Slam)
	end)
	model:GetAttributeChangedSignal(A.BlackoutWarn):Connect(function()
		local set = soundsFor(entry)
		entry.DimStart = os.clock()
		play(model, set and set.Blackout)
	end)
	model:GetAttributeChangedSignal(A.Disguised):Connect(function()
		local set = soundsFor(entry)
		if model:GetAttribute(A.Disguised) ~= true then
			play(model, set and set.Reveal)
		end
	end)
end

local function track(instance: Instance)
	if instance:IsA("Model") and entries[instance] == nil then
		-- Parts stream in after the model; retry briefly until the joints exist.
		task.spawn(function()
			for _ = 1, 10 do
				if instance.Parent == nil then
					return
				end
				local entry = collect(instance)
				if entry then
					entries[instance] = entry
					listen(entry)
					return
				end
				task.wait(0.5)
			end
		end)
	end
end

local function untrack(instance: Instance)
	if instance:IsA("Model") then
		entries[instance] = nil
	end
end

-- Rotation about the top of a limb (so arms and legs swing from the shoulder / hip).
local function swing(j: Joint, rotation: CFrame): CFrame
	return CFrame.new(0, j.Half, 0) * rotation * CFrame.new(0, -j.Half, 0)
end

-- A smooth noise-ish value in [-1, 1] that occasionally jumps (twitches).
local function twitch(t: number, seed: number): number
	local step = math.floor(t * 0.7 + seed)
	local r = math.noise(step * 0.37, seed) * 2
	return math.clamp(r, -1, 1)
end

local poses: { [string]: (j: Joint, t: number, e: Entry, k: number, calm: boolean) -> CFrame } = {}

poses.Blob = function(j, t, _e, k)
	if j.Name == "Neck" then
		return CFrame.Angles(math.sin(t * 2.1) * 0.12 * k, 0, math.sin(t * 1.6) * 0.1 * k)
	elseif j.Name == "Nucleus" then
		return CFrame.new(math.sin(t * 0.9) * 0.15 * k, math.sin(t * 1.3 + 1) * 0.25 * k, 0)
	end
	return CFrame.new(0, math.sin(t * 2.4 + j.Phase) * 0.18 * k, 0)
end

poses.Watcher = function(j, t, e, k, calm)
	if j.Name == "CameraHead" then
		local yaw = math.sin(t * 0.45) * 0.5
		if not calm then
			yaw += twitch(t, e.Seed) * 0.35
		end
		return CFrame.Angles(math.sin(t * 0.8) * 0.08 * k, yaw * k, 0)
	end
	return swing(j, CFrame.Angles(math.sin(t * 1.1 + j.Phase) * 0.15 * k, 0, 0))
end

poses.Void = function(j, t, _e, k)
	if j.Name == "Halo" then
		return CFrame.Angles(0, 0, t * 0.9 * k)
	end
	local s = 1 + math.sin(t * 1.7) * 0.06 * k
	return CFrame.new(0, math.sin(t * 1.7) * 0.12 * k * s, 0)
end

poses.Shade = function(j, t, _e, k)
	if j.Name == "Head" then
		return CFrame.Angles(math.sin(t * 0.5) * 0.12 * k, math.sin(t * 0.3) * 0.25 * k, math.sin(t * 0.7) * 0.15 * k)
	elseif j.Name == "Veil" then
		return CFrame.Angles(math.sin(t * 1.4) * 0.12 * k, 0, math.sin(t * 0.9) * 0.06 * k)
	end
	local side = if j.Side == 0 then 1 else j.Side
	return swing(j, CFrame.Angles(math.sin(t * 0.8 + j.Phase) * 0.22 * k, 0, side * math.sin(t * 0.6) * 0.12 * k))
end

poses.Shard = function(j, t, e, k, calm)
	if j.Name == "Core" then
		local beat = math.max(0, math.sin(t * 2.6)) ^ 6
		return CFrame.Angles(0, t * 0.6 * k, 0) * CFrame.new(0, beat * 0.2 * k, 0)
	elseif j.Name == "Head" then
		local snap = if calm then 0 else math.max(0, twitch(t * 1.4, e.Seed)) * 0.18
		return CFrame.Angles(-snap * k + math.sin(t * 0.9) * 0.05 * k, math.sin(t * 0.4) * 0.2 * k, 0)
	end
	-- Legs step in diagonal pairs.
	local pair = if (j.Side > 0) == (j.Index % 2 == 0) then 0 else math.pi
	return swing(j, CFrame.Angles(math.sin(t * 2.2 + pair) * 0.18 * k, 0, 0))
end

poses.Mimic = function(j, t, e, k, calm)
	local disguised = e.Model:GetAttribute(A.Disguised) == true
	if j.Name == "Head" then
		-- Idle head turns like a person's... then keeps going, a little too far.
		local yaw = math.sin(t * 0.35 + e.Seed) * 0.6
		if not calm and math.sin(t * 0.13 + e.Seed) > 0.85 then
			yaw = math.sign(yaw) * 1.9 -- the clue: an unnatural over-rotation
		end
		return CFrame.Angles(0, yaw * k, 0)
	elseif j.Name == "Sleeve" then
		-- Sways with no wind and no walking: a clue for sharp-eyed players.
		return swing(j, CFrame.Angles(math.sin(t * 1.9 + j.Phase) * 0.14 * k, 0, 0))
	elseif j.Name == "Leg" then
		return CFrame.identity
	elseif j.Name == "TrueHead" then
		return CFrame.Angles(math.sin(t * 2.3) * 0.15 * k, math.sin(t * 0.8) * 0.35 * k, 0)
	elseif j.Name == "TrueArm" then
		if disguised then
			return CFrame.identity
		end
		return swing(j, CFrame.Angles(math.sin(t * 1.3 + j.Phase) * 0.35 * k, 0, j.Side * math.sin(t * 0.9) * 0.15 * k))
	end
	return CFrame.identity
end

poses.Echo = function(j, t, e, k, _calm)
	if j.Name == "Ring" then
		return CFrame.Angles(0, t * 0.9 * k, 0)
	elseif j.Name == "Core" then
		local beat = math.max(0, math.sin(t * 1.8 + e.Seed)) ^ 4
		return CFrame.new(0, beat * 0.15 * k, 0)
	elseif j.Name == "Head" then
		-- Tilts as if listening, turning towards sounds that are not there.
		return CFrame.Angles(
			math.sin(t * 0.7) * 0.12 * k,
			math.sin(t * 0.33 + e.Seed) * 0.5 * k,
			math.sin(t * 0.5) * 0.15 * k
		)
	elseif j.Name == "Arm" then
		return swing(
			j,
			CFrame.Angles(math.sin(t * 0.8 + j.Phase) * 0.2 * k, 0, j.Side * (0.1 + math.sin(t * 0.6) * 0.08) * k)
		)
	elseif j.Name == "Wisp" then
		return CFrame.Angles(math.sin(t * 1.5) * 0.15 * k, 0, math.sin(t * 1.1 + e.Seed) * 0.2 * k)
	end
	return CFrame.identity
end

poses.Colossus = function(j, t, e, k, _calm)
	local clock = os.clock()
	-- Raise (0..1) from the wind-up and the slam, independent of Reduce Motion:
	-- this is the warning players read, so it is never made smaller.
	local raise = 0
	if e.WindupStart then
		local p = math.clamp((clock - e.WindupStart) / math.max(e.WindupLen, 0.1), 0, 1)
		raise = 1 - (1 - p) ^ 3
	elseif e.SlamAt and clock - e.SlamAt < 0.9 then
		local p = (clock - e.SlamAt) / 0.9
		raise = if p < 0.15 then -0.25 * (p / 0.15) else -0.25 * (1 - (p - 0.15) / 0.85)
	end
	local moving = e.Model:GetAttribute(A.AnomalyState) ~= "Idle" and raise == 0
	local stride = if moving then math.sin(t * 2) else 0
	if j.Name == "Arm" then
		local lift = -2.7 * raise -- negative pitch swings the arm up and forward
		return swing(j, CFrame.Angles(lift + stride * 0.25 * k * j.Side, 0, j.Side * 0.12 * math.max(raise, 0)))
	elseif j.Name == "Leg" then
		return swing(j, CFrame.Angles(stride * 0.22 * k * j.Side, 0, 0))
	elseif j.Name == "Head" then
		return CFrame.Angles(-0.25 * math.max(raise, 0), math.sin(t * 0.3 + e.Seed) * 0.25 * k, 0)
	elseif j.Name == "Core" then
		local beat = math.max(0, math.sin(t * 1.2)) ^ 6 * 0.05 * k
		return CFrame.new(0, 0, -beat - 0.1 * math.max(raise, 0))
	end
	return CFrame.identity
end

-- Wind-up progress 0..1 (0 when none), for the Eclipse and the Unknown.
local function windup(e: Entry): number
	if e.WindupStart == nil then
		return 0
	end
	return math.clamp((os.clock() - e.WindupStart) / math.max(e.WindupLen, 0.1), 0, 1)
end

poses.Eclipse = function(j, t, e, k, _calm)
	local w = windup(e)
	local dim = e.DimStart and os.clock() - e.DimStart < 2
	if j.Name == "Corona" then
		-- Spins faster as a flare builds (the warning, kept at full size); stalls
		-- before a blackout.
		local spin = if dim then 0 else t * 0.6 * k + w * w * 6
		return CFrame.Angles(spin, 0, 0) * CFrame.new(0, 0, -w * 0.6)
	elseif j.Name == "Halo" then
		return CFrame.Angles(0, 0, t * 0.4 * k)
	elseif j.Name == "Mote" then
		-- Orbit the disc: turn the mote's whole offset about the root's Y axis
		-- (Part1 = Part0 * C0 * Transform, so Transform = C0^-1 * turn * C0).
		local c0 = j.Motor.C0
		local turn = CFrame.Angles(0, t * (0.8 + w * 2) * k, 0)
		return c0:Inverse() * turn * c0
	end
	return CFrame.identity
end

poses.Unknown = function(j, t, e, k, calm)
	local w = windup(e)
	if j.Name == "Frame" then
		return CFrame.Angles(math.sin(t * 0.3) * 0.3 * k, t * 0.35 * k, 0)
	elseif j.Name == "Rim" then
		local flick = if calm then 0 else (math.noise(t * 3, e.Seed) * 0.15)
		return CFrame.new(0, flick, 0)
	end
	-- Fragments: slow drift, pulled towards the core during a wind-up, and (without
	-- Reduce Motion) an occasional glitch jump.
	local drift = Vector3.new(math.sin(t * 0.7 + j.Phase), math.sin(t * 0.9 + j.Phase * 2), math.cos(t * 0.6 + j.Phase))
		* 0.35
		* k
	local glitch = Vector3.zero
	if not calm and twitch(t * 2 + j.Phase, e.Seed) > 0.75 then
		glitch = Vector3.new(math.noise(t, j.Phase), math.noise(j.Phase, t), math.noise(t, t)) * 1.2
	end
	return CFrame.new(drift + glitch) * CFrame.Angles(0, t * 0.5 * k + j.Phase, w * 0.8)
end

local function step()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local origin = camera.CFrame.Position
	local calm = Theme.Settings.ReduceMotion
	local k = if calm then 0.35 else 1
	local t = os.clock() * (if calm then 0.6 else 1)
	for model, entry in entries do
		local root = model.PrimaryPart
		if model.Parent == nil or root == nil then
			entries[model] = nil
			continue
		end
		if (root.Position - origin).Magnitude > RANGE then
			continue
		end
		local set = soundsFor(entry)
		local idle = set and set.Idle
		local clock = os.clock()
		if idle and idle.Every and clock >= entry.NextIdle then
			entry.NextIdle = clock + idle.Every[1] + math.random() * (idle.Every[2] - idle.Every[1])
			play(model, idle)
		end
		local pose = poses[entry.Builder]
		if pose == nil then
			continue
		end
		local localT = t + entry.Seed
		local state = model:GetAttribute(A.AnomalyState)
		-- Captured / stunned anomalies shudder instead of moving freely.
		local held = (model:GetAttribute(A.CapturingUserId) or 0) ~= 0
		local amp = if state == "Stunned" or held then k * 0.3 else k
		for _, j in entry.Joints do
			if j.Motor.Parent then
				j.Motor.Transform = pose(j, localT, entry, amp, calm)
			end
		end
	end
end

function AnomalyAnimationController:Start()
	local tag = Keys.Tags.Anomaly
	for _, instance in CollectionService:GetTagged(tag) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(track)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(untrack)

	-- Contained anomalies (untagged display models inside chambers).
	for _, d in workspace:GetDescendants() do
		if d.Name == CONTAINED_NAME then
			track(d)
		end
	end
	workspace.DescendantAdded:Connect(function(d)
		if d.Name == CONTAINED_NAME then
			track(d)
		end
	end)
	workspace.DescendantRemoving:Connect(function(d)
		if d.Name == CONTAINED_NAME then
			untrack(d)
		end
	end)

	RunService.PreSimulation:Connect(step)
end

return AnomalyAnimationController
