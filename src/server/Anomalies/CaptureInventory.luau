--!strict
-- Server-only store of captured anomalies per player. Pure, unit-tested.
-- Saved with the player's profile (Phase 6): RestoreSaved on join, Clear on leave.
--
-- An anomaly instance (by Uid) can only ever be held once across all players on a
-- server (in an inventory or a chamber), so it can never be duplicated. Uids are
-- unique across servers (Util/Uid), and the session lock keeps one profile on one
-- server at a time.

export type Item = {
	Uid: string,
	AnomalyId: string,
	CapturedAt: number,
}

local CaptureInventory = {}
CaptureInventory.__index = CaptureInventory

-- Phase 7E: a uid transferred to the archive. Gone for good: nothing (Add, Restore,
-- RestoreSaved, Claim, Forget) can ever bring it back on this server.
local ARCHIVED = table.freeze({ Archived = true })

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
	if self._holder[item.Uid] == ARCHIVED then
		return false, "Archived"
	end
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

-- Phase 7E: Transfer to the Archive. Permanently removes one item the owner holds
-- in their inventory (not one in a chamber) and retires its uid. Returns the item,
-- or nil if the owner does not hold that uid in their inventory.
function CaptureInventory.Archive(self: Inventory, owner: any, uid: string): Item?
	local items = self._items[owner]
	if items == nil or owner == nil or self._holder[uid] ~= owner then
		return nil
	end
	for i, item in items do
		if item.Uid == uid then
			table.remove(items, i)
			self._holder[uid] = ARCHIVED
			return table.clone(item)
		end
	end
	return nil
end

function CaptureInventory.IsArchived(self: Inventory, uid: string): boolean
	return self._holder[uid] == ARCHIVED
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

-- A returning player's saved items (validated profile). Capacity is not enforced
-- here, so a saved anomaly is never lost. A uid held by anyone on this server is
-- refused; a parked uid (left with its owner, see Clear) is taken back. Returns the
-- number added.
function CaptureInventory.RestoreSaved(self: Inventory, owner: any, items: { Item }): number
	local list = self._items[owner]
	if list == nil then
		list = {}
		self._items[owner] = list
	end
	local added = 0
	for _, item in items do
		local holder = self._holder[item.Uid]
		if holder == nil or holder == STORED then -- never ARCHIVED
			table.insert(list, table.clone(item))
			self._holder[item.Uid] = owner
			added += 1
		end
	end
	return added
end

-- Marks a uid as being in a chamber (a saved chamber restored on join), so it can
-- be retrieved into the inventory later but never added twice. False if another
-- player holds it.
function CaptureInventory.Claim(self: Inventory, uid: string): boolean
	local holder = self._holder[uid]
	if holder ~= nil and holder ~= STORED then
		return false
	end
	self._holder[uid] = STORED
	return true
end

-- Removes everything an owner holds (player left). The uids stay claimed (parked):
-- nobody can Add them again, but the owner's saved profile can restore them with
-- RestoreSaved / Claim when they come back.
function CaptureInventory.Clear(self: Inventory, owner: any)
	local items = self._items[owner]
	if items then
		for _, item in items do
			if self._holder[item.Uid] == owner then
				self._holder[item.Uid] = STORED
			end
		end
	end
	self._items[owner] = nil
	self._capacity[owner] = nil
end

return CaptureInventory
