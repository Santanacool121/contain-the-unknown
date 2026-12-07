--!strict
-- Text sign: a dark metal panel with a SurfaceGui on its -Z (Front) face.
-- Returns the TextLabel so callers can change the text later (e.g. owner name).

local Parts = require(script.Parent.Parts)
local Theme = require(script.Parent.Parent.Theme)

export type SignOptions = {
	TextColor: Color3?,
	Post: number?, -- height of a supporting post under the panel (0 = wall-mounted)
	Stripe: boolean?, -- yellow stripe along the top edge
	Panel: Theme.Style?, -- panel style (default dark metal)
}

local Sign = {}

-- cf: centre of the panel; the text faces cf's -Z (LookVector).
function Sign.build(
	parent: Instance,
	name: string,
	cf: CFrame,
	width: number,
	height: number,
	text: string,
	options: SignOptions?
): (Part, TextLabel)
	local opts: SignOptions = options or {}

	local panel = Parts.block({
		Name = name,
		Size = Vector3.new(width, height, 0.4),
		CFrame = cf,
		Style = opts.Panel or Theme.Styles.MetalDark,
		Parent = parent,
	})

	if opts.Stripe ~= false then
		Parts.block({
			Name = "SignStripe",
			Size = Vector3.new(width, 0.3, 0.1),
			CFrame = cf * CFrame.new(0, height / 2 - 0.15, -0.25),
			Style = Theme.Styles.HazardYellow,
			Parent = parent,
			CanCollide = false,
			CastShadow = false,
		})
	end

	local post = opts.Post or 0
	if post > 0 then
		for _, x in { -width / 2 + 0.6, width / 2 - 0.6 } do
			Parts.block({
				Name = "SignPost",
				Size = Vector3.new(0.5, post, 0.5),
				CFrame = cf * CFrame.new(x, -height / 2 - post / 2, 0.3),
				Style = Theme.Styles.MetalDark,
				Parent = parent,
			})
		end
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Display"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.2
	gui.MaxDistance = 250
	gui.Parent = panel

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.92, 0.8)
	label.Position = UDim2.fromScale(0.04, 0.12)
	label.Font = Theme.Fonts.Sign
	label.TextScaled = true
	label.TextColor3 = opts.TextColor or Theme.SignText
	label.Text = text
	label.Parent = gui

	return panel, label
end

return Sign
