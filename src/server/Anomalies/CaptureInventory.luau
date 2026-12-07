--!strict
-- Temporary, server-only store of captured anomalies per player. Pure, unit-tested.
-- Not saved between sessions (persistent data is a later phase): cleared when a
-- player leaves.
--
-- An anomaly instance (by Uid) can only ever be held once across all players,
-- so the same capture can never be rewarded twice.

export type Item = {
	Uid: string,
	AnomalyId: string,
	CapturedAt: number,
}

local CaptureInventory = {}
CaptureInventory.__index = CaptureInventory

export type Inventory = typeof(setmetatable(
	{} :: {
		Capacity: number,
		_items: { [any]: { Item } },
		_holder: { [string]: any },
	},
	CaptureInventory
))

function CaptureInventory.new(capacity: number): Inventory
	assert(capacity >= 1 and capacity % 1 == 0, "capacity must be a positive integer")
	return setmetatable({ Capacity = capacity, _items = {}, _holder = {} }, CaptureInventory)
end

function CaptureInventory.Count(self: Inventory, owner: any): number
	local items = self._items[owner]
	return if items then #items else 0
end

function CaptureInventory.IsFull(self: Inventory, owner: any): boolean
	return self:Count(owner) >= self.Capacity
end

-- Adds an item. Fails with "Full" or "Duplicate" (this Uid is already held by anyone).
function CaptureInventory.Add(self: Inventory, owner: any, item: Item): (boolean, string?)
	if self._holder[item.Uid] ~= nil then
		return false, "Duplicate"
	end
	if self:IsFull(owner) then
		return false, "Full"
	end
	local items = self._items[owner]
	if items == nil then
		items = {}
		self._items[owner] = items
	end
	table.insert(items, table.clone(item))
	self._holder[item.Uid] = owner
	return true
end

-- Copy of the owner's items, oldest first.
function CaptureInventory.Get(self: Inventory, owner: any): { Item }
	local items = self._items[owner]
	local copy = {}
	if items then
		for i, item in items do
			copy[i] = table.clone(item)
		end
	end
	return copy
end

function CaptureInventory.HolderOf(self: Inventory, uid: string): any
	return self._holder[uid]
end

-- Removes everything an owner holds (player left). Uids stay claimed: a captured
-- anomaly instance is gone from the world and must never be rewarded again.
function CaptureInventory.Clear(self: Inventory, owner: any)
	local items = self._items[owner]
	if items then
		for _, item in items do
			self._holder[item.Uid] = false -- still claimed, but no reference to the departed owner
		end
	end
	self._items[owner] = nil
end

return CaptureInventory
