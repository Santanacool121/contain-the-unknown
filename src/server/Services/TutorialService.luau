--!strict
-- New-player tutorial (Phase 6), server side. The steps and their rules are in the
-- pure Onboarding/Tutorial module; this service gathers server-side facts about each
-- player twice a second and sends the current step to their client.
--
--   * Progress (Step, Done, Skipped) is saved in the profile's Tutorial section, so a
--     player who leaves part-way continues where they were, and a finished or skipped
--     tutorial never shows again.
--   * Skippable at any time (TutorialAction "Skip"); "Restart" from the settings.
--   * No rewards: the tutorial only observes. Facts come from server state only; the
--     one client message that can complete a step ("OpenedShop") is accepted only
--     when the server sees the player at their own shop terminal.
--   * Works in multiplayer: every fact is about the player's own facility, inventory
--     and chambers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Equipment = require(Shared.Equipment)
local Keys = require(Shared.Keys)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)
local ZoneInfo = require(Shared.ZoneInfo)

local Server = script.Parent.Parent
local Tutorial = require(Server.Onboarding.Tutorial)

local log = Logger.new("TutorialService")

local TutorialService = {
	Priority = 95, -- after DataService (reads the loaded profile)
}

local NetService: any
local DataService: any
local FacilityService: any
local EconomyService: any
local CaptureService: any
local ContainmentService: any
local ResearchService: any

type Session = {
	Captured: boolean,
	IncomePaid: boolean,
	Maintained: boolean,
	OpenedShop: boolean,
	StepStarted: number,
	LastSent: string,
}

local sessions: { [Player]: Session } = {}

local SHOP_RANGE = 12
local BLOB = "CTU-001"

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function ownFacility(player: Player): number?
	local id = FacilityService:GetFacilityId(player)
	return if id and FacilityService:GetOwner(id) == player then id else nil
end

local function nearShop(player: Player, facilityId: number?): boolean
	local root = rootOf(player)
	local model = facilityId and FacilityService:GetFacilityModel(facilityId)
	if root == nil or model == nil then
		return false
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute(Keys.Attributes.Terminal) == "Shop" then
			if (part.Position - root.Position).Magnitude <= SHOP_RANGE then
				return true
			end
		end
	end
	return false
end

local function factsOf(player: Player, session: Session): Tutorial.Facts
	local id = ownFacility(player)
	local root = rootOf(player)
	local character = player.Character
	local tool = character and character:FindFirstChild(Equipment.Scanner.ToolName)
	local stored = false
	if id then
		for _, chamber in ContainmentService:GetChambers(id) do
			if chamber.State ~= "Empty" then
				stored = true
			end
		end
	end
	local items = #CaptureService:GetInventory(player)
	local progression = ResearchService:GetProgression()
	return {
		HasFacility = id ~= nil,
		SecondsInStep = os.clock() - session.StepStarted,
		ScannerEquipped = tool ~= nil and tool:IsA("Tool"),
		InZone = root ~= nil and ZoneInfo.at(root.Position) ~= nil,
		DiscoveredBlob = progression:HasDiscovered(player, BLOB),
		Captured = session.Captured or items > 0 or stored,
		ItemCount = items,
		AtFacility = EconomyService:IsAtOwnFacility(player),
		Stored = stored,
		IncomePaid = session.IncomePaid,
		Maintained = session.Maintained,
		NearShop = nearShop(player, id) or (session.OpenedShop and EconomyService:IsAtOwnFacility(player)),
	}
end

local function send(player: Player, state: { [string]: any })
	local step = state.Step
	local def = Tutorial.Steps[step]
	local active = not state.Done and def ~= nil
	local payload = {
		Active = active,
		Step = step,
		Count = Tutorial.Count,
		Title = if active then def.Title else "",
		Text = if active then def.Text else "",
		Done = state.Done,
		Skipped = state.Skipped,
	}
	local session = sessions[player]
	local key = `{payload.Active}{payload.Step}{payload.Done}`
	if session and session.LastSent == key then
		return
	end
	if session then
		session.LastSent = key
	end
	NetService:FireClient("TutorialUpdate", player, payload)
end

local function onEntered(player: Player, stepId: string)
	if stepId == "Maintain" then
		local id = ownFacility(player)
		if id then
			ContainmentService:GetManager():RequestNeedSoon(id, Tutorial.MaintenanceDelay, os.clock())
		end
	end
end

local function update(player: Player, session: Session)
	local state = DataService:GetSection(player, "Tutorial")
	if state == nil or state.Done then
		return
	end
	local step, entered = Tutorial.advance(state.Step, factsOf(player, session))
	if step ~= state.Step then
		state.Step = step
		session.StepStarted = os.clock()
		for _, stepId in entered do
			onEntered(player, stepId)
		end
		if Tutorial.isFinished(step) then
			state.Done = true
			log:Info(`{player.Name} finished the tutorial`)
		end
	end
	send(player, state)
end

local function onLoaded(player: Player)
	sessions[player] = {
		Captured = false,
		IncomePaid = false,
		Maintained = false,
		OpenedShop = false,
		StepStarted = os.clock(),
		LastSent = "",
	}
	local state = DataService:GetSection(player, "Tutorial")
	if state then
		send(player, state)
	end
end

local function onAction(player: Player, action: string)
	local state = DataService:GetSection(player, "Tutorial")
	local session = sessions[player]
	if state == nil or session == nil then
		return
	end
	if action == "Skip" and not state.Done then
		state.Done, state.Skipped = true, true
		log:Info(`{player.Name} skipped the tutorial at step {state.Step}`)
	elseif action == "Restart" then
		state.Done, state.Skipped, state.Step = false, false, 1
		session.StepStarted = os.clock()
	elseif action == "OpenedShop" then
		session.OpenedShop = true
	end
	send(player, state)
end

function TutorialService:Init(services: { [string]: any })
	NetService = services.NetService
	DataService = services.DataService
	FacilityService = services.FacilityService
	EconomyService = services.EconomyService
	CaptureService = services.CaptureService
	ContainmentService = services.ContainmentService
	ResearchService = services.ResearchService
	assert(
		NetService and DataService and FacilityService and EconomyService and CaptureService and ContainmentService,
		"TutorialService needs the Net, Data, Facility, Economy, Capture and Containment services"
	)
	NetService:Connect("TutorialAction", Validate.Args(Validate.OneOf({ "Skip", "OpenedShop", "Restart" })), onAction)
end

function TutorialService:Start()
	DataService:OnLoaded(onLoaded)
	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
	end)
	CaptureService:OnCaptured(function(player: Player)
		local session = sessions[player]
		if session then
			session.Captured = true
		end
	end)
	EconomyService:OnIncome(function(player: Player, paid: number)
		local session = sessions[player]
		if session and paid > 0 then
			session.IncomePaid = true
		end
	end)
	ContainmentService:OnMaintained(function(player: Player)
		local session = sessions[player]
		if session then
			session.Maintained = true
		end
	end)

	local timer = 0
	RunService.Heartbeat:Connect(function(dt: number)
		timer += dt
		if timer < 0.5 then
			return
		end
		timer = 0
		for player, session in sessions do
			if player.Parent == Players then
				local ok, err = pcall(update, player, session)
				if not ok then
					log:Error(`Tutorial update for {player.Name} failed: {err}`)
				end
			end
		end
	end)
end

function TutorialService:ForgetPlayer(player: Player)
	sessions[player] = nil
end

return TutorialService
