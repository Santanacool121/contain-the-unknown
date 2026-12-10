--!strict
-- Builds the hub world and sets the atmosphere when the server starts.
-- Facilities on the plots are built and owned by FacilityService.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Logger = require(Shared.Logger)

local WorldFolder = script.Parent.Parent.World
local FacilityLayout = require(WorldFolder.FacilityLayout)
local LayoutValidator = require(WorldFolder.LayoutValidator)
local MineBuilder = require(WorldFolder.MineBuilder)
local MineLayout = require(WorldFolder.MineLayout)
local SiteZeroBuilder = require(WorldFolder.SiteZeroBuilder)
local SiteZeroLayout = require(WorldFolder.SiteZeroLayout)
local WorldBuilder = require(WorldFolder.WorldBuilder)
local WorldLayout = require(WorldFolder.WorldLayout)
local ZoneBuilder = require(WorldFolder.ZoneBuilder)
local ZoneLayout = require(WorldFolder.ZoneLayout)

local log = Logger.new("WorldService")

local WorldService = {
	Priority = 10, -- after NetService, before FacilityService
}

local built: WorldBuilder.BuiltWorld
local zone: ZoneBuilder.BuiltZone
local zones: { ZoneBuilder.BuiltZone } = {}

-- The Studio Baseplate template ships a baseplate and a spawn; they would sit
-- inside our ground and spawn players in the wrong place.
local function removeTemplateObjects()
	local removed = {}
	for _, child in workspace:GetChildren() do
		if (child.Name == "Baseplate" and child:IsA("BasePart")) or child:IsA("SpawnLocation") then
			table.insert(removed, child.Name)
			child:Destroy()
		end
	end
	if #removed > 0 then
		log:Info("Removed template objects:", table.concat(removed, ", "))
	end
end

local function applyLighting()
	for key, value in WorldLayout.Lighting do
		local ok, err = pcall(function()
			(Lighting :: any)[key] = value
		end)
		if not ok then
			log:Warn(`Could not set Lighting.{key}: {err}`)
		end
	end

	-- Replace any existing effects of the kinds we manage, so there is exactly one of each.
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") or child:IsA("ColorCorrectionEffect") or child:IsA("BloomEffect") then
			child:Destroy()
		end
	end

	local function make(className: string, name: string, props: { [string]: any })
		local instance = Instance.new(className)
		instance.Name = name
		for key, value in props do
			(instance :: any)[key] = value
		end
		instance.Parent = Lighting
	end
	make("Atmosphere", "CTU_Atmosphere", WorldLayout.Atmosphere)
	make("ColorCorrectionEffect", "CTU_ColorCorrection", WorldLayout.ColorCorrection)
	make("BloomEffect", "CTU_Bloom", WorldLayout.Bloom)
end

-- Sanity checks on the layout tables (World/LayoutValidator). Problems are logged, not fatal.
local function validateLayout()
	for _, message in LayoutValidator.check(WorldLayout, FacilityLayout, Config.MAX_PLAYERS) do
		log:Error("Layout: " .. message)
	end
	for _, message in LayoutValidator.checkZone(ZoneLayout) do
		log:Error("Zone layout: " .. message)
	end
	for _, message in LayoutValidator.checkMine(MineLayout) do
		log:Error("Mine layout: " .. message)
	end
	for _, message in LayoutValidator.checkMine(SiteZeroLayout) do
		log:Error("Site Zero layout: " .. message)
	end
end

function WorldService:Init()
	local startTime = os.clock()
	removeTemplateObjects()
	applyLighting()
	validateLayout()
	built = WorldBuilder.build(FacilityLayout.PlotSize.X)
	local zoneFolder = Instance.new("Folder")
	zoneFolder.Name = "Zones"
	zoneFolder.Parent = built.Folder
	zone = ZoneBuilder.build(zoneFolder)
	local mines = MineBuilder.build(zoneFolder)
	MineBuilder.buildHubLift(built.Folder)
	local siteZero = SiteZeroBuilder.build(zoneFolder)
	SiteZeroBuilder.buildHubLift(built.Folder)
	zones = { zone, mines, siteZero }
	if not workspace.StreamingEnabled then
		log:Warn("Workspace.StreamingEnabled is off; turn it on for mobile performance")
	end
	log:Info(
		string.format(
			"World built in %.0f ms (%d plots, zones %s %d points, %s %d points, %s %d points)",
			(os.clock() - startTime) * 1000,
			#built.Plots,
			zone.Name,
			#zone.SpawnPoints,
			mines.Name,
			#mines.SpawnPoints,
			siteZero.Name,
			#siteZero.SpawnPoints
		)
	)
end

-- Plot ids and CFrames (front facing the avenue), in layout order.
function WorldService:GetPlots(): { WorldBuilder.Plot }
	return table.clone(built.Plots)
end

function WorldService:GetFacilitiesFolder(): Folder
	return built.Facilities
end

-- The Blackwood Exclusion Zone: bounds, safe zone and hidden spawn points.
function WorldService:GetZone(): ZoneBuilder.BuiltZone
	return zone
end

-- Every exploration zone, Blackwood first (Phase 7B adds The Hollow Mines).
function WorldService:GetZones(): { ZoneBuilder.BuiltZone }
	return table.clone(zones)
end

function WorldService:GetZoneByName(name: string): ZoneBuilder.BuiltZone?
	for _, z in zones do
		if z.Name == name then
			return z
		end
	end
	return nil
end

function WorldService:GetSpawnLocation(): SpawnLocation
	return built.SpawnLocation
end

return WorldService
