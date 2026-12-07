--!strict
-- In-memory stand-in for a DataStore (UpdateAsync / GetAsync / SetAsync), used by
-- the automated tests and by Studio when DataStore API access is not enabled.
-- Values are deep-copied in and out, like real serialisation, and only plain data
-- (tables, strings, numbers, booleans) is accepted.
--
-- Test controls: FailNext(n, message) makes the next n requests error; Peek /
-- Poke read and write a key directly (to simulate another server or bad data);
-- Requests counts calls.

local MemoryStore = {}
MemoryStore.__index = MemoryStore

export type MemoryStore = typeof(setmetatable(
	{} :: {
		_data: { [string]: any },
		_failures: number,
		_failMessage: string,
		Requests: number,
		BeforeTransform: ((key: string) -> ())?,
	},
	MemoryStore
))

function MemoryStore.new(): MemoryStore
	return setmetatable(
		{ _data = {}, _failures = 0, _failMessage = "", Requests = 0, BeforeTransform = nil },
		MemoryStore
	)
end

local function copy(value: any, depth: number?): any
	local d = depth or 0
	assert(d < 32, "value nested too deeply")
	local t = typeof(value)
	if t == "table" then
		local out = {}
		for k, v in value do
			assert(typeof(k) == "string" or typeof(k) == "number", "keys must be strings or numbers")
			out[k] = copy(v, d + 1)
		end
		return out
	end
	assert(t == "nil" or t == "string" or t == "number" or t == "boolean", `cannot store a {t}`)
	return value
end

local function request(self: MemoryStore)
	self.Requests += 1
	if self._failures > 0 then
		self._failures -= 1
		error(self._failMessage, 0)
	end
end

function MemoryStore.FailNext(self: MemoryStore, count: number, message: string?)
	self._failures = count
	self._failMessage = message or "502: API Services rejected request (simulated)"
end

function MemoryStore.UpdateAsync(self: MemoryStore, key: string, transform: (any, any) -> any): any
	request(self)
	if self.BeforeTransform then
		self.BeforeTransform(key) -- tests use this to change the key "concurrently"
	end
	local result = transform(copy(self._data[key]), nil)
	if result == nil then
		return nil -- cancelled: nothing written
	end
	self._data[key] = copy(result)
	return copy(result)
end

function MemoryStore.GetAsync(self: MemoryStore, key: string): any
	request(self)
	return copy(self._data[key])
end

function MemoryStore.SetAsync(self: MemoryStore, key: string, value: any)
	request(self)
	self._data[key] = copy(value)
end

function MemoryStore.Peek(self: MemoryStore, key: string): any
	return copy(self._data[key])
end

function MemoryStore.Poke(self: MemoryStore, key: string, value: any)
	self._data[key] = value -- raw, so tests can store corrupt values
end

return MemoryStore
