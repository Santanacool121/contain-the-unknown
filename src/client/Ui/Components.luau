--!strict
-- Reusable interface pieces (Phase 6), all styled from Ui/Theme:
--
--   make(class, props, children?)   create an instance with properties
--   label / button / progressBar / chip / list / tabs
--   window(...)                     modal terminal window (header, close button, body)
--   confirm(...)                    yes / no dialog for expensive or irreversible actions
--   setIf(instance, prop, value)    write a property only when it changed
--   tween(instance, goal)           short transition, or instant with ReduceMotion
--
-- Components never talk to the server; controllers wire them to remotes. Buttons
-- are at least Theme.TouchTarget tall so they work on touch screens.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local C = Theme.Colors

local Components = {}

function Components.make(class: string, props: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(class)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local make = Components.make

-- Writes a property only when its value differs (no needless replication / redraw).
function Components.setIf(instance: Instance, property: string, value: any)
	if (instance :: any)[property] ~= value then
		(instance :: any)[property] = value
	end
end

function Components.tween(instance: Instance, goal: { [string]: any }, time: number?)
	if Theme.Settings.ReduceMotion then
		for key, value in goal do
			(instance :: any)[key] = value
		end
		return
	end
	TweenService:Create(instance, TweenInfo.new(time or Theme.TweenTime, Enum.EasingStyle.Quad), goal):Play()
end

function Components.corner(parent: Instance, radius: UDim?): UICorner
	return make("UICorner", { CornerRadius = radius or Theme.Radius, Parent = parent })
end

function Components.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	return make("UIStroke", {
		Color = color or C.Edge,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function Components.padding(parent: Instance, all: number, horizontal: number?): UIPadding
	local h = UDim.new(0, horizontal or all)
	local v = UDim.new(0, all)
	return make("UIPadding", { PaddingLeft = h, PaddingRight = h, PaddingTop = v, PaddingBottom = v, Parent = parent })
end

export type LabelProps = {
	Text: string?,
	Size: UDim2?,
	Position: UDim2?,
	TextSize: number?,
	Color: Color3?,
	Font: Enum.Font?,
	Wrap: boolean?,
	AlignX: Enum.TextXAlignment?,
	AlignY: Enum.TextYAlignment?,
	Name: string?,
	Order: number?,
	AutoY: boolean?,
}

function Components.label(parent: Instance, props: LabelProps): TextLabel
	local wrap = props.Wrap == true
	return make("TextLabel", {
		Name = props.Name or "Label",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, (props.TextSize or Theme.TextSize.Body) + 6),
		Position = props.Position or UDim2.new(),
		Font = props.Font or Theme.Fonts.Body,
		TextSize = props.TextSize or Theme.TextSize.Body,
		TextColor3 = props.Color or C.Text,
		Text = props.Text or "",
		TextWrapped = wrap,
		TextTruncate = if wrap then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,
		TextXAlignment = props.AlignX or Enum.TextXAlignment.Left,
		TextYAlignment = props.AlignY or if wrap then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
		AutomaticSize = if props.AutoY then Enum.AutomaticSize.Y else Enum.AutomaticSize.None,
		LayoutOrder = props.Order or 0,
		Parent = parent,
	})
end

export type Variant = "Primary" | "Secondary" | "Danger" | "Ghost"

local VARIANTS: { [string]: { Back: Color3, Text: Color3, Edge: Color3 } } = {
	Primary = { Back = C.AmberDim, Text = C.Text, Edge = C.Amber },
	Secondary = { Back = C.Raised, Text = C.Text, Edge = C.Edge },
	Danger = { Back = C.DangerDim, Text = C.Text, Edge = C.Danger },
	Ghost = { Back = C.Surface, Text = C.Dim, Edge = C.Edge },
}

export type Button = {
	Instance: TextButton,
	SetText: (self: Button, text: string) -> (),
	SetEnabled: (self: Button, enabled: boolean) -> (),
	SetVariant: (self: Button, variant: Variant) -> (),
	Activated: RBXScriptSignal,
}

export type ButtonProps = {
	Text: string,
	Variant: Variant?,
	Size: UDim2?,
	Position: UDim2?,
	Anchor: Vector2?,
	Name: string?,
	Order: number?,
	TextSize: number?,
}

function Components.button(parent: Instance, props: ButtonProps): Button
	local variant: Variant = props.Variant or "Secondary"
	local enabled = true
	local hovered = false
	local instance: TextButton = make("TextButton", {
		Name = props.Name or "Button",
		Size = props.Size or UDim2.fromOffset(120, Theme.TouchTarget),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.Anchor or Vector2.zero,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Font = Theme.Fonts.Strong,
		TextSize = props.TextSize or Theme.TextSize.Label,
		Text = props.Text,
		LayoutOrder = props.Order or 0,
		Parent = parent,
	})
	Components.corner(instance)
	local edge = Components.stroke(instance)

	local function paint()
		local v = VARIANTS[variant]
		local back = v.Back
		if not enabled then
			back = C.Panel
		elseif hovered then
			back = back:Lerp(C.Text, 0.08)
		end
		Components.setIf(instance, "BackgroundColor3", back)
		Components.setIf(instance, "TextColor3", if enabled then v.Text else C.Faint)
		Components.setIf(edge, "Color", if enabled then v.Edge else C.Edge)
	end
	instance.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	instance.MouseLeave:Connect(function()
		hovered = false
		paint()
	end)
	paint()

	local button = {
		Instance = instance,
		Activated = instance.Activated,
	} :: any
	function button.SetText(_self, text: string)
		Components.setIf(instance, "Text", text)
	end
	function button.SetEnabled(_self, value: boolean)
		enabled = value
		instance.Active = value
		instance.AutoButtonColor = false
		paint()
	end
	function button.SetVariant(_self, value: Variant)
		variant = value
		paint()
	end
	return button
end

export type ProgressBar = {
	Instance: Frame,
	Set: (self: ProgressBar, fraction: number, color: Color3?) -> (),
}

function Components.progressBar(parent: Instance, size: UDim2, position: UDim2?, color: Color3?): ProgressBar
	local back: Frame = make("Frame", {
		Name = "Bar",
		Size = size,
		Position = position or UDim2.new(),
		BackgroundColor3 = C.Raised,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Components.corner(back, UDim.new(0, 2))
	local fill: Frame = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = color or C.Amber,
		BorderSizePixel = 0,
		Parent = back,
	})
	Components.corner(fill, UDim.new(0, 2))
	local current = -1
	local bar = { Instance = back } :: any
	function bar.Set(_self, fraction: number, newColor: Color3?)
		local f = math.clamp(fraction, 0, 1)
		if newColor then
			Components.setIf(fill, "BackgroundColor3", newColor)
		end
		if math.abs(f - current) < 0.001 then
			return
		end
		current = f
		Components.tween(fill, { Size = UDim2.fromScale(f, 1) })
	end
	return bar
end

-- Small rounded tag ("COMMON", "DANGER 2", "FEEDING").
function Components.chip(parent: Instance, text: string, color: Color3?, order: number?): TextLabel
	local chip: TextLabel = make("TextLabel", {
		Name = "Chip",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		BackgroundColor3 = C.Raised,
		BorderSizePixel = 0,
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Small,
		TextColor3 = color or C.Text,
		Text = text,
		LayoutOrder = order or 0,
		Parent = parent,
	})
	Components.corner(chip, UDim.new(0, 11))
	Components.padding(chip, 0, 10)
	Components.stroke(chip, color or C.Edge).Transparency = 0.4
	return chip
end

-- A horizontal row that lays out its children (chips, buttons).
function Components.row(parent: Instance, height: number, gap: number?, order: number?): Frame
	local frame: Frame = make("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order or 0,
		Parent = parent,
	})
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, gap or Theme.Space.S),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = frame,
	})
	return frame
end

-- Vertical scrolling list.
function Components.list(parent: Instance, size: UDim2, position: UDim2?, gap: number?): ScrollingFrame
	local frame: ScrollingFrame = make("ScrollingFrame", {
		Name = "List",
		Size = size,
		Position = position or UDim2.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = C.EdgeLight,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	})
	make("UIListLayout", {
		Padding = UDim.new(0, gap or Theme.Space.XS),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	make("UIPadding", { PaddingRight = UDim.new(0, 6), Parent = frame })
	return frame
end

export type Tabs = {
	Instance: Frame,
	Selected: string,
	Select: (self: Tabs, name: string) -> (),
}

-- A row of tab buttons; `onSelect(name)` runs when the selection changes.
function Components.tabs(
	parent: Instance,
	names: { string },
	labels: { [string]: string },
	onSelect: (string) -> (),
	position: UDim2?
): Tabs
	local frame: ScrollingFrame = make("ScrollingFrame", {
		Name = "Tabs",
		Size = UDim2.new(1, 0, 0, Theme.TouchTarget + 4),
		Position = position or UDim2.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		Parent = parent,
	})
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, Theme.Space.XS),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	local buttons: { [string]: Button } = {}
	local tabs = { Instance = frame, Selected = names[1] } :: any
	function tabs.Select(self, name: string)
		self.Selected = name
		for n, b in buttons do
			b:SetVariant(if n == name then "Primary" else "Ghost")
		end
		onSelect(name)
	end
	for i, name in names do
		local b = Components.button(frame, {
			Text = labels[name] or string.upper(name),
			Size = UDim2.fromOffset(118, Theme.TouchTarget),
			Variant = "Ghost",
			Order = i,
			Name = name,
		})
		b.Activated:Connect(function()
			tabs:Select(name)
		end)
		buttons[name] = b
	end
	return tabs
end

export type Window = {
	Instance: Frame,
	Body: Frame,
	Title: TextLabel,
	Subtitle: TextLabel,
	Open: (self: Window) -> (),
	Close: (self: Window) -> (),
	Toggle: (self: Window) -> (),
	IsOpen: (self: Window) -> boolean,
	OnClosed: ((Window) -> ())?,
	OnOpened: ((Window) -> ())?,
}

-- A centred terminal window: header with an amber accent, title, close button and
-- a body frame. Scales with the screen (size constraint keeps it readable).
function Components.window(screen: Instance, name: string, title: string, maxSize: Vector2): Window
	local frame: Frame = make("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.94, 0.84),
		BackgroundColor3 = C.Surface,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
		Parent = screen,
	})
	Components.corner(frame)
	Components.stroke(frame, C.Edge)
	make("UISizeConstraint", { MaxSize = maxSize, Parent = frame })

	local header: Frame = make("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = C.Panel,
		BorderSizePixel = 0,
		Parent = frame,
	})
	Components.corner(header)
	make("Frame", { -- accent bar under the header
		Name = "Accent",
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.new(0, 0, 1, -2),
		BackgroundColor3 = C.Amber,
		BorderSizePixel = 0,
		Parent = header,
	})
	local titleLabel = Components.label(header, {
		Name = "Title",
		Text = title,
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Title,
		Position = UDim2.fromOffset(Theme.Space.L, 4),
		Size = UDim2.new(0.6, 0, 0, 24),
	})
	local subtitle = Components.label(header, {
		Name = "Subtitle",
		Text = "",
		TextSize = Theme.TextSize.Small,
		Color = C.Dim,
		Position = UDim2.fromOffset(Theme.Space.L, 26),
		Size = UDim2.new(0.6, 0, 0, 16),
	})
	local close = Components.button(header, {
		Name = "Close",
		Text = "CLOSE",
		Variant = "Ghost",
		Size = UDim2.fromOffset(84, 34),
		Position = UDim2.new(1, -Theme.Space.S, 0.5, -1),
		Anchor = Vector2.new(1, 0.5),
	})
	local body: Frame = make("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(Theme.Space.M, 48 + Theme.Space.S),
		Size = UDim2.new(1, -Theme.Space.M * 2, 1, -48 - Theme.Space.S - Theme.Space.M),
		Parent = frame,
	})

	local window = { Instance = frame, Body = body, Title = titleLabel, Subtitle = subtitle } :: any
	function window.Open(self)
		if frame.Visible then
			return
		end
		frame.Visible = true
		if not Theme.Settings.ReduceMotion then
			frame.Position = UDim2.fromScale(0.5, 0.55)
			Components.tween(frame, { Position = UDim2.fromScale(0.5, 0.52) })
		end
		if self.OnOpened then
			self.OnOpened(self)
		end
	end
	function window.Close(self)
		if not frame.Visible then
			return
		end
		frame.Visible = false
		if self.OnClosed then
			self.OnClosed(self)
		end
	end
	function window.Toggle(self)
		if frame.Visible then
			self:Close()
		else
			self:Open()
		end
	end
	function window.IsOpen(_self)
		return frame.Visible
	end
	close.Activated:Connect(function()
		window:Close()
	end)
	return window
end

-- Modal yes / no dialog. Calls onConfirm only if the player confirms.
function Components.confirm(
	screen: Instance,
	props: { Title: string, Text: string, ConfirmText: string?, Danger: boolean?, Height: number? },
	onConfirm: () -> ()
)
	local old = screen:FindFirstChild("ConfirmDialog")
	if old then
		old:Destroy()
	end
	local shade: TextButton = make("TextButton", { -- blocks clicks behind the dialog
		Name = "ConfirmDialog",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Backdrop,
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 20,
		Parent = screen,
	})
	local box: Frame = make("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.9, 0, 0, props.Height or 190),
		BackgroundColor3 = C.Surface,
		BorderSizePixel = 0,
		ZIndex = 21,
		Parent = shade,
	})
	make("UISizeConstraint", { MaxSize = Vector2.new(420, (props.Height or 190) + 30), Parent = box })
	Components.corner(box)
	Components.stroke(box, if props.Danger then C.Danger else C.Amber)
	Components.padding(box, Theme.Space.L)
	local title = Components.label(box, {
		Text = props.Title,
		Font = Theme.Fonts.Strong,
		TextSize = Theme.TextSize.Title,
		Color = if props.Danger then C.Danger else C.Amber,
		Size = UDim2.new(1, 0, 0, 24),
	})
	title.ZIndex = 22
	local text = Components.label(box, {
		Text = props.Text,
		Wrap = true,
		Color = C.Text,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 1, -32 - Theme.TouchTarget - Theme.Space.M),
	})
	text.ZIndex = 22
	local function close()
		shade:Destroy()
	end
	local cancel = Components.button(box, {
		Text = "CANCEL",
		Variant = "Ghost",
		Size = UDim2.new(0.5, -Theme.Space.S / 2, 0, Theme.TouchTarget),
		Position = UDim2.new(0, 0, 1, -Theme.TouchTarget),
	})
	local ok = Components.button(box, {
		Text = props.ConfirmText or "CONFIRM",
		Variant = if props.Danger then "Danger" else "Primary",
		Size = UDim2.new(0.5, -Theme.Space.S / 2, 0, Theme.TouchTarget),
		Position = UDim2.new(0.5, Theme.Space.S / 2, 1, -Theme.TouchTarget),
	})
	cancel.Instance.ZIndex = 22
	ok.Instance.ZIndex = 22
	cancel.Activated:Connect(close)
	shade.Activated:Connect(close)
	ok.Activated:Connect(function()
		close()
		onConfirm()
	end)
end

return Components
