--!strict
-- Holds server-to-client messages until every controller has had the chance to
-- listen, then hands each message to every listener of that remote, in the order
-- received.
--
-- Why: a RemoteEvent delivers messages that arrived before anything listened to
-- the first listener only. On a live server the first InventoryUpdate arrives
-- before the controllers start, so the HUD got it and the cells panel did not.

export type Callback = (...any) -> ()

export type EventBuffer = {
	Listen: (self: EventBuffer, name: string, callback: Callback) -> (),
	Receive: (self: EventBuffer, name: string, ...any) -> (),
	Open: (self: EventBuffer) -> (),
	IsOpen: (self: EventBuffer) -> boolean,
}

local EventBuffer = {}
EventBuffer.__index = EventBuffer

-- `run` starts a listener (task.spawn in the game, a plain call in tests), so one
-- failing listener cannot stop the others.
function EventBuffer.new(run: ((Callback, ...any) -> ())?): EventBuffer
	return setmetatable({
		_listeners = {} :: { [string]: { Callback } },
		_held = {} :: { { Name: string, Args: { [any]: any } } },
		_open = false,
		_run = run or function(callback: Callback, ...: any)
			callback(...)
		end,
	}, EventBuffer) :: any
end

function EventBuffer:Listen(name: string, callback: Callback)
	local list = self._listeners[name]
	if list == nil then
		list = {}
		self._listeners[name] = list
	end
	table.insert(list, callback)
end

local function deliver(self: any, name: string, ...: any)
	local list = self._listeners[name]
	if list == nil then
		return
	end
	for _, callback in table.clone(list) do
		self._run(callback, ...)
	end
end

function EventBuffer:Receive(name: string, ...: any)
	if self._open then
		deliver(self, name, ...)
	else
		table.insert(self._held, { Name = name, Args = table.pack(...) })
	end
end

-- Hands over everything held so far; later messages go straight through.
function EventBuffer:Open()
	if self._open then
		return
	end
	self._open = true
	local held = self._held
	self._held = {}
	for _, message in held do
		deliver(self, message.Name, table.unpack(message.Args, 1, message.Args.n))
	end
end

function EventBuffer:IsOpen(): boolean
	return self._open
end

return EventBuffer
