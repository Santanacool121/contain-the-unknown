--!strict
-- The visual language of the interface (Phase 6): an industrial research terminal.
-- Dark charcoal surfaces, muted metal edges, white body text, amber for focus and
-- values, and red only for danger. Every UI module takes its colours, fonts and
-- spacing from here.
--
-- Player settings that change presentation (saved in the profile, applied by
-- ProfileController) also live here so every component can read them:
--   ReduceMotion  no slide / fade animations (instant changes)
--   ShowHints     tutorial and objective hints
--   HudScale      multiplier on the responsive HUD scale (0.8 - 1.3)

local rgb = Color3.fromRGB

local Theme = {}

Theme.Colors = table.freeze({
	Backdrop = rgb(8, 9, 10), -- behind modal windows
	Surface = rgb(20, 21, 23), -- window background
	Panel = rgb(27, 28, 31), -- cards, rows
	Raised = rgb(37, 39, 43), -- buttons, selected rows
	Hover = rgb(48, 50, 55),
	Edge = rgb(64, 67, 72), -- muted metal outline
	EdgeLight = rgb(92, 96, 102),
	Text = rgb(236, 234, 228),
	Dim = rgb(150, 152, 156),
	Faint = rgb(98, 100, 104),
	Amber = rgb(232, 168, 46),
	AmberDim = rgb(128, 94, 34),
	Good = rgb(132, 204, 128),
	Info = rgb(120, 180, 214),
	Warn = rgb(232, 168, 46),
	Danger = rgb(226, 72, 58),
	DangerDim = rgb(96, 30, 26),
	Classified = rgb(72, 74, 78),
})

Theme.Fonts = table.freeze({
	Body = Enum.Font.GothamMedium,
	Strong = Enum.Font.GothamBold,
	Mono = Enum.Font.RobotoMono, -- numbers and technical readouts
})

Theme.TextSize = table.freeze({
	Small = 12,
	Label = 13,
	Body = 14,
	Title = 18,
	Value = 20,
	Large = 24,
})

Theme.Space = table.freeze({
	XS = 4,
	S = 8,
	M = 12,
	L = 16,
	XL = 24,
})

Theme.Radius = UDim.new(0, 4)
Theme.TweenTime = 0.15

-- Minimum touch target (about 44 px on phones).
Theme.TouchTarget = 40

-- Purchases at or above this price ask for confirmation.
Theme.ConfirmAbove = 5000

Theme.Settings = {
	ReduceMotion = false,
	ShowHints = true,
	HudScale = 1,
}

local changed = Instance.new("BindableEvent")
Theme.SettingsChanged = changed.Event

-- Applies settings from the server (validated there). Fires SettingsChanged.
function Theme.applySettings(settings: { [string]: any })
	if typeof(settings.ReduceMotion) == "boolean" then
		Theme.Settings.ReduceMotion = settings.ReduceMotion
	end
	if typeof(settings.ShowHints) == "boolean" then
		Theme.Settings.ShowHints = settings.ShowHints
	end
	if typeof(settings.HudScale) == "number" then
		Theme.Settings.HudScale = math.clamp(settings.HudScale, 0.8, 1.3)
	end
	changed:Fire(Theme.Settings)
end

-- Colour of a chamber stability status.
Theme.Status = table.freeze({
	Secure = rgb(132, 204, 128),
	Stable = rgb(120, 180, 214),
	Warning = rgb(232, 168, 46),
	Critical = rgb(236, 120, 52),
	Breach = rgb(226, 72, 58),
	Empty = rgb(98, 100, 104),
})

-- "12,345"
function Theme.number(n: number): string
	local s = tostring(math.floor(n))
	local negative = string.sub(s, 1, 1) == "-"
	if negative then
		s = string.sub(s, 2)
	end
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return (if negative then "-" else "") .. out
end

return Theme
