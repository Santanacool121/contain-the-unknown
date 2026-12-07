--!strict
-- Research Credit balances, server only. Pure (no engine calls), unit-tested.
--
--   * Balances are whole credits and never negative.
--   * Every change goes through Credit / Debit with a reason, and is logged.
--   * A Credit with a `once` id is paid at most once per player (contract rewards,
--     first-time bonuses), so a reward can never be duplicated.
--   * Session-based: Open on join, Close on leave. Nothing is saved until Phase 6.

export type Transaction = {
	Amount: number, -- positive = credit, negative = debit
	Balance: number, -- balance after the change
	Reason: string,
	At: number,
}

type Account = {
	Balance: number,
	Earned: number, -- total credited this session (income, rewards)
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

-- Starts a player's account at StartingBalance. Opening an open account does nothing.
function Ledger.Open(self: Ledger, key: any, now: number)
	if self._accounts[key] then
		return
	end
	local start = self.Config.StartingBalance
	self._accounts[key] = { Balance = start, Earned = 0, Spent = 0, Log = {}, Once = {} }
	table.insert(self._accounts[key].Log, { Amount = start, Balance = start, Reason = "StartingBalance", At = now })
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
