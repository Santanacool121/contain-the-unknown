--!strict
-- Research Credit balances, server only. Pure (no engine calls), unit-tested.
--
--   * Balances are whole credits and never negative.
--   * Every change goes through Credit / Debit with a reason, and is logged.
--   * A Credit with a `once` id is paid at most once per player (contract rewards,
--     first-time bonuses), so a reward can never be duplicated.
--   * Open on join (from the saved profile, Phase 6), Close on leave. Export gives
--     the saved form; `Earned` is lifetime earnings, `SessionEarned` this visit only.

export type Transaction = {
	Amount: number, -- positive = credit, negative = debit
	Balance: number, -- balance after the change
	Reason: string,
	At: number,
}

type Account = {
	Balance: number,
	Earned: number, -- total ever credited (income, rewards), saved
	SessionEarned: number, -- credited since joining this server
	Spent: number,
	Log: { Transaction },
	Once: { [string]: boolean },
}

export type Config = {
	StartingBalance: number,
	TransactionLogSize: number,
}

local Ledger = {}
Ledger.__index = Ledger

export type Ledger = typeof(setmetatable({} :: { Config: Config, _accounts: { [any]: Account } }, Ledger))

function Ledger.new(config: Config): Ledger
	return setmetatable({ Config = config, _accounts = {} }, Ledger)
end

local function validAmount(amount: any): boolean
	return typeof(amount) == "number" and amount == amount and amount > 0 and amount < math.huge and amount % 1 == 0
end

export type Saved = { Balance: number, Earned: number, Spent: number, Once: { string } }

-- Opens a player's account: from `saved` (a returning player's profile, already
-- validated) or at StartingBalance. Opening an open account does nothing.
function Ledger.Open(self: Ledger, key: any, now: number, saved: Saved?)
	if self._accounts[key] then
		return
	end
	if saved then
		local once = {}
		for _, id in saved.Once do
			once[id] = true
		end
		self._accounts[key] = {
			Balance = saved.Balance,
			Earned = saved.Earned,
			SessionEarned = 0,
			Spent = saved.Spent,
			Log = { { Amount = 0, Balance = saved.Balance, Reason = "Loaded", At = now } },
			Once = once,
		}
		return
	end
	local start = self.Config.StartingBalance
	self._accounts[key] = { Balance = start, Earned = 0, SessionEarned = 0, Spent = 0, Log = {}, Once = {} }
	table.insert(self._accounts[key].Log, { Amount = start, Balance = start, Reason = "StartingBalance", At = now })
end

-- The saved form of an open account, or nil.
function Ledger.Export(self: Ledger, key: any): Saved?
	local account = self._accounts[key]
	if account == nil then
		return nil
	end
	local once = {}
	for id in account.Once do
		table.insert(once, id)
	end
	table.sort(once)
	return { Balance = account.Balance, Earned = account.Earned, Spent = account.Spent, Once = once }
end

-- Removes the account (player left). Returns the final balance, or nil.
function Ledger.Close(self: Ledger, key: any): number?
	local account = self._accounts[key]
	self._accounts[key] = nil
	return if account then account.Balance else nil
end

function Ledger.IsOpen(self: Ledger, key: any): boolean
	return self._accounts[key] ~= nil
end

function Ledger.Balance(self: Ledger, key: any): number
	local account = self._accounts[key]
	return if account then account.Balance else 0
end

function Ledger.Earned(self: Ledger, key: any): number
	local account = self._accounts[key]
	return if account then account.Earned else 0
end

function Ledger.SessionEarned(self: Ledger, key: any): number
	local account = self._accounts[key]
	return if account then account.SessionEarned else 0
end

function Ledger.CanAfford(self: Ledger, key: any, amount: number): boolean
	local account = self._accounts[key]
	return account ~= nil and validAmount(amount) and account.Balance >= amount
end

function Ledger.HasReceived(self: Ledger, key: any, once: string): boolean
	local account = self._accounts[key]
	return account ~= nil and account.Once[once] == true
end

local function record(self: Ledger, account: Account, amount: number, reason: string, now: number)
	account.Balance += amount
	table.insert(account.Log, { Amount = amount, Balance = account.Balance, Reason = reason, At = now })
	while #account.Log > self.Config.TransactionLogSize do
		table.remove(account.Log, 1)
	end
end

-- Adds credits. Reasons for refusal: NoAccount, InvalidAmount, Duplicate (`once` already paid).
function Ledger.Credit(
	self: Ledger,
	key: any,
	amount: any,
	reason: string,
	now: number,
	once: string?
): (boolean, string?)
	local account = self._accounts[key]
	if account == nil then
		return false, "NoAccount"
	end
	if not validAmount(amount) then
		return false, "InvalidAmount"
	end
	if once then
		if account.Once[once] then
			return false, "Duplicate"
		end
		account.Once[once] = true
	end
	account.Earned += amount
	account.SessionEarned += amount
	record(self, account, amount, reason, now)
	return true
end

-- Removes credits. Refusals: NoAccount, InvalidAmount, InsufficientFunds.
function Ledger.Debit(self: Ledger, key: any, amount: any, reason: string, now: number): (boolean, string?)
	local account = self._accounts[key]
	if account == nil then
		return false, "NoAccount"
	end
	if not validAmount(amount) then
		return false, "InvalidAmount"
	end
	if account.Balance < amount then
		return false, "InsufficientFunds"
	end
	account.Spent += amount
	record(self, account, -amount, reason, now)
	return true
end

-- Copy of the recent transactions, oldest first.
function Ledger.Log(self: Ledger, key: any): { Transaction }
	local account = self._accounts[key]
	local out = {}
	if account then
		for i, t in account.Log do
			out[i] = table.clone(t)
		end
	end
	return out
end

return Ledger
