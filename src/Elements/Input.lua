-- Input: a glass text box with a name above it, for text or numbers typed by the user.
--
--	local input = tab:AddInput({
--		Name = "Player name",
--		Placeholder = "Type a name",
--		InputMode = "Alphanumeric",
--		Callback = function(text) print("now", text) end,
--	})
--	input:OnChanged(function(text) print("changed", text) end)
--	-- or, from anywhere: Input.new(parent, config)
--
-- Config:
--	Name             the title above the box                                     default "Input"
--	Default          the starting text (doesn't fire callbacks)                 default ""
--	InputMode        "Alphabetic" (letters), "Alphanumeric" (letters and numbers) or "Numeric"   default "Alphanumeric"
--	ClearOnFocus     clear the text when the box is focused                      default true
--	                 (leaving the box without typing anything restores the old text back)
--	Placeholder      text shown while the box is empty                           default ""
--	AllowEmpty       true: the box can be empty (the value is "").
--	                 a string: the value used while the box is empty.
--	                 false: an empty box goes back to the previous value.        default "---"
--	MaxLength        most characters the box accepts                             default nil
--	Tooltip          text shown while hovering                                   default nil
--	DisabledTooltip  text shown while hovering a disabled input                  default nil
--	Callback         called with the value when it changes                       default function() end
--	CallbackOnEnter  only call the callbacks when Enter is pressed               default false
--	Disabled         the box cannot be edited and is dimmed                      default false
--	Visible          whether the input is shown                                  default true
--
-- Numeric mode only (InputMode = "Numeric"): the box is half the width of the row and gets a stepper. The other half
-- of the row stays free for one chained button: Minimum, Maximum number limits - default nil (no limit)
--	Stepper          { Step = 1, Rounding = 0 }: how much "-" and "+" change the value, and how many decimal places
--	                 the value keeps (Rounding defaults to the decimals of Step)
--
-- Methods: SetName(name), SetText(text, options), SetDisabled(disabled), SetVisible(visible), OnChanged(callback),
-- AddButton(config), Destroy(). input.Value is the current value. SetText fires the callbacks when the value changes;
-- pass { Callback = false } as the second argument to change it.
-- AddButton(config) puts a button next to the input (a Button.AddInput chain does the same).
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")
local Button = import("Elements/Button")

local Input = {}
Input.__index = Input
Input._dependencyKind = "Input" -- can be the source of a DependencyBox condition

local Row = Button.Row

local NAME_HEIGHT = 17
local CONTROL_HEIGHT = 32
local HEIGHT = NAME_HEIGHT + CONTROL_HEIGHT
local STEP_WIDTH = 28
local STEP_GAP = 4
local DIM = 0.55
local HOLD_DELAY, HOLD_REPEAT = 0.4, 0.07

local MODES = {
	alphabetic = "Alphabetic",
	alphanumeric = "Alphanumeric",
	numeric = "Numeric",
	numerical = "Numeric",
}

local function decimalsOf(number)
	local text = string.format("%.8f", number):gsub("0+$", "")
	return #(text:match("%.(%d*)") or "")
end

local function round(number, places)
	local scale = 10 ^ places
	return math.floor(number * scale + 0.5) / scale
end

function Input:_format(number)
	return string.format("%." .. self.Rounding .. "f", number)
end

function Input:_clamp(number)
	if self.Minimum and number < self.Minimum then
		number = self.Minimum
	end
	if self.Maximum and number > self.Maximum then
		number = self.Maximum
	end
	return number
end

-- Cleans typed text for the input mode: removes characters that are not allowed and applies MaxLength.
function Input:_sanitize(text)
	local mode = self.Mode
	if mode == "Alphabetic" then
		text = text:gsub("[^%a]", "")
	elseif mode == "Alphanumeric" then
		text = text:gsub("[^%w]", "")
	else
		local out, dot = {}, false
		for index = 1, #text do
			local char = text:sub(index, index)
			if char:match("%d") then
				table.insert(out, char)
			elseif char == "." and self.Rounding > 0 and not dot then
				dot = true
				table.insert(out, char)
			elseif char == "-" and index == 1 and self._negative then
				table.insert(out, char)
			end
		end
		text = table.concat(out)
	end
	if self.MaxLength and #text > self.MaxLength then
		text = text:sub(1, self.MaxLength)
	end
	return text
end

-- The text shown in the box for a value.
function Input:_display(value)
	if self.Numeric and type(value) == "number" then
		return self:_format(value)
	end
	return tostring(value)
end

function Input:_setDisplay(text)
	self._shown = text
	self._box.Text = text
end

function Input:_updateSteppers()
	if not self.Numeric then
		return
	end
	local value = tonumber(self.Value)
	local function dim(button, off)
		for _, child in ipairs(button:GetChildren()) do
			if child:IsA("Frame") and child.Name == "Bar" then
				Animation.To(child, "Smooth", { BackgroundTransparency = off and 0.7 or 0 })
			end
		end
	end
	dim(self._minus, value ~= nil and self.Minimum ~= nil and value <= self.Minimum)
	dim(self._plus, value ~= nil and self.Maximum ~= nil and value >= self.Maximum)
end

function Input:_emit()
	self._emitted = self.Value
	self.Changed:Fire(self.Value)
end

-- Numeric: moves to number (already clamped and rounded) and shows it.
function Input:_commitNumber(number, fire)
	self:_setDisplay(self:_format(number))
	if self.Value ~= number then
		self.Value = number
		self:_updateSteppers()
		if fire then
			self:_emit()
		end
	end
end

-- The text a box shows for the value when it was left empty.
function Input:_revert()
	self:_setDisplay(self:_display(self._emitted ~= nil and self._emitted or self.Value))
	self.Value = self._emitted ~= nil and self._emitted or self.Value
	self:_updateSteppers()
end

function Input:_onTextChanged()
	local box = self._box
	if self._destroyed or box.Text == self._shown then
		return -- we set this text ourselves
	end
	local text = box.Text
	local clean = self:_sanitize(text)
	self._typed = true
	self._shown = clean
	if clean ~= text then
		local cursor = box.CursorPosition
		box.Text = clean
		box.CursorPosition = math.max(1, cursor - (#text - #clean))
	end
	if self.Numeric then
		return -- numbers are saved on Enter / focus lost
	end

	local value
	if clean ~= "" then
		value = clean
	elseif self.AllowEmpty == true then
		value = ""
	elseif type(self.AllowEmpty) == "string" then
		value = self.AllowEmpty
	else
		return -- not allowed to be empty: keep the previous value until the box is left
	end
	if value ~= self.Value then
		self.Value = value
		if not self.CallbackOnEnter then
			self:_emit()
		end
	end
end

function Input:_onFocused()
	if self.Disabled then
		self._box:ReleaseFocus()
		return
	end
	self._typed = false
	self._glass:SetActive(true)
	if self.ClearOnFocus then
		self:_setDisplay("")
	end
end

function Input:_onFocusLost(enterPressed)
	self._glass:SetActive(false)
	if self._destroyed then
		return
	end
	local text = self._box.Text
	local gate = self.CallbackOnEnter and not enterPressed -- changes made now are not acknowledged

	if self.Numeric then
		local number = tonumber(text)
		if text == "" and self.AllowEmpty == true and self._typed then
			self._shown = ""
			if self.Value ~= "" then
				self.Value = ""
				if not gate then
					self:_emit()
				end
			end
		elseif number and not gate then
			self:_commitNumber(self:_clamp(round(number, self.Rounding)), true)
		else
			self:_revert() -- nothing typed, not a number, or Enter was needed
		end
		return
	end

	if self.CallbackOnEnter and not enterPressed then
		self:_revert() -- leaving the box without Enter cancels the edit
		return
	end
	if text == "" then
		if not self._typed then
			self:_revert()
		elseif type(self.AllowEmpty) == "string" then
			self:_setDisplay(self.AllowEmpty)
		elseif self.AllowEmpty == false then
			self:_revert()
		end
	end
	if self.CallbackOnEnter and self.Value ~= self._emitted then
		self:_emit()
	end
end

-- Numeric: one press of "-" (direction -1) or "+" (1).
function Input:_step(direction)
	if self.Disabled or self._destroyed then
		return
	end
	local base = tonumber(self.Value) or tonumber(self._box.Text) or self.Minimum or 0
	local number = self:_clamp(round(base + direction * self.Step, self.Rounding))
	self._box:ReleaseFocus()
	self:_commitNumber(number, true)
end

function Input:_bindStepper(button, direction)
	local janitor = self._janitor
	janitor:Add(button.MouseButton1Down:Connect(function()
		if self.Disabled or Overlay.IsOpen() then
			return
		end
		self._holdToken += 1
		local token = self._holdToken
		self:_step(direction)
		task.spawn(function()
			task.wait(HOLD_DELAY)
			while token == self._holdToken and not self._destroyed do
				self:_step(direction)
				task.wait(HOLD_REPEAT)
			end
		end)
	end))
	local function stop()
		self._holdToken += 1
	end
	janitor:Add(button.MouseButton1Up:Connect(stop))
	janitor:Add(button.MouseLeave:Connect(stop))
end

local function makeBar(parent, width, height, name)
	local bar = Instance.new("Frame")
	bar.Name = name or "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.5)
	bar.Size = UDim2.fromOffset(width, height)
	bar.BackgroundColor3 = Theme.Get("Text")
	bar.BorderSizePixel = 0
	bar.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 1)
	corner.Parent = bar
	return bar
end

function Input.new(parent, config, row)
	config = config or {}
	assert(type(config) == "table", "Lucent: an Input takes a configuration table, e.g. { Name = \"...\", Default = \"\" }")
	assert(typeof(parent) == "Instance", "Lucent: Input.new expects the Instance to parent the input to")

	local self = setmetatable({}, Input)
	local mode = MODES[string.lower(tostring(config.InputMode or "Alphanumeric"))]
	assert(mode, "Lucent: InputMode must be \"Alphabetic\", \"Alphanumeric\" or \"Numeric\"")

	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Name = name == nil and "Input" or tostring(name)
	self.Mode = mode
	self.Numeric = mode == "Numeric"
	self.Half = self.Numeric -- a numeric input takes half of its row
	self.Height = HEIGHT
	self.ClearOnFocus = config.ClearOnFocus ~= false
	self.Placeholder = config.Placeholder == nil and "" or tostring(config.Placeholder)
	if config.AllowEmpty == nil then
		self.AllowEmpty = "---"
	else
		self.AllowEmpty = config.AllowEmpty
	end
	self.MaxLength = type(config.MaxLength) == "number" and math.max(0, math.floor(config.MaxLength)) or nil
	self.Tooltip = config.Tooltip
	self.DisabledTooltip = config.DisabledTooltip
	self.CallbackOnEnter = config.CallbackOnEnter == true
	self.Disabled = config.Disabled == true
	self.Visible = config.Visible ~= false
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._destroyed = false
	self._typed = false
	self._holdToken = 0
	self._visibleToken = 0
	self._shown = ""

	if self.Numeric then
		self.Minimum = type(config.Minimum) == "number" and config.Minimum or nil
		self.Maximum = type(config.Maximum) == "number" and config.Maximum or nil
		local stepper = type(config.Stepper) == "table" and config.Stepper or {}
		self.Step = type(stepper.Step) == "number" and stepper.Step or 1
		self.Rounding = type(stepper.Rounding) == "number" and math.max(0, math.floor(stepper.Rounding)) or decimalsOf(self.Step)
		self._negative = self.Minimum == nil or self.Minimum < 0
		local start = tonumber(config.Default) or self.Minimum or 0
		self.Value = self:_clamp(round(start, self.Rounding))
	else
		local start = self:_sanitize(config.Default == nil and "" or tostring(config.Default))
		if start == "" and type(self.AllowEmpty) == "string" then
			start = self.AllowEmpty
		end
		self.Value = start
	end
	self._emitted = self.Value

	if not row then
		row = Row.new(parent)
	end
	self._row = row
	table.insert(row.Buttons, self)

	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY

	local cell = Instance.new("Frame")
	cell.Name = "Input"
	cell.BackgroundTransparency = 1
	cell.BorderSizePixel = 0
	cell.Visible = self.Visible
	cell.Parent = row.Root
	self.Cell = cell

	-- Fade: fades the input as a whole; larger than the cell so glass rims are not cut off.
	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.Position = UDim2.fromOffset(-bleedX, -bleedY)
	fade.Size = UDim2.new(1, bleedX * 2, 1, bleedY * 2)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.GroupTransparency = self.Visible and 0 or 1
	fade.Parent = cell
	self._fade = fade

	local content = Instance.new("CanvasGroup") -- dims when disabled
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.GroupTransparency = self.Disabled and DIM or 0
	content.Parent = fade
	self._content = content

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(bleedX, bleedY)
	body.Size = UDim2.new(1, -bleedX * 2, 1, -bleedY * 2)
	body.BackgroundTransparency = 1
	body.Parent = content
	self._body = body

	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.Position = UDim2.fromOffset(2, 0)
	label.Size = UDim2.new(1, -4, 0, NAME_HEIGHT - 2)
	label.BackgroundTransparency = 1
	label.RichText = true
	label.FontFace = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize") - 1
	label.TextColor3 = Theme.Get("TextMuted")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = self.Name
	label.Parent = body
	self._label = label

	local controlHeight = CONTROL_HEIGHT - bleedY * 2
	local control = Instance.new("Frame")
	control.Name = "Control"
	control.Position = UDim2.new(0, 0, 1, -controlHeight)
	control.Size = UDim2.new(1, 0, 0, controlHeight)
	control.BackgroundTransparency = 1
	control.Parent = body

	local box = Instance.new("Frame")
	box.Name = "Box"
	box.BorderSizePixel = 0
	if self.Numeric then
		box.Position = UDim2.fromOffset(STEP_WIDTH + STEP_GAP, 0)
		box.Size = UDim2.new(1, -(STEP_WIDTH * 2 + STEP_GAP * 2), 1, 0)
	else
		box.Size = UDim2.fromScale(1, 1)
	end
	box.Parent = control
	local boxCorner = Instance.new("UICorner")
	boxCorner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	boxCorner.Parent = box
	self._glass = self._janitor:Add(Glass.Apply(box, { Kind = "Inset", Accent = true }))

	local textBox = Instance.new("TextBox")
	textBox.Name = "Text"
	textBox.Position = UDim2.fromOffset(8, 0)
	textBox.Size = UDim2.new(1, -16, 1, 0)
	textBox.BackgroundTransparency = 1
	textBox.BorderSizePixel = 0
	textBox.ClearTextOnFocus = false -- ClearOnFocus is handled here, so leaving the box can put the text back
	textBox.MultiLine = false
	textBox.TextWrapped = false
	textBox.ClipsDescendants = true
	textBox.RichText = false
	textBox.FontFace = Theme.Get("Font")
	textBox.TextSize = Theme.Get("TextSize")
	textBox.TextColor3 = Theme.Get("Text")
	textBox.PlaceholderText = self.Placeholder
	textBox.PlaceholderColor3 = Theme.Get("TextMuted")
	textBox.TextXAlignment = self.Numeric and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
	textBox.TextEditable = not self.Disabled
	textBox.ZIndex = 2
	textBox.Parent = box
	self._box = textBox
	self:_setDisplay(self:_display(self.Value))

	if self.Numeric then
		local function stepButton(side)
			local button = Instance.new("TextButton")
			button.Name = side == -1 and "Minus" or "Plus"
			button.AutoButtonColor = false
			button.BorderSizePixel = 0
			button.Text = ""
			button.AnchorPoint = Vector2.new(side == -1 and 0 or 1, 0)
			button.Position = UDim2.fromScale(side == -1 and 0 or 1, 0)
			button.Size = UDim2.new(0, STEP_WIDTH, 1, 0)
			button.Parent = control
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
			corner.Parent = button
			self._janitor:Add(Glass.Interactive(button))
			makeBar(button, 10, 2) -- the horizontal stroke of "-" and "+"
			if side == 1 then
				makeBar(button, 2, 10) -- the vertical stroke of "+"
			end
			return button
		end
		self._minus = stepButton(-1)
		self._plus = stepButton(1)
		self:_bindStepper(self._minus, -1)
		self:_bindStepper(self._plus, 1)
		self:_updateSteppers()
	end

	local janitor = self._janitor
	janitor:Add(textBox:GetPropertyChangedSignal("Text"):Connect(function()
		self:_onTextChanged()
	end))
	janitor:Add(textBox.Focused:Connect(function()
		self:_onFocused()
	end))
	janitor:Add(textBox.FocusLost:Connect(function(enterPressed)
		self:_onFocusLost(enterPressed)
	end))
	janitor:Add(textBox.MouseEnter:Connect(function()
		if not self.Disabled then
			self._glass:SetHover(true)
		end
	end))
	janitor:Add(textBox.MouseLeave:Connect(function()
		self._glass:SetHover(false)
	end))

	local function tip()
		if self.Disabled then
			return self.DisabledTooltip
		end
		return self.Tooltip
	end
	janitor:Add(Tooltip.Attach(textBox, tip))
	if self.Numeric then
		janitor:Add(Tooltip.Attach(self._minus, tip))
		janitor:Add(Tooltip.Attach(self._plus, tip))
	end

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "TextMuted" then
			Animation.To(label, "Smooth", { TextColor3 = value })
			textBox.PlaceholderColor3 = value
		elseif key == "Text" then
			Animation.To(textBox, "Smooth", { TextColor3 = value })
			for _, button in ipairs({ self._minus, self._plus }) do
				for _, child in ipairs(button:GetChildren()) do
					if child.Name == "Bar" then
						Animation.To(child, "Smooth", { BackgroundColor3 = value })
					end
				end
			end
		elseif key == "Font" then
			label.FontFace = value
			textBox.FontFace = value
		elseif key == "TextSize" then
			label.TextSize = value - 1
			textBox.TextSize = value
		end
	end))

	janitor:Add(cell.Destroying:Connect(function()
		self:_release()
	end))

	row:Layout(false)

	if type(config.Callback) == "function" then
		self:OnChanged(config.Callback)
	end
	return self
end

-- Calls callback(value) whenever the value changes. Returns a connection.
function Input:OnChanged(callback)
	assert(type(callback) == "function", "Lucent: Input:OnChanged expects a function")
	return self.Changed:Connect(function(value)
		local ok, err = pcall(callback, value)
		if not ok then
			warn("[Lucent] Input callback error: " .. tostring(err))
		end
	end)
end

function Input:SetName(name)
	if self._destroyed then
		return
	end
	self.Name = tostring(name)
	Animation.SetText(self._label, self.Name)
end

-- Sets the text. options: { Callback = boolean } (default true) - whether the callbacks run when the value changes.
function Input:SetText(text, options)
	if self._destroyed then
		return
	end
	local fire = not (type(options) == "table" and options.Callback == false)
	text = text == nil and "" or tostring(text)

	if self.Numeric then
		local number = tonumber(text)
		if number then
			self:_commitNumber(self:_clamp(round(number, self.Rounding)), fire)
		elseif text == "" and self.AllowEmpty == true then
			self:_setDisplay("")
			if self.Value ~= "" then
				self.Value = ""
				if fire then
					self:_emit()
				end
			end
		end
		return
	end

	local clean = self:_sanitize(text)
	local value = clean
	if clean == "" then
		if self.AllowEmpty == true then
			value = ""
		elseif type(self.AllowEmpty) == "string" then
			value = self.AllowEmpty
		else
			return
		end
	end
	self:_setDisplay(value)
	if self.Value ~= value then
		self.Value = value
		if fire then
			self:_emit()
		end
	end
end

function Input:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	self._box.TextEditable = not disabled
	if disabled then
		self._box:ReleaseFocus()
		self._glass:SetHover(false)
	end
	Animation.To(self._content, "Smooth", { GroupTransparency = disabled and DIM or 0 })
	Tooltip.Refresh(self._box)
end

function Input:SetVisible(visible, animate)
	visible = visible ~= false
	if self._destroyed or self.Visible == visible then
		return
	end
	self.Visible = visible
	self._visibleToken += 1
	local token = self._visibleToken
	local instant = animate == false

	if visible then
		self.Cell.Visible = true
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 0 })
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 0 })
		end
	else
		self._box:ReleaseFocus()
		self._glass:SetHover(false)
		Tooltip.Hide()
		local function finish()
			if token == self._visibleToken and not self._destroyed then
				self.Cell.Visible = false
			end
		end
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 1 })
			finish()
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 1 }).Completed:Once(finish)
		end
	end
	self._row:Layout(not instant)
end

-- Settings go on the first line, at the right of the name. Reserve keeps the name from going under the gear.
function Input:_keyHost()
	return {
		Parent = self._body,
		Right = 2,
		Top = true,
		TopOffset = -2,
		Reserve = function(width)
			if not self._destroyed then
				self._label.Size = UDim2.new(1, -(4 + width), 0, NAME_HEIGHT - 2)
			end
		end,
	}
end

-- Adds a gear that opens a box of more elements (see Elements/Settings).
function Input:AddSettings(config)
	assert(not self._destroyed, "Lucent: cannot add Settings to a destroyed Input")
	return import("Elements/Settings").new(self, config)
end

-- Adds a button next to this input and returns it. When the row is full, the button starts a new row instead.
function Input:AddButton(config)
	assert(not self._destroyed, "Lucent: cannot add a button next to a destroyed Input")
	local row = self._row
	if row:CanFit() then
		return Button.new(row.Parent, config, row)
	end
	return Button.new(row.Parent, config)
end

function Input:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._holdToken += 1
	self._visibleToken += 1
	self._janitor:Cleanup()
	self.Changed:Destroy()
	self._row:Remove(self)
end

function Input:Destroy()
	if self._destroyed then
		return
	end
	local cell = self.Cell
	self:_release()
	cell:Destroy()
end

return Input
