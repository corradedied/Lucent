-- Measure: how wide a line of text is in a Font (the FontFace type Lucent's theme uses).
-- TextService:GetTextSize only takes the old Enum.Font, so this uses GetTextBoundsAsync, which takes a Font.
-- Results are cached, so a repeated measurement is instant. The first one for a font can wait for it to load.
--
--	local width = Measure.Width("Hello", Theme.Get("Font"), 14)
local import = ...
local Services = import("Systems/Services")

local TextService = Services.TextService

local Measure = {}

local UNBOUNDED = 100000 -- a width no line reaches, so the text is measured on one line
local MAX_CACHED = 500

local cache = {}
local cached = 0

local function fontKey(font)
	return table.concat({ font.Family, font.Weight.Value, font.Style.Value }, "|")
end

-- The width in pixels of text on one line. Falls back to an estimate when the text can't be measured.
function Measure.Width(text, font, size)
	text = tostring(text)
	local key = fontKey(font) .. "|" .. size .. "|" .. text
	local known = cache[key]
	if known then
		return known
	end

	local ok, bounds = pcall(function()
		local params = Instance.new("GetTextBoundsParams")
		params.Text = text
		params.Font = font
		params.Size = size
		params.Width = UNBOUNDED
		return TextService:GetTextBoundsAsync(params)
	end)
	if not ok then
		return #text * size * 0.55
	end

	if cached >= MAX_CACHED then
		cache, cached = {}, 0
	end
	cache[key] = bounds.X
	cached += 1
	return bounds.X
end

return Measure
