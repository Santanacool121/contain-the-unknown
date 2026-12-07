--!strict
-- Loads every ModuleScript in a folder and runs a two-phase lifecycle:
--   1. Init(self, registry)  - called one module at a time, in order. Set up state,
--                              look up other modules in `registry`. Must not yield.
--   2. Start(self)           - called for every module in its own thread once all
--                              modules are initialised. May yield, connect events, loop.
--
-- Order: modules with a lower `Priority` number initialise first (default 100),
-- ties broken by name, so start-up order is always the same.
-- A module that fails to load or initialise is reported and skipped; it does not
-- stop the others. `Run` returns whether everything succeeded.

local Logger = require(script.Parent.Logger)

local log = Logger.new("Loader")

local DEFAULT_PRIORITY = 100

export type Module = {
	Priority: number?,
	Init: ((self: any, registry: { [string]: any }) -> ())?,
	Start: ((self: any) -> ())?,
	[any]: any,
}

type Entry = {
	name: string,
	module: Module,
}

local Loader = {}

local function priorityOf(module: Module): number
	return if typeof(module.Priority) == "number" then module.Priority else DEFAULT_PRIORITY
end

-- Requires each ModuleScript directly inside `folder`.
-- Returns the loaded modules in start-up order and whether every require succeeded.
function Loader.Load(folder: Instance): ({ Entry }, boolean)
	local entries: { Entry } = {}
	local ok = true

	for _, child in folder:GetChildren() do
		if not child:IsA("ModuleScript") then
			continue
		end

		local success, result = pcall(require, child)
		if not success then
			log:Error(`Failed to load {child:GetFullName()}: {result}`)
			ok = false
		elseif typeof(result) ~= "table" then
			log:Error(`{child:GetFullName()} must return a table, got {typeof(result)}`)
			ok = false
		else
			table.insert(entries, { name = child.Name, module = result :: Module })
		end
	end

	table.sort(entries, function(a: Entry, b: Entry)
		local pa, pb = priorityOf(a.module), priorityOf(b.module)
		if pa ~= pb then
			return pa < pb
		end
		return a.name < b.name
	end)

	return entries, ok
end

-- Loads `folder` and runs Init then Start on every module in it.
-- `label` names the group in the log ("Services", "Controllers").
-- Returns the registry (name -> module) and whether everything succeeded.
function Loader.Run(folder: Instance, label: string): ({ [string]: any }, boolean)
	local startTime = os.clock()
	local entries, ok = Loader.Load(folder)

	local registry: { [string]: any } = {}
	for _, entry in entries do
		registry[entry.name] = entry.module
	end

	local started: { Entry } = {}
	for _, entry in entries do
		local init = entry.module.Init
		if init == nil then
			table.insert(started, entry)
			continue
		end

		-- Init must not yield: run it in a coroutine and treat yielding as an error.
		local thread = coroutine.create(init)
		local success, err = coroutine.resume(thread, entry.module, registry)
		if not success then
			log:Error(`{label}.{entry.name}:Init failed: {err}`)
			ok = false
		elseif coroutine.status(thread) ~= "dead" then
			log:Error(`{label}.{entry.name}:Init yielded; move waiting code to Start`)
			ok = false
		else
			table.insert(started, entry)
		end
	end

	for _, entry in started do
		local start = entry.module.Start
		if start ~= nil then
			task.spawn(function()
				local success, err = xpcall(start, debug.traceback, entry.module)
				if not success then
					log:Error(`{label}.{entry.name}:Start failed: {err}`)
				end
			end)
		end
	end

	log:Info(
		string.format(
			"%s: %d loaded, %d started in %.1f ms%s",
			label,
			#entries,
			#started,
			(os.clock() - startTime) * 1000,
			if ok then "" else " (with errors, see above)"
		)
	)

	return registry, ok
end

return Loader
