--!strict
-- Research Credits, research income and upgrade purchases (Phase 5), server side.
--
--   * Balances live in the pure Ledger; clients only ever receive copies. The only
--     client input is PurchaseUpgrade(id), validated here and in Upgrades.
--   * Income: every EconomyConfig.IncomeInterval seconds each facility owner is paid
--     for their contained anomalies (Income module: rate x stability / 100; empty,
--     breached and escaped earn nothing). One scheduled loop, no per-frame work.
--   * Upgrades apply to the buyer's scanner, inventory and facility, with visible
--     changes (ContainmentService / CaptureService), and are cleared when they leave.
--   * Saved (Phase 6): DataService opens the account from the player's profile
--     (ProfileSections) and calls ApplyEffects; this service never opens an account
--     on its own, so nothing can be bought before the profile has loaded. On leave
--     DataService:Capture runs first, then the account is forgotten.

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared.Economy.EconomyConfig)
local Logger = require(Shared.Logger)
local Validate = require(Shared.Net.Validate)

local Server = script.Parent.Parent
local FacilityLayout = require(Server.World.FacilityLayout)
local Income = require(Server.Economy.Income)
local Ledger = require(Server.Economy.Ledger)
local Upgrades = require(Server.Economy.Upgrades)
local DebugAccess = require(Server.Util.DebugAccess)

local log = Logger.new("EconomyService")

local EconomyService = {
	Priority = 80, -- after ContainmentService and BreachService
}

local NetService: any
local FacilityService: any
local CaptureService: any
local ContainmentService: any
local ResearchService: any
local DataService: any

local ledger: Ledger.Ledger
local upgrades: Upgrades.Upgrades
local accumulator = Income.new()
local incomeListeners: { (player: Player, paid: number, chambers: { any }, dt: number) -> () } = {}
local dirty: { [Player]: boolean } = {}
local lastSent: { [Player]: string } = {}

local REFUSALS = {
	UnknownUpgrade = "Unknown upgrade",
	AlreadyOwned = "Already installed",
	RequiresUpgrade = "Install the previous chamber first",
	NoFacility = "You need a facility first",
	NotAtFacility = "Purchases are made at your own facility",
	NoAccount = "Account not ready",
	InsufficientFunds = "Not enough Research Credits",
}

local function feedback(player: Player, kind: string, data: { [string]: any })
	if player.Parent == Players then
		NetService:FireClient("EconomyFeedback", player, kind, data)
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- True while the player stands on their own plot.
local function atOwnFacility(player: Player, facilityId: number?): boolean
	if facilityId == nil then
		return false
	end
	local plotCF = FacilityService:GetPlotCFrame(facilityId)
	local root = rootOf(player)
	if plotCF == nil or root == nil then
		return false
	end
	local p = plotCF:PointToObjectSpace(root.Position)
	local half = FacilityLayout.PlotSize.X / 2 + 2
	return math.abs(p.X) <= half and math.abs(p.Z) <= half
end

local function incomePerMinute(player: Player): number
	local id = FacilityService:GetFacilityId(player)
	if id == nil or FacilityService:GetOwner(id) ~= player then
		return 0
	end
	return Income.totalPerMinute(
		ContainmentService:GetChambers(id),
		EconomyConfig,
		upgrades:Effects(player).ResearchBonus
	)
end

-- Applies everything the player owns to their scanner, inventory and facility.
local function applyEffects(player: Player)
	local effects = upgrades:Effects(player)
	local tier = if effects.Owned.QuantumScanner
		then "Quantum"
		elseif effects.Owned.AdvancedScanner then "Advanced"
		elseif effects.Owned.ImprovedScanner then "Improved"
		else nil
	CaptureService:SetScanner(player, effects.ChannelMultiplier, tier)
	CaptureService:SetRange(player, effects.RangeMultiplier, effects.RangeRarities)
	if effects.Capacity then
		CaptureService:SetCapacity(player, effects.Capacity)
	end
	local id = FacilityService:GetFacilityId(player)
	if id and FacilityService:GetOwner(id) == player then
		ContainmentService:SetFacilityUpgrades(id, effects)
		for _, slot in effects.Slots do
			ContainmentService:AddExpansionChamber(id, slot)
		end
	end
end

local function onPurchase(player: Player, id: string)
	local facilityId = FacilityService:GetFacilityId(player)
	local context = {
		HasFacility = facilityId ~= nil and FacilityService:GetOwner(facilityId) == player,
		AtFacility = atOwnFacility(player, facilityId),
	}
	local upgrade, reason = upgrades:Buy(player, id, context, os.clock())
	if upgrade == nil then
		feedback(player, "Refused", { Id = id, Reason = reason, Text = REFUSALS[reason or ""] or "Not possible" })
		log:Debug(`{player.Name} purchase of {id} refused: {reason}`)
		return
	end
	applyEffects(player)
	feedback(player, "Purchased", { Id = upgrade.Id, Name = upgrade.Name, Price = upgrade.Price })
	log:Info(`{player.Name} bought {upgrade.Id} for {upgrade.Price} CR (balance {ledger:Balance(player)})`)
	EconomyService:MarkDirty(player)
end

local function payIncome(dt: number)
	for _, id in FacilityService:GetFacilityIds() do
		local owner: Player? = FacilityService:GetOwner(id)
		if owner == nil or not ledger:IsOpen(owner) then
			continue
		end
		local chambers = ContainmentService:GetChambers(id)
		local rate = Income.totalPerMinute(chambers, EconomyConfig, upgrades:Effects(owner).ResearchBonus)
		local paid = accumulator:Accrue(owner, rate, dt)
		if paid > 0 then
			ledger:Credit(owner, paid, "ResearchIncome", os.clock())
		end
		for _, listener in incomeListeners do
			task.spawn(listener, owner, paid, chambers, dt)
		end
		EconomyService:MarkDirty(owner)
	end
end

-- Full state for one player's HUD and panels (economy + research progress).
local function stateOf(player: Player): { [string]: any }
	local research = if ResearchService then ResearchService:Snapshot(player) else nil
	return {
		Balance = ledger:Balance(player),
		Earned = ledger:Earned(player),
		IncomePerMinute = math.floor(incomePerMinute(player) + 0.5),
		Owned = upgrades:Owned(player),
		Research = research,
	}
end

local function encode(state: { [string]: any }): string
	local r = state.Research
	local contracts = {}
	if r then
		for _, c in r.Contracts do
			table.insert(contracts, `{c.Id}{c.Progress}{c.Done}`)
		end
	end
	return table.concat({
		tostring(state.Balance),
		tostring(state.Earned),
		tostring(state.IncomePerMinute),
		table.concat(state.Owned, ","),
		if r then `{r.Xp}|{table.concat(r.Discovered, ",")}|{r.StatsKey or ""}` else "",
		table.concat(contracts, ","),
	}, ";")
end

local function sendDirty()
	for player in dirty do
		dirty[player] = nil
		if player.Parent ~= Players or not ledger:IsOpen(player) then
			continue
		end
		local state = stateOf(player)
		local key = encode(state)
		if lastSent[player] ~= key then
			lastSent[player] = key
			NetService:FireClient("EconomyUpdate", player, state)
		end
	end
end

local function forget(player: Player)
	local final = ledger:Close(player)
	upgrades:Clear(player)
	accumulator:Forget(player)
	dirty[player] = nil
	lastSent[player] = nil
	if final then
		log:Debug(`{player.Name} left with {final} CR`)
	end
end

function EconomyService:Init(services: { [string]: any })
	NetService = services.NetService
	FacilityService = services.FacilityService
	CaptureService = services.CaptureService
	ContainmentService = services.ContainmentService
	ResearchService = services.ResearchService
	DataService = services.DataService
	assert(
		NetService and FacilityService and CaptureService and ContainmentService,
		"EconomyService needs NetService, FacilityService, CaptureService and ContainmentService"
	)
	ledger = Ledger.new(EconomyConfig)
	upgrades = Upgrades.new(EconomyConfig.Upgrades, ledger)
	NetService:Connect("PurchaseUpgrade", Validate.Args(Validate.String(32)), onPurchase)
end

-- Studio-only testing aid: ServerStorage.CTU_EconomyDebug:Invoke("Grant", playerName, amount)
-- ("Buy", playerName, upgradeId) or ("State", playerName). Never created in a published server (DebugAccess).
local function createDebugHook()
	if not DebugAccess.enabled() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "CTU_EconomyDebug"
	hook.OnInvoke = function(command: string, name: string, amount: any)
		local player = Players:FindFirstChild(name)
		if player == nil or not player:IsA("Player") then
			return "bad player"
		end
		if command == "Grant" then
			local ok, reason = ledger:Credit(player, amount, "Debug:Grant", os.clock())
			EconomyService:MarkDirty(player)
			return if ok then ledger:Balance(player) else reason
		elseif command == "Buy" then
			-- Buys as the shop would (price paid, same rules); `amount` is the upgrade id.
			onPurchase(player, tostring(amount))
			return table.concat(upgrades:Owned(player), ",")
		elseif command == "State" then
			local entries = {}
			for _, t in ledger:Log(player) do
				table.insert(entries, `{t.Reason}:{t.Amount}`)
			end
			return `balance={ledger:Balance(player)} earned={ledger:Earned(player)} income={incomePerMinute(player)} owned={table.concat(
				upgrades:Owned(player),
				","
			)} log={table.concat(entries, " ")}`
		end
		return "unknown command"
	end
	hook.Parent = ServerStorage
end

function EconomyService:Start()
	createDebugHook()
	Players.PlayerRemoving:Connect(function(player: Player)
		if DataService then
			DataService:Capture(player) -- save snapshot before the account is forgotten
		end
		forget(player)
	end)
	-- A late facility assignment (someone left) gets the new owner's facility upgrades.
	FacilityService:OnLateAssignment(function(player: Player)
		applyEffects(player)
		EconomyService:MarkDirty(player)
	end)

	local incomeTimer, syncTimer = 0, 0
	RunService.Heartbeat:Connect(function(dt: number)
		incomeTimer += dt
		syncTimer += dt
		if incomeTimer >= EconomyConfig.IncomeInterval then
			local step = incomeTimer
			incomeTimer = 0
			local ok, err = pcall(payIncome, step)
			if not ok then
				log:Error("Income payout failed: " .. tostring(err))
			end
		end
		if syncTimer >= 0.5 then
			syncTimer = 0
			local ok, err = pcall(sendDirty)
			if not ok then
				log:Error("Economy sync failed: " .. tostring(err))
			end
		end
	end)
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------

function EconomyService:GetLedger(): Ledger.Ledger
	return ledger
end

function EconomyService:GetUpgrades(): Upgrades.Upgrades
	return upgrades
end

-- Applies the player's purchases to their scanner, inventory and facility
-- (DataService calls it after loading a profile). Idempotent.
function EconomyService:ApplyEffects(player: Player)
	applyEffects(player)
	EconomyService:MarkDirty(player)
end

-- Drops the player's account and purchases from this server (leave / debug reload).
function EconomyService:ForgetPlayer(player: Player)
	forget(player)
end

-- True while the player stands on the plot of their own facility.
function EconomyService:IsAtOwnFacility(player: Player): boolean
	return atOwnFacility(player, FacilityService:GetFacilityId(player))
end

function EconomyService:GetBalance(player: Player): number
	return ledger:Balance(player)
end

-- Schedules a state update to the player (sent at most twice a second, only if changed).
function EconomyService:MarkDirty(player: Player)
	dirty[player] = true
end

-- Called after every income payout with (owner, credits paid, their chambers, seconds).
function EconomyService:OnIncome(listener: (player: Player, paid: number, chambers: { any }, dt: number) -> ())
	table.insert(incomeListeners, listener)
end

function EconomyService:IncomePerMinute(player: Player): number
	return incomePerMinute(player)
end

return EconomyService
