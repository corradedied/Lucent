-- Theme: shared colors, fonts and layout metrics. Components read values from here and
-- listen to Theme.Changed so the interface can be re-applied live (accent slider, text size...).
local import = ...
local Signal = import("Systems/Signal")

local Theme = {}
Theme.Changed = Signal.new() -- (key, value)

local values = {
	Accent = Color3.fromRGB(104, 196, 255),
	Surface = Color3.fromRGB(14, 17, 24),
	SurfaceTransparency = 0.5, -- panel body; the blurred game shows through the rest
	Text = Color3.fromRGB(240, 243, 248),
	TextMuted = Color3.fromRGB(150, 158, 174),
	Highlight = Color3.fromRGB(255, 255, 255),
	Danger = Color3.fromRGB(255, 96, 96), -- text of risky actions (Button Dangerous = true)
	HoverTransparency = 0.93, -- flat hover fill for custom elements (glass elements use the Glass* keys)
	PressTransparency = 0.88,
	StrokeColor = Color3.fromRGB(255, 255, 255),
	StrokeTransparency = 0.45, -- panel rim; a gradient fades it from the top-left corner
	DividerTransparency = 0.86,
	SheenTransparency = 0.9, -- light that pools at the top-left of every panel
	TintTransparency = 0.9, -- accent bloom in the bottom-right of every panel; 1 disables
	SpecularTransparency = 0.55, -- bright hairline along the top edge of every panel; 1 disables
	GlassTransparency = 0.92, -- tab rows, sub-tabs and option rows at rest
	GlassHoverTransparency = 0.84,
	GlassPressTransparency = 0.76,
	GlassRimTransparency = 0.6, -- 1px edge of those panes (before its fade)
	GlassSheenTransparency = 0.9, -- top-lit gradient inside those panes
	GlassInsetColor = Color3.fromRGB(0, 0, 0), -- darker wells: chips, keybind badges
	GlassInsetTransparency = 0.5,
	TextSize = 14,
	Font = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium),
	FontBold = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold),
	BlurStrength = "Heavy", -- the UIBlur behind the panels: "Light", "Medium" or "Heavy"
	BlurColor = Color3.fromRGB(255, 255, 255), -- tints what's blurred
	BlurTransparency = 0,
	BlurSize = 20, -- strength of the full-screen blur (0-56)
	BackdropColor = Color3.fromRGB(5, 7, 12), -- tint laid over the game while the menu is open
	BackdropTransparency = 0.72, -- 1 disables the tint
	DialogBackdropTransparency = 0.45, -- the dark layer behind an open Dialog (see Elements/Dialog)
	ShadowColor = Color3.fromRGB(0, 0, 0), -- drop shadow behind every panel
	ShadowTransparency = 0.55, -- 1 disables the shadows
	ShadowSize = 0.8, -- blur radius multiplier
	ShadowOffset = 8, -- pixels the shadow sits below the panel
	InsetShadowTransparency = 0.35, -- inside toggles, checkboxes, knobs, buttons, menus and dialogs
	ParticleTransparency = 0.55, -- the dust in notifications, dialogs, and the loading panel
	NotifyUrgent = Color3.fromRGB(255, 96, 96), -- notification priorities: red, orange, blue (see Systems/Notifier)
	NotifyWarning = Color3.fromRGB(255, 166, 66),
	NotifyLow = Color3.fromRGB(84, 170, 255),
	GlowTransparency = 0.55, -- glow behind the sub-tab underline and open-tab indicator; 1 disables
}

local defaults = table.clone(values)

Theme.Layout = {
	PanelWidth = 240,
	HeaderHeight = 44,
	RowHeight = 38,
	Padding = 6,
	Gap = 14, -- spacing between panels when they're first placed
	Corner = 12,
	RowCorner = 8,
	RimBleedX = 2, -- px of spare room left/right of sub-tab pages and the strip so glass rims and corners aren't clipped
	RimBleedY = 1, -- same, above/below a sub-tab page (rims are 1px)
	IconSize = 18,
	LogoSize = 40, -- default size of the core window logo
	TitleSize = 15,
	SubtitleSize = 12,
}

function Theme.Get(key)
	return values[key]
end

-- Font and FontBold are Font values (the FontFace type). An Enum.Font is still accepted and converted.
local FONT_KEYS = { Font = true, FontBold = true }

local function toFont(key, value)
	if typeof(value) == "EnumItem" and value.EnumType == Enum.Font then
		return Font.fromEnum(value :: any)
	end
	assert(typeof(value) == "Font", ("Lucent: Theme %s must be a Font (Font.new(...) or Font.fromEnum(...)), got %s"):format(key, typeof(value)))
	return value
end

function Theme.Set(key, value)
	if FONT_KEYS[key] then
		value = toFont(key, value)
	end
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
