--!strict
-- Lowest-level building block: creates anchored, locked placeholder parts.
-- Every piece of world and facility geometry goes through here so defaults
-- (anchored, smooth surfaces) are consistent.

local Theme = require(script.Parent.Parent.Theme)

export type BlockProps = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Style: Theme.Style,
	Parent: Instance,
	CanCollide: boolean?, -- false also turns off touch and raycast hits (decoration)
	CastShadow: boolean?,
	Shape: Enum.PartType?,
}

local Parts = {}

local function apply(part: BasePart, props: BlockProps)
	part.Name = props.Name or part.ClassName
	part.Anchored = true
	part.Locked = true
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Style.Color
	part.Material = props.Style.Material
	part.Transparency = props.Style.Transparency or 0
	part.Reflectance = props.Style.Reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	-- Static world: nothing uses Touched yet, and skipping touch checks is cheaper.
	part.CanTouch = false
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.CanCollide == false then
		part.CanCollide = false
		part.CanQuery = false
	end
	-- Small details (trim, bolts, screens) cast no shadow unless asked to: their
	-- shadows are barely visible and every caster costs shadow-map time (Phase 6).
	local size = part.Size
	if props.CastShadow == false or (props.CastShadow == nil and math.max(size.X, size.Y, size.Z) < 1.5) then
		part.CastShadow = false
	end
	part.Parent = props.Parent
end

function Parts.block(props: BlockProps): Part
	local part = Instance.new("Part")
	if props.Shape then
		part.Shape = props.Shape
	end
	apply(part, props)
	return part
end

-- WedgePart: rises from -Z (edge at the bottom) to +Z (full height).
function Parts.wedge(props: BlockProps): WedgePart
	local part = Instance.new("WedgePart")
	apply(part, props)
	return part
end

-- CornerWedgePart: a pyramid whose peak is above the (+X, -Z) corner.
function Parts.cornerWedge(props: BlockProps): CornerWedgePart
	local part = Instance.new("CornerWedgePart")
	apply(part, props)
	return part
end

-- Thin decorative marking lying on a surface whose top is at `cf`'s Y.
function Parts.decal(name: string, parent: Instance, cf: CFrame, sizeX: number, sizeZ: number, style: Theme.Style): Part
	return Parts.block({
		Name = name,
		Size = Vector3.new(sizeX, 0.05, sizeZ),
		CFrame = cf * CFrame.new(0, 0.025, 0),
		Style = style,
		Parent = parent,
		CanCollide = false,
		CastShadow = false,
	})
end

function Parts.model(name: string, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

function Parts.folder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

return Parts
