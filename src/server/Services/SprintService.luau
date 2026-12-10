--!strict
-- Sprinting (Phase 7F). Server-authoritative:
--   * Clients only send SetSprint(wants: boolean). Everything else is decided here.
--   * Every TickSeconds the server checks each character (alive, not seated, pressing
--     a direction, where it is), runs the stamina rules (Server/Movement/SprintManager)
--     and sets Humanoid.WalkSpeed. The client never sets its own speed.
--   * Stamina, sprinting and unlimited-sprint state are replicated as player
--     attributes for the HUD (SprintController): CTU_Stamina (0..1, in steps),
--     CTU_Sprinting, CTU_SprintFree.
--   * A new character (join or respawn) starts with full stamina, walking.
-- Tuning: Shared/Movement/MovementConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)
local MovementConfig = require(Shared.Movement.MovementConfig)
local Validate = require(Shared.Net.Validate)

local SprintManager = require(script.Parent.Parent.Movement.SprintManager)

local log = Logger.new("SprintService")

local SprintService = {
	Priority = 95,
}

SprintService.Attributes = table.freeze({
	Stamina = "CTU_Stamina",
	Sprinting = "CTU_Sprinting",
	Free = "CTU_SprintFree",
})

local NetService: any
local manager = SprintManager.new(MovementConfig :: any)

local function humanoidOf(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function setAttribute(player: Player, name: string, value: any)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

local function publish(player: Player, fraction: number, active: boolean, free: boolean)
	local step = MovementConfig.AttributeStep
	setAttribute(player, SprintService.Attributes.Stamina, math.floor(fraction / step + 0.5) * step)
	setAttribute(player, SprintService.Attributes.Sprinting, active)
	setAttribute(player, SprintService.Attributes.Free, free)
end

local function onCharacter(player: Player, character: Model)
	manager:Reset(player)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.WalkSpeed = MovementConfig.WalkSpeed
	end
	publish(player, 1, false, true)
end

local function step(dt: number)
	for _, player in Players:GetPlayers() do
		local humanoid, root = humanoidOf(player)
		if humanoid == nil or root == nil then
			continue
		end
		local report = manager:Step(player, dt, {
			Eligible = humanoid.Health > 0 and not humanoid.Sit,
			Moving = humanoid.MoveDirection.Magnitude >= MovementConfig.MinMoveDirection,
			Position = root.Position,
		})
		if humanoid.WalkSpeed ~= report.Speed then
			humanoid.WalkSpeed = report.Speed
		end
		publish(player, report.Fraction, report.Active, report.Unlimited)
	end
end

function SprintService:Init(services: { [string]: any })
	NetService = services.NetService
	assert(NetService, "SprintService needs NetService")
end

function SprintService:Start()
	NetService:Connect("SetSprint", Validate.Args(Validate.Boolean()), function(player: Player, wants: boolean)
		manager:SetWants(player, wants)
	end)

	local function watch(player: Player)
		manager:Reset(player)
		player.CharacterAdded:Connect(function(character: Model)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		manager:Remove(player)
	end)

	local tick = MovementConfig.TickSeconds
	log:Info(
		`Ready: walk {MovementConfig.WalkSpeed}, sprint {MovementConfig.SprintSpeed}, stamina {MovementConfig.StaminaSeconds} s, recovery {MovementConfig.RecoverSeconds} s`
	)
	local last = os.clock()
	while true do
		task.wait(tick)
		local now = os.clock()
		local ok, err = pcall(step, math.min(now - last, 1))
		last = now
		if not ok then
			log:Error(`Sprint step failed: {err}`)
		end
	end
end

return SprintService
