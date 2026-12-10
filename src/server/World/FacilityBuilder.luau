--!strict
-- Builds one containment facility on a plot from a FacilityLayout table.
-- Pure construction: ownership is handled by FacilityService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage:WaitForChild("Shared").Keys)
local FacilityLayout = require(script.Parent.FacilityLayout)
local Fixtures = require(script.Parent.Fixtures)
local Hazard = require(script.Parent.Components.Hazard)
local Lights = require(script.Parent.Components.Lights)
local Parts = require(script.Parent.Components.Parts)
local Room = require(script.Parent.Components.Room)
local Sign = require(script.Parent.Components.Sign)
local Theme = require(script.Parent.Theme)
local Trim = require(script.Parent.Components.Trim)

type Layout = typeof(FacilityLayout)
type RoomDef = FacilityLayout.RoomDef
type ConnectionDef = FacilityLayout.ConnectionDef

export type BuiltFacility = {
	Model: Model,
	SignLabel: TextLabel,
	SpawnCFrame: CFrame, -- world CFrame for a character's root part
}

type Rect = { def: RoomDef, minX: number, maxX: number, minZ: number, maxZ: number }

type TrimJob = {
	Point: Vector3, -- facility space, floor level, centre of the opening
	SideWall: boolean, -- true when the wall runs along Z
	Width: number,
	Bottom: number,
	Top: number,
	Depth: number,
	Door: boolean,
	SecurityDoor: string?, -- id when this doorway is fitted for a future security door
}

local EPS = 1e-3
local TURN = CFrame.Angles(0, math.pi / 2, 0)

local FacilityBuilder = {}

local function rectOf(def: RoomDef): Rect
	return {
		def = def,
		minX = def.Center.X - def.Size.X / 2,
		maxX = def.Center.X + def.Size.X / 2,
		minZ = def.Center.Y - def.Size.Y / 2,
		maxZ = def.Center.Y + def.Size.Y / 2,
	}
end

-- Works out which walls two touching rooms share and where the opening goes.
-- Returns side + offset for each room, and the opening's centre in facility space.
local function resolveConnection(a: Rect, b: Rect, conn: ConnectionDef, t: number)
	local offset = conn.Offset or 0
	local function check(lo: number, hi: number, along: number)
		if hi - lo < conn.Width + t * 2 then
			error(`Rooms {conn.A} and {conn.B} share too little wall for a {conn.Width}-stud {conn.Kind}`)
		end
		if along - conn.Width / 2 < lo + t - EPS or along + conn.Width / 2 > hi - t + EPS then
			error(`{conn.Kind} between {conn.A} and {conn.B} runs past the shared wall (Offset {offset})`)
		end
	end

	if math.abs(a.maxX - b.minX) < EPS or math.abs(a.minX - b.maxX) < EPS then
		local aFirst = math.abs(a.maxX - b.minX) < EPS
		local lo, hi = math.max(a.minZ, b.minZ), math.min(a.maxZ, b.maxZ)
		local along = (lo + hi) / 2 + offset
		check(lo, hi, along)
		return {
			SideA = if aFirst then "Right" else "Left",
			SideB = if aFirst then "Left" else "Right",
			OffsetA = along - a.def.Center.Y,
			OffsetB = along - b.def.Center.Y,
			Point = Vector3.new(if aFirst then a.maxX else a.minX, 0, along),
			SideWall = true,
		}
	elseif math.abs(a.maxZ - b.minZ) < EPS or math.abs(a.minZ - b.maxZ) < EPS then
		local aFirst = math.abs(a.maxZ - b.minZ) < EPS
		local lo, hi = math.max(a.minX, b.minX), math.min(a.maxX, b.maxX)
		local along = (lo + hi) / 2 + offset
		check(lo, hi, along)
		return {
			SideA = if aFirst then "Back" else "Front",
			SideB = if aFirst then "Front" else "Back",
			OffsetA = along - a.def.Center.X,
			OffsetB = along - b.def.Center.X,
			Point = Vector3.new(along, 0, if aFirst then a.maxZ else a.minZ),
			SideWall = false,
		}
	end
	error(`Rooms {conn.A} and {conn.B} do not share a wall`)
end

-- Placeholder for a future owner-controlled security door: an invisible,
-- non-blocking panel in the doorway that records the door state. Visitors can
-- walk through; FacilityService owns the state (see docs/ARCHITECTURE.md).
local function buildSecurityDoorSlot(model: Model, cf: CFrame, doorId: string, width: number, height: number)
	local folder = model:FindFirstChild("SecurityDoors") or Parts.folder("SecurityDoors", model)
	if folder:FindFirstChild(doorId) then
		error(`Duplicate security door id "{doorId}"`)
	end
	local panel = Parts.block({
		Name = doorId,
		Size = Vector3.new(width - 1.2, height - 0.6, 0.4),
		CFrame = cf * CFrame.new(0, (height - 0.6) / 2, 0),
		Style = Theme.Styles.MetalDark,
		Parent = folder,
		CanCollide = false,
		CastShadow = false,
	})
	panel.Transparency = 1
	panel:SetAttribute(Keys.Attributes.DoorId, doorId)
	panel:SetAttribute(Keys.Attributes.Locked, false)
	panel:AddTag(Keys.Tags.SecurityDoor)
end

local function buildRooms(model: Model, base: CFrame, layout: Layout)
	local t = layout.WallThickness
	local rects: { [string]: Rect } = {}
	local openings: { [string]: { Room.RoomOpening } } = {}
	for _, def in layout.Rooms do
		if rects[def.Name] then
			error(`Duplicate room name "{def.Name}"`)
		end
		rects[def.Name] = rectOf(def)
		openings[def.Name] = {}
	end

	local trims: { TrimJob } = {}

	for _, conn in layout.Connections do
		local a, b = rects[conn.A], rects[conn.B]
		if a == nil or b == nil then
			error(`Connection refers to unknown room {if a == nil then conn.A else conn.B}`)
		end
		local r = resolveConnection(a, b, conn, t)
		local isDoor = conn.Kind == "Door"
		local bottom = if isDoor then 0 else conn.Bottom or 3
		local top = if isDoor then layout.DoorHeight else conn.Top or 10
		local fill = if isDoor then nil else Theme.Styles.ContainmentGlass
		table.insert(
			openings[conn.A],
			{ Side = r.SideA, Offset = r.OffsetA, Width = conn.Width, Bottom = bottom, Top = top, Fill = fill }
		)
		table.insert(
			openings[conn.B],
			{ Side = r.SideB, Offset = r.OffsetB, Width = conn.Width, Bottom = bottom, Top = top, Fill = fill }
		)
		table.insert(trims, {
			Point = r.Point,
			SideWall = r.SideWall,
			Width = conn.Width,
			Bottom = bottom,
			Top = top,
			Depth = t * 2,
			Door = isDoor,
		})
	end

	for _, def in layout.Rooms do
		for _, door in def.ExteriorDoors or {} do
			table.insert(
				openings[def.Name],
				{ Side = door.Side, Offset = door.Offset, Width = door.Width, Bottom = 0, Top = layout.DoorHeight }
			)
			local size = Vector3.new(def.Size.X, layout.RoomHeight, def.Size.Y)
			local wall = Room.wallCenter(size, t, door.Side)
			local sideWall = Room.isSideWall(door.Side)
			local center = Vector3.new(def.Center.X, 0, def.Center.Y) + wall
			table.insert(trims, {
				Point = center + (if sideWall then Vector3.new(0, 0, door.Offset) else Vector3.new(door.Offset, 0, 0)),
				SideWall = sideWall,
				Width = door.Width,
				Bottom = 0,
				Top = layout.DoorHeight,
				Depth = t,
				Door = true,
				SecurityDoor = door.SecurityDoor,
			})
		end
	end

	local roomsFolder = Parts.model("Rooms", model)
	for _, def in layout.Rooms do
		local size = Vector3.new(def.Size.X, layout.RoomHeight, def.Size.Y)
		local cf = base * CFrame.new(def.Center.X, 0, def.Center.Y)
		local roomModel = Room.build(roomsFolder, cf, {
			Name = def.Name,
			Size = size,
			WallThickness = t,
			WallStyle = Theme.style(def.WallStyle or layout.DefaultWallStyle),
			FloorStyle = Theme.style(def.FloorStyle or layout.DefaultFloorStyle),
			Lights = def.Lights,
			ColdLights = def.ColdLights,
		}, openings[def.Name])
		roomModel:SetAttribute(Keys.Attributes.RoomType, def.Type)

		local fixture = Fixtures[def.Type]
		if fixture then
			fixture(roomModel, cf, size, def)
		end
	end

	local trimModel = Parts.model("Trim", model)
	for _, job in trims do
		local cf = base * CFrame.new(job.Point) * (if job.SideWall then TURN else CFrame.identity)
		if job.Door then
			Trim.door(trimModel, cf, job.Width, job.Top, job.Depth, Room.FLOOR_TOP)
			if job.SecurityDoor then
				buildSecurityDoorSlot(model, cf, job.SecurityDoor, job.Width, job.Top)
			end
		else
			Trim.frame(trimModel, cf, job.Width, job.Bottom, job.Top, job.Depth)
		end
	end
end

local function buildGrounds(model: Model, base: CFrame, layout: Layout): TextLabel
	local plotD = layout.PlotSize.Y
	local grounds = Parts.model("Grounds", model)

	-- Driveway from the plot's front edge to the front of the building.
	local frontZ = math.huge
	for _, def in layout.Rooms do
		frontZ = math.min(frontZ, def.Center.Y - def.Size.Y / 2)
	end
	local driveLength = frontZ - -plotD / 2
	if driveLength > 0 then
		local mid = -plotD / 2 + driveLength / 2
		Parts.decal(
			"Driveway",
			grounds,
			base * CFrame.new(0, 0, mid),
			layout.Driveway.Width,
			driveLength,
			Theme.Styles.Asphalt
		)
		Hazard.floorStripes(grounds, base * CFrame.new(0, 0.05, frontZ - 2), layout.Driveway.Width, 2.5, 1.4)
	end

	-- Reserved expansion slots: outlined, labelled, otherwise empty.
	local slots = Parts.folder("ExpansionSlots", model)
	for _, slot in layout.ExpansionSlots do
		local cf = base * CFrame.new(slot.Center.X, 0, slot.Center.Y)
		local marker = Parts.block({
			Name = slot.Name,
			Size = Vector3.new(slot.Size.X, 0.2, slot.Size.Y),
			CFrame = cf * CFrame.new(0, 0.1, 0),
			Style = Theme.Styles.Ground,
			Parent = slots,
			CanCollide = false,
			CastShadow = false,
		})
		marker.Transparency = 1
		marker:SetAttribute("SlotName", slot.Name)
		marker:AddTag(Keys.Tags.ExpansionSlot)
		Hazard.lineBorder(grounds, cf, slot.Size.X, slot.Size.Y, 0.8)
		Sign.build(
			grounds,
			"ExpansionSign",
			if slot.SignOffset
				then cf * CFrame.new(slot.SignOffset.X, 2.4, slot.SignOffset.Y)
				else cf * CFrame.new(0, 2.4, -slot.Size.Y / 2 + 1.5),
			math.min(10, slot.Size.X - 2),
			1.8,
			"EXPANSION BAY\nRESERVED",
			{ Post = 1.5 }
		)
	end

	for _, pos in layout.Lamps do
		Lights.streetLamp(grounds, base * CFrame.new(pos.X, 0, pos.Y), 14, false) -- yard lamps: no shadows (mobile)
	end

	local s = layout.Sign
	local _, label = Sign.build(
		grounds,
		"OwnerSign",
		base * CFrame.new(s.Center.X, s.Post + s.Height / 2, s.Center.Y),
		s.Width,
		s.Height,
		"",
		{ Post = s.Post }
	)
	return label
end

-- plotCF: centre of the plot at ground level, with -Z (LookVector) facing the avenue.
function FacilityBuilder.build(plotId: number, plotCF: CFrame, parent: Instance, layout: Layout?): BuiltFacility
	local L: Layout = layout or FacilityLayout
	local model = Instance.new("Model")
	model.Name = string.format("Facility_%02d", plotId)
	model:SetAttribute(Keys.Attributes.PlotId, plotId)
	model:SetAttribute(Keys.Attributes.OwnerUserId, 0)
	model:SetAttribute(Keys.Attributes.OwnerName, "")

	local pad = Parts.block({
		Name = "Pad",
		Size = Vector3.new(L.PlotSize.X, 1, L.PlotSize.Y),
		CFrame = plotCF * CFrame.new(0, L.PadTop - 0.5, 0),
		Style = Theme.Styles.ConcreteDark,
		Parent = model,
	})
	model.PrimaryPart = pad

	local base = plotCF * CFrame.new(0, L.PadTop, 0)
	Hazard.lineBorder(model, base, L.PlotSize.X, L.PlotSize.Y, 0.8)

	buildRooms(model, base, L)
	local label = buildGrounds(model, base, L)

	local spawn = L.Spawn
	local spawnCFrame = base
		* CFrame.lookAt(
			Vector3.new(spawn.Position.X, 3.5, spawn.Position.Y),
			Vector3.new(spawn.LookAt.X, 3.5, spawn.LookAt.Y)
		)

	-- Parent last so the finished facility replicates in one go.
	model:AddTag(Keys.Tags.Facility)
	model.Parent = parent

	return { Model = model, SignLabel = label, SpawnCFrame = spawnCFrame }
end

-- Builds an expansion containment chamber (FacilityLayout.ExpansionChambers[slotId])
-- into an existing facility, in its expansion bay. Returns the room model, or nil
-- if that slot is not in the layout or is already built.
function FacilityBuilder.buildExpansionChamber(facility: Model, plotCF: CFrame, slotId: string, layout: Layout?): Model?
	local L: Layout = layout or FacilityLayout
	local def = (L :: any).ExpansionChambers and (L :: any).ExpansionChambers[slotId]
	local rooms = facility:FindFirstChild("Rooms")
	if def == nil or rooms == nil or rooms:FindFirstChild(def.Name) then
		return nil
	end
	local base = plotCF * CFrame.new(0, L.PadTop, 0)
	local t = L.WallThickness
	local size = Vector3.new(def.Size.X, L.RoomHeight, def.Size.Y)
	-- Phase 7E: Turn = quarter turns; everything below is built in the room's frame.
	local cf = base * CFrame.new(def.Center.X, 0, def.Center.Y) * CFrame.Angles(0, (def.Turn or 0) * math.pi / 2, 0)
	local openings: { Room.RoomOpening } = {}
	local trimModel = facility:FindFirstChild("Trim") or Parts.model("Trim", facility)
	for _, door in def.ExteriorDoors or {} do
		table.insert(
			openings,
			{ Side = door.Side, Offset = door.Offset, Width = door.Width, Bottom = 0, Top = L.DoorHeight }
		)
		local wall = Room.wallCenter(size, t, door.Side)
		local sideWall = Room.isSideWall(door.Side)
		local point = wall + (if sideWall then Vector3.new(0, 0, door.Offset) else Vector3.new(door.Offset, 0, 0))
		local trimCF = cf * CFrame.new(point) * (if sideWall then TURN else CFrame.identity)
		Trim.door(trimModel, trimCF, door.Width, L.DoorHeight, t, Room.FLOOR_TOP)
	end
	local roomModel = Room.build(rooms, cf, {
		Name = def.Name,
		Size = size,
		WallThickness = t,
		WallStyle = Theme.style(def.WallStyle or L.DefaultWallStyle),
		FloorStyle = Theme.style(def.FloorStyle or L.DefaultFloorStyle),
		Lights = def.Lights,
		ColdLights = def.ColdLights,
	}, openings)
	roomModel:SetAttribute(Keys.Attributes.RoomType, def.Type)
	roomModel:SetAttribute(Keys.Attributes.Expansion, true)
	local fixture = Fixtures[def.Type]
	if fixture then
		fixture(roomModel, cf, size, def)
	end
	return roomModel
end

return FacilityBuilder
