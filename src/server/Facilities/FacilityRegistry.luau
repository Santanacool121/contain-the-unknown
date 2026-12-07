--!strict
-- Pure ownership bookkeeping: which owner holds which facility id.
-- No Roblox APIs, so it can be unit-tested outside Studio (tests/specs).
--
-- Rules:
--   * an owner holds at most one facility;
--   * a facility has at most one owner;
--   * Assign gives the lowest free id; assigning an owner twice returns the same id;
--   * Assign/Release never yield, so concurrent joins cannot race.

local FacilityRegistry = {}
FacilityRegistry.__index = FacilityRegistry

type Fields = {
	_ids: { number }, -- sorted ascending
	_ownerById: { [number]: any },
	_idByOwner: { [any]: number },
}

export type FacilityRegistry = typeof(setmetatable({} :: Fields, FacilityRegistry))

function FacilityRegistry.new(ids: { number }): FacilityRegistry
	local sorted = table.clone(ids)
	table.sort(sorted)
	local seen: { [number]: boolean } = {}
	for _, id in sorted do
		assert(typeof(id) == "number" and id % 1 == 0, "facility ids must be integers")
		assert(not seen[id], `duplicate facility id {id}`)
		seen[id] = true
	end
	return setmetatable({ _ids = sorted, _ownerById = {}, _idByOwner = {} } :: Fields, FacilityRegistry)
end

-- Returns the owner's facility id (existing or newly assigned) and whether it is new.
-- Returns nil when every facility is taken.
function FacilityRegistry.Assign(self: FacilityRegistry, owner: any): (number?, boolean)
	assert(owner ~= nil, "owner required")
	local existing = self._idByOwner[owner]
	if existing then
		return existing, false
	end
	for _, id in self._ids do
		if self._ownerById[id] == nil then
			self._ownerById[id] = owner
			self._idByOwner[owner] = id
			return id, true
		end
	end
	return nil, false
end

-- Frees the owner's facility. Returns the freed id, or nil if they had none.
function FacilityRegistry.Release(self: FacilityRegistry, owner: any): number?
	local id = self._idByOwner[owner]
	if id == nil then
		return nil
	end
	self._idByOwner[owner] = nil
	self._ownerById[id] = nil
	return id
end

function FacilityRegistry.GetId(self: FacilityRegistry, owner: any): number?
	return self._idByOwner[owner]
end

function FacilityRegistry.GetOwner(self: FacilityRegistry, id: number): any?
	return self._ownerById[id]
end

function FacilityRegistry.Has(self: FacilityRegistry, id: any): boolean
	return typeof(id) == "number" and table.find(self._ids, id) ~= nil
end

-- True only when `owner` currently holds facility `id`. Safe for untrusted ids.
function FacilityRegistry.IsOwner(self: FacilityRegistry, owner: any, id: any): boolean
	if owner == nil or typeof(id) ~= "number" then
		return false
	end
	return self._ownerById[id] == owner and self._idByOwner[owner] == id
end

function FacilityRegistry.FreeCount(self: FacilityRegistry): number
	local free = 0
	for _, id in self._ids do
		if self._ownerById[id] == nil then
			free += 1
		end
	end
	return free
end

-- Consistency check between the two maps. Returns a list of problems (empty = fine).
function FacilityRegistry.Check(self: FacilityRegistry): { string }
	local problems = {}
	for id, owner in self._ownerById do
		if self._idByOwner[owner] ~= id then
			table.insert(problems, `facility {id} owner does not map back to it`)
		end
	end
	for owner, id in self._idByOwner do
		if self._ownerById[id] ~= owner then
			table.insert(problems, `owner of facility {id} is not recorded on the facility`)
		end
	end
	return problems
end

return FacilityRegistry
