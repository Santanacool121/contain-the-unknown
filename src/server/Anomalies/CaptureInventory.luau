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
		_capacity: { [any]: number },
	},
	CaptureInventory
))

function CaptureInventory.new(capacity: number): Inventory
	assert(capacity >= 1 and capacity % 1 == 0, "capacity must be a positive integer")
	return setmetatable({ Capacity = capacity, _items = {}, _holder = {}, _capacity = {} }, CaptureInventory)
end

function CaptureInventory.Count(self: Inventory, owner: any): number
	local items = self._items[owner]
	return if items then #items else 0
end

-- Capacity for one owner: the default, or a larger one from an upgrade.
function CaptureInventory.CapacityOf(self: Inventory, owner: any): number
	return self._capacity[owner] or self.Capacity
end

-- Sets an owner's capacity (Inventory Expansion). Never below what they already hold.
function CaptureInventory.SetCapacity(self: Inventory, owner: any, capacity: number)
	assert(capacity >= 1 and capacity % 1 == 0, "capacity must be a positive integer")
	self._capacity[owner] = math.max(capacity, self:Count(owner))
end

function CaptureInventory.IsFull(self: Inventory, owner: any): boolean
	return self:Count(owner) >= self:CapacityOf(owner)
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

-- Marks a Uid that left the inventory into a containment chamber. Still claimed
-- (Add refuses it), but Restore may bring it back.
local STORED = table.freeze({ Stored = true })

function CaptureInventory.Has(self: Inventory, owner: any, uid: string): boolean
	return self._holder[uid] == owner and owner ~= nil
end

-- Removes one item from the owner's inventory to put it in a chamber.
-- Returns the item, or nil if the owner does not hold that Uid.
function CaptureInventory.Take(self: Inventory, owner: any, uid: string): Item?
	local items = self._items[owner]
	if items == nil or self._holder[uid] ~= owner then
		return nil
	end
	for i, item in items do
		if item.Uid == uid then
			table.remove(items, i)
			self._holder[uid] = STORED
			return table.clone(item)
		end
	end
	return nil
end

-- Puts an item that was taken out with Take back into an inventory.
-- Fails with "Full", or "NotStored" (that Uid was never taken out, or is already back).
function CaptureInventory.Restore(self: Inventory, owner: any, item: Item): (boolean, string?)
	if self._holder[item.Uid] ~= STORED then
		return false, "NotStored"
	end
	if self:IsFull(owner) then
		return false, "Full"
	end
	self._holder[item.Uid] = nil
	return self:Add(owner, item)
end

-- A stored Uid whose chamber is gone and that is back in the wild (owner left with
-- Breach.OwnerLeftPolicy = "Wild"): it may be captured into an inventory again.
function CaptureInventory.Forget(self: Inventory, uid: string)
	if self._holder[uid] == STORED then
		self._holder[uid] = nil
	end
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
	self._capacity[owner] = nil
end

return CaptureInventory
