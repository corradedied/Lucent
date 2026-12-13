-- Divider: a visual separator between the elements of a tab or panel. Give it text and the line splits around
-- the fading divider line.
-- A divider has no state and no callbacks, it can only be created and destroyed.
--
--	local divider = Divider.new(tab:GetContainer(), { Text = "Movement", Margin = 6 })
--	-- or, from a tab / sub-tab: tab:AddDivider({ Text = "Movement", Margin = 6 })
--
-- Divider.new(parent, config)   config keys: Text, Margin, MarginTop, MarginBottom
--	parent        Instance the divider is parented to
--	Text          text in the middle of the divider (default nil = a plain line). RichText is enabled, like every Lucent text
--	Margin        pixels of space directly above AND below the divider (default 0)
--	MarginTop     pixels of space directly above the divider; overrides Margin (default Margin)
--	MarginBottom  pixels of space directly below the divider; overrides Margin (default Margin)
--
-- Margins are added to the container's own 4px gap between elements.
--
-- Methods: Destroy.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")

local Divider = {}
Divider.__index = Divider

local LINE_HEIGHT = 2 -- the dark groove (1px) and the bit of light under it (1px)
local PLAIN_HEIGHT = 6 -- a divider without text: the line plus a little air, before the margins
local TEXT_PADDING = 4 -- height added around the text, on top of its text size
local TEXT_GAP = 10 -- space between the text and the lines on either side of it
local MIN_LINE = 14 -- the text is cut off with "..." before a line would get shorter than this
local MAX_MARGIN = 1000

-- How the light is spread along a line, as UIGradient transparencies.
local PLAIN_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.12, 0.6),
	NumberSequenceKeypoint.new(0.3, 0.2),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.7, 0.2),
	NumberSequenceKeypoint.new(0.88, 0.6),
	NumberSequenceKeypoint.new(1, 1),
})
local HALF_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.25, 0.5),
	NumberSequenceKeypoint.new(0.6, 0.15),
	NumberSequenceKeypoint.new(1, 0),
})
-- The glint is a narrower highlight on top of that: centered on a plain line, touching the text otherwise.
local PLAIN_GLINT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.34, 1),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.66, 1),
	NumberSequenceKeypoint.new(1, 1),
})
local HALF_GLINT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.6, 1),
	NumberSequenceKeypoint.new(1, 0),
})

local function toText(text)
	if text == nil then
		return nil
	end
	text = tostring(text)
	return text ~= "" and text or nil
end

-- nil stays nil, so an unset marginTop / marginBottom can fall back to margin.
local function toMargin(value, name)
	if value == nil then
		return nil
	end
	assert(type(value) == "number", ("Lucent: a Divider %s must be a number"):format(name))
	return math.clamp(math.floor(value + 0.5), 0, MAX_MARGIN)
end

-- The height of the divider without its margins. Always even, so the 2px line sits on whole pixels.
local function bodyHeight(hasText)
	if not hasText then
		return PLAIN_HEIGHT
	end
	local height = (Theme.Get("TextSize") - 2) + TEXT_PADDING
	return math.ceil(height / 2) * 2
end

-- Everything the line is drawn with, worked out from the theme.
local function look()
	return {
		GrooveColor = Theme.Get("GlassInsetColor"),
		GrooveTransparency = math.min(1, Theme.Get("GlassInsetTransparency") + 0.05),
		LipColor = Theme.Get("Highlight"),
		LipTransparency = math.clamp(Theme.Get("DividerTransparency") - 0.16, 0, 1),
		GlintColor = Theme.Get("Accent"),
		GlintTransparency = math.min(1, Theme.Get("GlowTransparency") + 0.15), -- GlowTransparency = 1 turns the glint off
	}
end

local function set(instance, properties, animate)
	if animate then
		Animation.To(instance, "Smooth", properties)
	else
		Animation.Snap(instance, properties)
	end
end

-- One line: the groove, the light under it and the glint over both. Returns the line's frame and its three layers.
-- fade / glint are the gradients (see above); flip mirrors them for the right half of a divider with text.
local function newLine(parent, name, order, fade, glint, flip)
	local line = Instance.new("Frame")
	line.Name = name
	line.Size = UDim2.new(1, 0, 0, LINE_HEIGHT)
	line.BackgroundTransparency = 1
	line.BorderSizePixel = 0
	line.LayoutOrder = order
	line.Parent = parent

	local function layer(layerName, y, height, sequence)
		local frame = Instance.new("Frame")
		frame.Name = layerName
		frame.Size = UDim2.new(1, 0, 0, height)
		frame.Position = UDim2.fromOffset(0, y)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Parent = line

		local gradient = Instance.new("UIGradient")
		gradient.Transparency = sequence
		gradient.Rotation = flip and 180 or 0
		gradient.Parent = frame
		return frame
	end

	return line, {
		Groove = layer("Groove", 0, 1, fade),
		Lip = layer("Lip", 1, 1, fade),
		Glint = layer("Glint", 0, LINE_HEIGHT, glint),
	}
end

function Divider.new(parent, config)
	assert(typeof(parent) == "Instance", "Lucent: Divider.new expects the Instance to parent the divider to")
	if config == nil then
		config = {}
	end
	assert(type(config) == "table", "Lucent: Divider.new expects a settings table, like { Text = \"...\", Margin = 6 }")
	local text, margin, marginTop, marginBottom = config.Text, config.Margin, config.MarginTop, config.MarginBottom

	local base = toMargin(margin, "margin") or 0
	local top = toMargin(marginTop, "marginTop") or base
	local bottom = toMargin(marginBottom, "marginBottom") or base

	local self = setmetatable({}, Divider)

	self.Text = toText(text)
	self.MarginTop = top
	self.MarginBottom = bottom
	self._janitor = Janitor.new()
	self._destroyed = false
	self._lines = {} -- the layers of every line, for the theme

	-- Full width, the height follows the body plus the margins (the padding).
	local root = Instance.new("Frame")
	root.Name = "Divider"
	root.Size = UDim2.new(1, 0, 0, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.Parent = root

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, bodyHeight(self.Text ~= nil))
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Parent = root
	self._body = body

	if self.Text then
		-- line | text | line: the lines fill whatever the text has free, so they always connect evenly.
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, TEXT_GAP)
		layout.Parent = body

		local function addHalf(name, order, flip)
			local line, layers = newLine(body, name, order, HALF_FADE, HALF_GLINT, flip)
			local flex = Instance.new("UIFlexItem")
			flex.FlexMode = Enum.UIFlexMode.Fill
			flex.Parent = line
			table.insert(self._lines, layers)
		end

		addHalf("Left", 1, false)

		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.Size = UDim2.new(0, 0, 1, 0)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.RichText = true
		label.FontFace = Theme.Get("Font")
		label.Text = self.Text
		label.TextSize = Theme.Get("TextSize") - 2
		label.TextColor3 = Theme.Get("TextMuted")
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.LayoutOrder = 2
		label.Parent = body
		self._label = label

		addHalf("Right", 3, true)

		-- Long text is cut off with "..." instead of pushing the lines out of the panel.
		local limit = Instance.new("UISizeConstraint")
		limit.Parent = label
		local function fitText()
			local size = body.AbsoluteSize
			local height = body.Size.Y.Offset
			if size.X > 0 and height > 0 and size.Y > 0 then
				local width = size.X / (size.Y / height)
				limit.MaxSize = Vector2.new(math.max(0, width - 2 * (MIN_LINE + TEXT_GAP)), math.huge)
			end
		end
		self._janitor:Add(body:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitText))
		fitText()
	else
		local line, layers = newLine(body, "Line", 0, PLAIN_FADE, PLAIN_GLINT, false)
		line.AnchorPoint = Vector2.new(0, 0.5)
		line.Position = UDim2.new(0, 0, 0.5, 0)
		table.insert(self._lines, layers)
	end

	self:_applyLook(false)

	root.Parent = parent
	self.Root = root

	-- If it's destroyed externally (the tab was removed, the window was destroyed...), release the connections.
	self._janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "TextMuted" then
			if self._label then
				Animation.To(self._label, "Smooth", { TextColor3 = value })
			end
		elseif key == "Font" then
			if self._label then
				self._label.FontFace = value
			end
		elseif key == "TextSize" then
			if self._label then
				self._label.TextSize = value - 2
				Animation.To(self._body, "Smooth", { Size = UDim2.new(1, 0, 0, bodyHeight(true)) })
			end
		elseif
			key == "GlassInsetColor"
			or key == "GlassInsetTransparency"
			or key == "Highlight"
			or key == "DividerTransparency"
			or key == "Accent"
			or key == "GlowTransparency"
		then
			self:_applyLook(true)
		end
	end))

	return self
end

-- Paints the groove, the light and the glint from the theme.
function Divider:_applyLook(animate)
	local style = look()
	for _, layers in ipairs(self._lines) do
		set(layers.Groove, {
			BackgroundColor3 = style.GrooveColor,
			BackgroundTransparency = style.GrooveTransparency,
		}, animate)
		set(layers.Lip, {
			BackgroundColor3 = style.LipColor,
			BackgroundTransparency = style.LipTransparency,
		}, animate)
		set(layers.Glint, {
			BackgroundColor3 = style.GlintColor,
			BackgroundTransparency = style.GlintTransparency,
		}, animate)
	end
end

-- Stops the divider: later theme changes do nothing and its connections are dropped.
function Divider:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Cleanup()
end

function Divider:Destroy()
	if self._destroyed then
		return
	end
	self:_release()
	self.Root:Destroy()
end

return Divider
