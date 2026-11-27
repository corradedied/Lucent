-- Theme: shared colors, fonts and layout metrics. Components read values from here and
-- listen to Theme.Changed so the interface can be re-applied live (accent slider, text size...).
local import = ...
local Signal = import("Systems/Signal")

local Theme = {}
Theme.Changed = Signal.new() -- (key, value)

local values = {
	Accent = Color3.fromRGB(104, 196, 255),
	Surface = Color3.fromRGB(14, 17, 24),
	SurfaceTransparency = 0.22,
	Text = Color3.fromRGB(240, 243, 248),
	TextMuted = Color3.fromRGB(150, 158, 174),
	Highlight = Color3.fromRGB(255, 255, 255),
	HoverTransparency = 0.93,
	PressTransparency = 0.88,
	StrokeColor = Color3.fromRGB(255, 255, 255),
	StrokeTransparency = 0.86,
	DividerTransparency = 0.92,
	SheenTransparency = 0.94,
	TextSize = 14,
	Font = Enum.Font.GothamMedium,
	FontBold = Enum.Font.GothamBold,
	BlurSize = 20, -- background blur strength while the menu is open (0-56)
	BackdropColor = Color3.fromRGB(5, 7, 12), -- tint laid over the game while the menu is open
	BackdropTransparency = 0.72, -- 1 disables the tint
}

local defaults = table.clone(values)

Theme.Layout = {
	PanelWidth = 240,
	HeaderHeight = 44,
	RowHeight = 38,
	Padding = 6,
	Gap = 14, -- spacing between panels when they are first placed
	Corner = 12,
	RowCorner = 8,
	IconSize = 18,
	LogoSize = 40, -- default size of the core window logo
	TitleSize = 15,
	SubtitleSize = 12,
}

function Theme.Get(key)
	return values[key]
end

function Theme.Set(key, value)
	if values[key] == value then
		return
	end
	values[key] = value
	Theme.Changed:Fire(key, value)
end

-- Applies several keys at once: Theme.Apply({ Accent = Color3.fromRGB(255, 120, 160), TextSize = 15 }).
function Theme.Apply(overrides)
	for key, value in pairs(overrides) do
		Theme.Set(key, value)
	end
end

-- Restores every key to the value it had when the library loaded.
function Theme.Reset()
	for key, value in pairs(defaults) do
		Theme.Set(key, value)
	end
end

return Theme
