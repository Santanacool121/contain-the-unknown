--!strict
-- Which DataStore a server uses (Phase 7E). Pure, unit-tested; DataService calls it.
--
--   Studio (any place)                         -> Development  (debug hooks live here)
--   live server, PlaceId in ProductionPlaceIds -> Production   (empty until release)
--   any other live server (the private alpha)  -> Alpha
--
-- So alpha testers never share profiles with Studio sessions (where the debug hooks
-- can grant credits), and nothing reaches Production unless its place id is listed.

export type Names = { Development: string, Alpha: string, Production: string }

local StoreChoice = {}

function StoreChoice.name(isStudio: boolean, placeId: number, names: Names, productionPlaceIds: { number }): string
	if isStudio then
		return names.Development
	end
	if table.find(productionPlaceIds, placeId) ~= nil then
		return names.Production
	end
	return names.Alpha
end

return StoreChoice
