-- Slider: a glass row with a name, the current value and a line you drag to change it.
--
--	local slider = tab:AddSlider({
--		Name = "Sensitivity",
--		Default = 50,
--		Min = 0,
--		Max = 100,
--		Suffix = "%",
--		Callback = function(value) print("now", value) end,
--	})
--	slider:OnChanged(function(value) print("changed", value) end)
--	-- or, from anywhere: Slider.new(parent, config)
--
-- Config:
--	Name             the title (RichText is enabled; hidden when Compact is true)     default "Slider"
--	Default          the starting value (doesn't fire callbacks)                     default 0
--	Min, Max         the lowest and highest selectable value                          default 0 and 100
--	Rounding         decimal places the value keeps                                   default 0
--	Step             how far each drag moves the value, e.g. 2, 5, 10. When (Max - Min) is not a multiple of Step the
--	                 slider could never reach Max, so Lucent warns and drops Step.    default nil
--	Prefix, Suffix   text drawn before / after the number ("$", "%", " studs")        default ""
--	Compact          hide the name and show only the value                            default false
--	HideMax          show "52" instead of "52/100"                                    default false
--	Callback         called with the value when it changes                            default function() end
--	Tooltip          text shown while hovering                                        default nil
--	DisabledTooltip  text shown while hovering a disabled slider                      default nil
--	AllowInput       double click the value text to type an exact value                   default false
--	AllowOutOfRange  typed values (AllowInput) may go below Min or above Max          default false
--	Disabled         ignores input and dims the slider                                default false
--	Visible          whether the slider is shown                                      default true
--
-- Methods: SetValue(value, options), SetName(name), SetMin(min), SetMax(max), SetDisabled(disabled), SetVisible(visible),
-- SetPrefix(text), SetSuffix(text), OnChanged(callback), Destroy(). slider.Value is the current value.
-- SetValue fires the callbacks when the value changes; pass { Callback = false } as the second argument to change it silently.
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")

local UserInputService = Services.UserInputService

local Slider = {}
Slider.__index = Slider
Slider._dependencyKind = "Slider" -- can be the source of a DependencyBox condition

local HEIGHT, COMPACT_HEIGHT = 44, 32
local SIDE = 10
local TRACK_THICKNESS = 4
local KNOB, KNOB_HOVER, KNOB_DRAG = 12, 14, 16
local COMPACT_VALUE_WIDTH = 72
local DIM = 0.55

local function toNumber(value, fallback)
	local number = tonumber(value)
	if number == nil or number ~= number or number == math.huge or number == -math.huge then
		return fallback
	end
	return number
end

local function round(number, places)
	local scale = 10 ^ places
	return math.floor(number * scale + 0.5) / scale
end

function Slider:_range()
	return self.Max - self.Min
end

-- Is Max reachable from Min in whole Steps? If not, warn and drop the Step.
function Slider:_checkStep()
	local step = self.Step
	if step == nil then
		return
	end
	local count = self:_range() / step
	if step <= 0 or math.abs(count - math.floor(count + 0.5)) > 1e-6 then
		warn(("[Lucent] Slider '%s': Step %s cannot reach Max %s from Min %s (the range %s is not a multiple of it), so Step was removed."):format(
			self.Name,
			tostring(step),
			tostring(self.Max),
			tostring(self.Min),
			tostring(self:_range())
		))
		self.Step = nil
	end
end

-- Rounds a value to Step and Rounding (it's not clamped).
function Slider:_snap(value)
	if self.Step then
		value = self.Min + math.floor((value - self.Min) / self.Step + 0.5) * self.Step
	end
	return round(value, self.Rounding)
end

function Slider:_clamp(value)
	return math.clamp(value, self.Min, self.Max)
end

function Slider:_format(value)
	return string.format("%." .. self.Rounding .. "f", value)
end

function Slider:_valueText()
	local text = self.Prefix .. self:_format(self.Value) .. self.Suffix
	if not self.HideMax then
		text ..= "/" .. self.Prefix .. self:_format(self.Max) .. self.Suffix
	end
	return text
end

function Slider:_fraction()
	local range = self:_range()
	if range <= 0 then
		return 0
	end
	return math.clamp((self.Value - self.Min) / range, 0, 1)
end

function Slider:_accent()
	return Theme.Get("Accent")
end

-- Moves the fill and the dot, and rewrites the value text.
function Slider:_render(animate)
	local fraction = self:_fraction()
	local function set(instance, info, properties)
		if animate then
			Animation.To(instance, info, properties)
		else
			Animation.Snap(instance, properties)
		end
	end
	set(self._fill, "Fast", { Size = UDim2.fromScale(fraction, 1) })
	set(self._knob, "Fast", { Position = UDim2.new(fraction, 0, 0.5, 0) })
	self._valueLabel.Text = self:_valueText()
	self:_fit()
end

-- Prevents the name from going under the value text.
function Slider:_fit()
	if self.Compact then
		return
	end
	local valueWidth = self._valueLabel.AbsoluteSize.X
	self._label.Size = UDim2.new(1, -(SIDE * 2 + valueWidth + 8), 0, 16)
end

function Slider:_knobSize()
	if self._dragging then
		return KNOB_DRAG
	elseif self._hover and not self.Disabled then
		return KNOB_HOVER
	end
	return KNOB
end

function Slider:_updateKnob()
	local size = self:_knobSize()
	Animation.To(self._knob, "Fast", { Size = UDim2.fromOffset(size, size) })
end

-- Applies a new value. Returns true when it changed.
function Slider:_apply(value, fire, animate)
	if self.Value == value then
		return false
	end
	self.Value = value
	self:_render(animate ~= false)
	if fire then
		self.Changed:Fire(value)
	end
	return true
end

function Slider:_dragTo(x)
	local track = self._track
	local width = track.AbsoluteSize.X
	if width <= 0 then
		return
	end
	local fraction = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
	local value = self:_snap(self.Min + fraction * self:_range())
	self:_apply(self:_clamp(value), true)
end

function Slider:_stopDrag()
	if not self._dragging then
		return
	end
	self._dragging = false
	if self._dragConnections then
		for _, connection in ipairs(self._dragConnections) do
			connection:Disconnect()
		end
		self._dragConnections = nil
	end
	self:_updateKnob()
	if not self._hover then
		self._glass:SetHover(false)
	end
end

function Slider:_startDrag(position)
	if self.Disabled or self._dragging then
		return
	end
	self._dragging = true
	self:_closeInput(false)
	self:_updateKnob()
	self:_dragTo(position.X)
	self._dragConnections = {
		UserInputService.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				self:_dragTo(input.Position.X)
			end
		end),
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				self:_stopDrag()
			end
		end),
	}
end

-- Typed input (AllowInput): double clicking the value text puts a text box where the value is.
function Slider:_openInput()
	if self.Disabled or self._inputOpen or not self.AllowInput then
		return
	end
	self._inputOpen = true
	local box = self._input
	box.Text = self:_format(self.Value)
	box.Visible = true
	self._valueLabel.Visible = false
	box:CaptureFocus()
	task.defer(function()
		if box:IsFocused() then
			box.CursorPosition = #box.Text + 1
			box.SelectionStart = 1
		end
	end)
end

function Slider:_closeInput(commit)
	if not self._inputOpen then
		return
	end
	self._inputOpen = false
	local box = self._input
	local text = box.Text
	box.Visible = false
	self._valueLabel.Visible = true
	if box:IsFocused() then
		box:ReleaseFocus()
	end
	if commit then
		local number = tonumber(text)
		if number then
			self:SetValue(number)
		end
	end
end

function Slider.new(parent, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a Slider takes a configuration table, e.g. { Name = \"...\", Min = 0, Max = 100 }")
	assert(typeof(parent) == "Instance", "Lucent: Slider.new expects the Instance to parent the slider to")

	local self = setmetatable({}, Slider)
	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Name = name == nil and "Slider" or tostring(name)
	self.Min = toNumber(config.Min, 0)
	self.Max = toNumber(config.Max, 100)
	if self.Max < self.Min then
		self.Min, self.Max = self.Max, self.Min
	end
	self.Rounding = math.max(0, math.floor(toNumber(config.Rounding, 0)))
	self.Step = toNumber(config.Step, nil)
	self.Prefix = config.Prefix == nil and "" or tostring(config.Prefix)
	self.Suffix = config.Suffix == nil and "" or tostring(config.Suffix)
	self.Compact = config.Compact == true
	self.HideMax = config.HideMax == true
	self.Tooltip = config.Tooltip
	self.DisabledTooltip = config.DisabledTooltip
	self.AllowInput = config.AllowInput == true
	self.AllowOutOfRange = config.AllowOutOfRange == true
	self.Disabled = config.Disabled == true
	self.Visible = config.Visible ~= false
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._destroyed = false
	self._hover = false
	self._dragging = false
	self._inputOpen = false
	self._lastValueClick = nil
	self._visibleToken = 0
	self:_checkStep()
	self.Value = self:_clamp(self:_snap(toNumber(config.Default, 0)))

	local height = self.Compact and COMPACT_HEIGHT or HEIGHT
	self.Height = height
	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY

	-- Root: the slot in the container. Its height collapses when the slider is hidden.
	local root = Instance.new("Frame")
	root.Name = "Slider"
	root.Size = UDim2.new(1, 0, 0, self.Visible and height or 0)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = self.Visible
	root.Parent = parent
	self.Root = root

	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.Position = UDim2.fromOffset(-bleedX, -bleedY)
	fade.Size = UDim2.new(1, bleedX * 2, 1, bleedY * 2)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.GroupTransparency = self.Visible and 0 or 1
	fade.Parent = root
	self._fade = fade

	local surface = Instance.new("TextButton")
	surface.Name = "Surface"
	surface.Position = UDim2.fromOffset(bleedX, bleedY)
	surface.Size = UDim2.new(1, -bleedX * 2, 1, -bleedY * 2)
	surface.AutoButtonColor = false
	surface.BorderSizePixel = 0
	surface.Text = ""
	surface.Parent = fade
	self.Instance = surface

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = surface
	self._glass = self._janitor:Add(Glass.Apply(surface))

	local content = Instance.new("CanvasGroup") -- dims when disabled
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.GroupTransparency = self.Disabled and DIM or 0
	content.ZIndex = 2
	content.Active = false
	content.Parent = surface
	self._content = content

	-- name (top left) and value (top right); in Compact mode only the value, on the left of the track
	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.Position = UDim2.fromOffset(SIDE, 6)
	label.Size = UDim2.new(1, -(SIDE * 2), 0, 16)
	label.BackgroundTransparency = 1
	label.RichText = true
	label.FontFace = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = Theme.Get("Text")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = self.Name
	label.Visible = not self.Compact
	label.Parent = content
	self._label = label

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.BackgroundTransparency = 1
	valueLabel.FontFace = Theme.Get("Font")
	valueLabel.TextSize = Theme.Get("TextSize")
	valueLabel.TextColor3 = Theme.Get("TextMuted")
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	if self.Compact then
		valueLabel.AnchorPoint = Vector2.new(1, 0.5)
		valueLabel.Position = UDim2.new(1, -SIDE, 0.5, 0)
		valueLabel.Size = UDim2.fromOffset(COMPACT_VALUE_WIDTH, 16)
		valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	else
		valueLabel.AnchorPoint = Vector2.new(1, 0)
		valueLabel.Position = UDim2.new(1, -SIDE, 0, 6)
		valueLabel.AutomaticSize = Enum.AutomaticSize.X
		valueLabel.Size = UDim2.fromOffset(0, 16)
	end
	valueLabel.Parent = content
	self._valueLabel = valueLabel

	-- the typed-value box that replaces the value text while it's open
	local input = Instance.new("TextBox")
	input.Name = "Input"
	input.AnchorPoint = valueLabel.AnchorPoint
	input.Position = valueLabel.Position
	input.Size = UDim2.fromOffset(self.Compact and COMPACT_VALUE_WIDTH or 90, 18)
	input.BackgroundColor3 = Theme.Get("GlassInsetColor")
	input.BackgroundTransparency = 0.2
	input.BorderSizePixel = 0
	input.ClearTextOnFocus = false
	input.TextEditable = true
	input.FontFace = Theme.Get("Font")
	input.TextSize = Theme.Get("TextSize")
	input.TextColor3 = Theme.Get("Text")
	input.TextXAlignment = Enum.TextXAlignment.Right
	input.Visible = false
	input.ZIndex = 3
	input.Parent = content
	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0, 5)
	inputCorner.Parent = input
	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = self:_accent()
	inputStroke.Transparency = 0.3
	inputStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	inputStroke.Parent = input
	local inputPadding = Instance.new("UIPadding")
	inputPadding.PaddingLeft, inputPadding.PaddingRight = UDim.new(0, 5), UDim.new(0, 5)
	inputPadding.Parent = input
	self._input = input
	self._inputStroke = inputStroke

	-- the line: an empty groove, an accent fill and the dot
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.AnchorPoint = Vector2.new(0, 0.5)
	if self.Compact then
		track.Position = UDim2.new(0, SIDE, 0.5, 0)
		track.Size = UDim2.new(1, -(SIDE * 2 + COMPACT_VALUE_WIDTH + 8), 0, TRACK_THICKNESS)
	else
		track.Position = UDim2.new(0, SIDE, 1, -13)
		track.Size = UDim2.new(1, -SIDE * 2, 0, TRACK_THICKNESS)
	end
	track.BackgroundColor3 = Theme.Get("GlassInsetColor")
	track.BackgroundTransparency = Theme.Get("GlassInsetTransparency")
	track.BorderSizePixel = 0
	track.Parent = content
	self._track = track
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = Theme.Get("Highlight")
	trackStroke.Transparency = 0.8
	trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	trackStroke.Parent = track
	self._trackStroke = trackStroke

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = self:_accent()
	fill.BackgroundTransparency = 0.1
	fill.BorderSizePixel = 0
	fill.Parent = track
	self._fill = fill
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.new(0, 0, 0.5, 0)
	knob.Size = UDim2.fromOffset(KNOB, KNOB)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.ZIndex = 3
	knob.Parent = track
	self._knob = knob
	local knobCorner = Instance.new("UICorner")
	knobCorner.CornerRadius = UDim.new(1, 0)
	knobCorner.Parent = knob
	Depth.Apply(knob, "Knob")
	local knobStroke = Instance.new("UIStroke")
	knobStroke.Color = self:_accent()
	knobStroke.Transparency = 0.2
	knobStroke.Thickness = 2
	knobStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	knobStroke.Parent = knob
	self._knobStroke = knobStroke

	self:_render(false)

	-- interaction
	local janitor = self._janitor
	-- Only the slider's own line starts a drag, and only the value text opens the
	-- typed input: pressing elsewhere on the row does nothing.
	local hit = Instance.new("Frame")
	hit.Name = "Hit"
	hit.AnchorPoint = Vector2.new(0, 0.5)
	hit.Position = track.Position + UDim2.fromOffset(-8, 0)
	hit.Size = UDim2.new(track.Size.X.Scale, track.Size.X.Offset + 16, 0, 22)
	hit.BackgroundTransparency = 1
	hit.BorderSizePixel = 0
	hit.Active = true
	hit.ZIndex = 4
	hit.Parent = content
	self._hit = hit
	janitor:Add(hit.MouseEnter:Connect(function()
		self._hover = true
		self:_updateKnob()
	end))
	janitor:Add(hit.MouseLeave:Connect(function()
		self._hover = false
		self:_updateKnob()
	end))
	janitor:Add(hit.InputBegan:Connect(function(input)
		if Overlay.IsOpen() then
			return -- if a dropdown list is open, this click only closes it
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self:_startDrag(input.Position)
		end
	end))
	valueLabel.Active = self.AllowInput
	janitor:Add(valueLabel.InputBegan:Connect(function(input)
		if Overlay.IsOpen() or not self.AllowInput or self.Disabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			-- two presses within 0.4s open the text box
			local now = os.clock()
			if self._lastValueClick and now - self._lastValueClick <= 0.4 then
				self._lastValueClick = nil
				self:_openInput()
			else
				self._lastValueClick = now
			end
		end
	end))
	janitor:Add(input.FocusLost:Connect(function(enterPressed)
		if self._inputOpen then
			self:_closeInput(enterPressed)
		end
	end))
	janitor:Add(input:GetPropertyChangedSignal("Text"):Connect(function()
		local text = input.Text
		local clean = text:gsub("[^%d%.%-]", "")
		if clean ~= text then
			input.Text = clean
		end
	end))
	janitor:Add(self._valueLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_fit()
	end))

	janitor:Add(Tooltip.Attach(surface, function()
		if self.Disabled then
			return self.DisabledTooltip
		end
		return self.Tooltip
	end))

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" then
			Animation.To(label, "Smooth", { TextColor3 = value })
			Animation.To(input, "Smooth", { TextColor3 = value })
		elseif key == "TextMuted" then
			Animation.To(valueLabel, "Smooth", { TextColor3 = value })
		elseif key == "Accent" then
			Animation.To(fill, "Smooth", { BackgroundColor3 = value })
			Animation.To(knobStroke, "Smooth", { Color = value })
			Animation.To(inputStroke, "Smooth", { Color = value })
		elseif key == "GlassInsetColor" then
			Animation.To(track, "Smooth", { BackgroundColor3 = value })
		elseif key == "Font" then
			label.FontFace, valueLabel.FontFace, input.FontFace = value, value, value
		elseif key == "TextSize" then
			label.TextSize, valueLabel.TextSize, input.TextSize = value, value, value
		end
	end))

	janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	if type(config.Callback) == "function" then
		self:OnChanged(config.Callback)
	end
	return self
end

-- Calls callback(value) whenever the value changes. Returns a connection.
function Slider:OnChanged(callback)
	assert(type(callback) == "function", "Lucent: Slider:OnChanged expects a function")
	return self.Changed:Connect(function(value)
		local ok, err = pcall(callback, value)
		if not ok then
			warn("[Lucent] Slider callback error: " .. tostring(err))
		end
	end)
end

-- Sets the value (rounded to Step and Rounding, and kept between Min and Max unless AllowOutOfRange is on).
-- options: { Callback = boolean } (default true) - whether the callbacks run when the value changes.
function Slider:SetValue(value, options)
	if self._destroyed then
		return
	end
	local number = toNumber(value, nil)
	if number == nil then
		return
	end
	local fire = not (type(options) == "table" and options.Callback == false)
	number = self:_snap(number)
	if not self.AllowOutOfRange then
		number = self:_clamp(number)
	end
	self:_apply(number, fire)
end

function Slider:SetName(name)
	if self._destroyed then
		return
	end
	self.Name = tostring(name)
	if not self.Compact then
		Animation.SetText(self._label, self.Name)
	end
end

-- Moves Min or Max: the Step is checked again and the value is brought back inside the new range.
function Slider:_setLimits(min, max)
	if min > max then
		return
	end
	self.Min, self.Max = min, max
	self:_checkStep()
	local value = self:_clamp(self:_snap(self.Value))
	if value ~= self.Value then
		self:_apply(value, true)
	else
		self:_render(true)
	end
end

function Slider:SetMin(min)
	min = toNumber(min, nil)
	if self._destroyed or min == nil then
		return
	end
	self:_setLimits(min, self.Max)
end

function Slider:SetMax(max)
	max = toNumber(max, nil)
	if self._destroyed or max == nil then
		return
	end
	self:_setLimits(self.Min, max)
end

function Slider:SetPrefix(text)
	if self._destroyed then
		return
	end
	self.Prefix = text == nil and "" or tostring(text)
	self:_render(false)
end

function Slider:SetSuffix(text)
	if self._destroyed then
		return
	end
	self.Suffix = text == nil and "" or tostring(text)
	self:_render(false)
end

function Slider:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	if disabled then
		self:_stopDrag()
		self:_closeInput(false)
		self._glass:SetHover(false)
	elseif self._hover then
		self._glass:SetHover(true)
	end
	self:_updateKnob()
	Animation.To(self._content, "Smooth", { GroupTransparency = disabled and DIM or 0 })
	Tooltip.Refresh(self.Instance)
end

-- Fades the slider in or out
function Slider:SetVisible(visible, animate)
	visible = visible ~= false
	if self._destroyed or self.Visible == visible then
		return
	end
	self.Visible = visible
	self._visibleToken += 1
	local token = self._visibleToken
	local instant = animate == false
	local root = self.Root

	if visible then
		root.Visible = true
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 0 })
			Animation.Snap(root, { Size = UDim2.new(1, 0, 0, self.Height) })
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 0 })
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, self.Height) })
		end
	else
		self:_stopDrag()
		self:_closeInput(false)
		self._glass:SetHover(false)
		Tooltip.Hide()
		local function finish()
			if token == self._visibleToken and not self._destroyed then
				root.Visible = false
			end
		end
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 1 })
			Animation.Snap(root, { Size = UDim2.new(1, 0, 0, 0) })
			finish()
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 1 })
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, 0) })
			task.delay(0.16, finish)
		end
	end
end

function Slider:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._visibleToken += 1
	self:_stopDrag()
	self._janitor:Cleanup()
	self.Changed:Destroy()
end

function Slider:Destroy()
	if self._destroyed then
		return
	end
	local root = self.Root
	self:_release()
	root:Destroy()
end

return Slider
