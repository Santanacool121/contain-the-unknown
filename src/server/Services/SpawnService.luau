--!strict
-- Spawns and respawns characters directly at the owner's facility.
--
-- Automatic character loading is turned off (also set in default.project.json, so
-- it is off before any player joins). The server loads each character itself and
-- moves it to the facility in the same step, so players never appear at the HQ
-- spawn first. Players without a facility spawn at the HQ SpawnLocation.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared.Logger)

local log = Logger.new("SpawnService")

local SpawnService = {
	Priority = 30, -- after FacilityService
}

local FacilityService: any
local spawning: { [Player]: boolean } = {}

local function targetFor(player: Player): CFrame?
	return FacilityService:GetSpawnCFrame(player)
end

local function moveTo(character: Model, target: CFrame)
	if character.Parent ~= nil then
		character:PivotTo(target)
	end
end

local spawnCharacter: (Player) -> ()

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid == nil or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.Died:Once(function()
		task.wait(Players.RespawnTime)
		if player.Parent == Players and player.Character == character then
			spawnCharacter(player)
		end
	end)
end

spawnCharacter = function(player: Player)
	if spawning[player] or player.Parent ~= Players then
		return
	end
	spawning[player] = true

	-- Move the new character as soon as it exists, in the same frame it is
	-- created, so it replicates to clients already at the facility.
	local target = targetFor(player)
	local connection = player.CharacterAdded:Connect(function(character: Model)
		if target then
			moveTo(character, target)
		end
	end)
	local ok, err = pcall(player.LoadCharacter, player)
	connection:Disconnect()
	spawning[player] = nil

	if not ok then
		if player.Parent == Players then
			log:Warn(`Could not spawn {player.Name}: {err}`)
		end
		return
	end

	local character = player.Character
	if character == nil then
		return
	end
	-- LoadCharacter can still place the character at a SpawnLocation after
	-- CharacterAdded; correct it if it is not where it should be.
	if target and (character:GetPivot().Position - target.Position).Magnitude > 4 then
		moveTo(character, target)
	end
	task.spawn(watchCharacter, player, character)
end

local function onPlayerAdded(player: Player)
	FacilityService:EnsureAssigned(player)
	if player.Character == nil then
		spawnCharacter(player)
	else
		-- Loaded before this service started (auto-load was on): move it and watch it.
		local target = targetFor(player)
		if target then
			moveTo(player.Character, target)
		end
		task.spawn(watchCharacter, player, player.Character)
	end
end

-- Spawns a fresh character at the player's current target (used after a
-- debug profile reload moves them to another facility).
function SpawnService:Respawn(player: Player)
	spawnCharacter(player)
end

function SpawnService:Init(services: { [string]: any })
	FacilityService = services.FacilityService
	assert(FacilityService, "SpawnService needs FacilityService")
	Players.CharacterAutoLoads = false
end

function SpawnService:Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		spawning[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- A player who waited at HQ and later got a facility is moved there now.
	FacilityService:OnLateAssignment(function(player: Player)
		local target = targetFor(player)
		if target and player.Character then
			moveTo(player.Character, target)
		end
	end)
end

return SpawnService
