--!nonstrict
-- Runs the game's ModuleScripts outside Roblox Studio with Lune.
--
-- `rojo build` produces a place file; this loads it with @lune/roblox and executes
-- ModuleScript sources with a custom `require`, `script`, `game` and `workspace`.
-- Lune implements Roblox's data types and instance tree, but not the engine
-- (physics, rendering, networking, signals). A few engine calls the code needs at
-- load time are filled in below. Code that depends on the running engine (spawning,
-- remotes, player events) is verified by Studio playtests instead.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Runtime = {}
Runtime.__index = Runtime

local PLACE_PATH = "build/test-place.rbxl"

local polyfilled = false
local function polyfill()
	if polyfilled then
		return
	end
	polyfilled = true

	-- The test runtime behaves like a server in Studio.
	roblox.implementMethod("RunService", "IsServer", function()
		return true
	end)
	roblox.implementMethod("RunService", "IsClient", function()
		return false
	end)
	roblox.implementMethod("RunService", "IsStudio", function()
		return true
	end)

	-- No yielding here: everything is already in the tree, so return it or nil.
	local function waitForChild(self, name)
		return self:FindFirstChild(name)
	end
	for _, className in { "ReplicatedStorage", "Folder", "Script", "LocalScript", "ModuleScript", "Workspace", "Model" } do
		roblox.implementMethod(className, "WaitForChild", waitForChild)
	end
end

-- Builds the Rojo project into a place file. Call once per test run.
function Runtime.buildPlace()
	local result = process.exec("rojo", { "build", "default.project.json", "-o", PLACE_PATH }, { shell = true })
	if not result.ok then
		error("rojo build failed:\n" .. result.stderr .. result.stdout)
	end
end

-- A fresh copy of the built place with its own module cache.
function Runtime.new()
	polyfill()
	local game = roblox.deserializePlace(fs.readFile(PLACE_PATH))
	local self = setmetatable({
		game = game,
		workspace = game:GetService("Workspace"),
		logs = {}, -- { { level = "print" | "warn", text = string } }
		_cache = {},
	}, Runtime)

	local function capture(level)
		return function(...)
			local parts = table.pack(...)
			for i = 1, parts.n do
				parts[i] = tostring(parts[i])
			end
			table.insert(self.logs, { level = level, text = table.concat(parts, " ", 1, parts.n) })
		end
	end

	local base = {
		game = game,
		workspace = self.workspace,
		task = task,
		print = capture("print"),
		warn = capture("warn"),
		require = function(module)
			return self:requireModule(module)
		end,
		-- Luau standard library
		math = math,
		string = string,
		table = table,
		os = os,
		coroutine = coroutine,
		utf8 = utf8,
		bit32 = bit32,
		buffer = buffer,
		debug = debug,
		assert = assert,
		error = error,
		pcall = pcall,
		xpcall = xpcall,
		select = select,
		type = type,
		typeof = typeof,
		tostring = tostring,
		tonumber = tonumber,
		pairs = pairs,
		ipairs = ipairs,
		next = next,
		setmetatable = setmetatable,
		getmetatable = getmetatable,
		rawget = rawget,
		rawset = rawset,
		rawequal = rawequal,
		rawlen = rawlen,
	}
	-- Roblox data types and Enum, Instance, etc.
	for key, value in roblox do
		if type(key) == "string" and string.match(key, "^%u") then
			base[key] = value
		end
	end
	self._base = base
	return self
end

-- Executes a ModuleScript (once; later calls return the cached result).
function Runtime:requireModule(module)
	if typeof(module) ~= "Instance" or not module:IsA("ModuleScript") then
		error("require expects a ModuleScript, got " .. tostring(module), 2)
	end
	local cached = self._cache[module]
	if cached then
		return cached.value
	end
	-- Lune copies the environment table, so give each module a full copy (metatables are not followed).
	local env = table.clone(self._base)
	env.script = module
	local chunk = luau.load(module.Source, { debugName = module:GetFullName(), environment = env })
	local value = chunk()
	self._cache[module] = { value = value }
	return value
end

-- Finds an instance by dotted path from the DataModel, e.g. "ServerScriptService.Server.World".
function Runtime:find(path)
	local current = self.game
	for name in string.gmatch(path, "[^%.]+") do
		local nextInstance = if current == self.game then self.game:GetService(name) else current:FindFirstChild(name)
		if nextInstance == nil then
			error("No instance at " .. path .. " (missing " .. name .. ")", 2)
		end
		current = nextInstance
	end
	return current
end

function Runtime:require(path)
	return self:requireModule(self:find(path))
end

-- Log lines written through print/warn whose text contains `pattern` (plain match).
function Runtime:logsMatching(pattern)
	local found = {}
	for _, entry in self.logs do
		if string.find(entry.text, pattern, 1, true) then
			table.insert(found, entry.text)
		end
	end
	return found
end

return Runtime
