-- Toggle: a glass row with a name and a switch (or a checkbox) that flips between two states.
--
--	local toggle = tab:AddToggle({
--		Name = "Auto farm",
--		Default = false,
--		Callback = function(state) print("now", state) end,
--	})
--	toggle:OnChanged(function(state) print("changed", state) end)
--	-- or, from anywhere: Toggle.new(parent, config)
--
-- Config:
--	Name             the title (RichText is enabled)                          default "Toggle"
--	Default          the starting state (doesn't fire callbacks)             default false
--	Tooltip          text shown while hovering                                default nil
--	DisabledTooltip  text shown while hovering a disabled toggle              default nil
--	Checkbox         draw a checkbox instead of a switch                      default false
--	Callback         called with the new state when it changes                default function() end
--	Dangerous        red name, and the "on" color turns red too               default false
--	Disabled         ignores clicks and dims the toggle                       default false
--	Visible          whether the toggle is shown                              default true
--
-- Methods: SetState(state, options), SetName(name), SetDisabled(disabled), SetVisible(visible), OnChanged(callback), Destroy().
-- toggle.Value is the current state. SetState fires the callbacks when the state really changes; pass { Callback = false }
-- as the second argument to change it without firing.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")
local KeyPicker = import("Elements/KeyPicker")
local Colorpicker = import("Elements/Colorpicker")

local Toggle = {}
Toggle.__index = Toggle
Toggle._dependencyKind = "Toggle" -- can be the source of a DependencyBox condition

local HEIGHT = 32
local SIDE = 10 -- padding left and right of the row
local TRACK_W, TRACK_H = 36, 20
local KNOB, KNOB_PRESSED, KNOB_INSET = 14, 18, 3
local BOX = 18
local DIM = 0.55

local function toName(name)
	if name == nil then
		return "Toggle"
	end
	return tostring(name)
end

function Toggle:_accent()
	return self.Dangerous and Theme.Get("Danger") or Theme.Get("Accent")
end

function Toggle:_textColor()
	return self.Dangerous and Theme.Get("Danger") or Theme.Get("Text")
end

-- Moves every piece of the control to the look of the current state.
function Toggle:_applyControl(animate)
	local on = self.Value
	local function set(instance, info, properties)
		if animate then
			Animation.To(instance, info, properties)
		else
			Animation.Snap(instance, properties)
		end
	end

	if self.Checkbox then
		set(self._box, "Smooth", {
			BackgroundColor3 = on and self:_accent() or Theme.Get("GlassInsetColor"),
			BackgroundTransparency = on and 0.15 or Theme.Get("GlassInsetTransparency"),
		})
		set(self._boxStroke, "Smooth", {
			Color = on and self:_accent() or Theme.Get("Highlight"),
			Transparency = on and 0.2 or 0.7,
		})
		-- the check mark grows out of the middle of the box
		set(self._check, animate and "Expand" or "Instant", {
			Size = on and UDim2.fromOffset(6, 10) or UDim2.fromOffset(0, 0),
		})
		for _, bar in ipairs(self._checkBars) do
			set(bar, "Smooth", { BackgroundTransparency = on and 0 or 1 })
		end
		return
	end

	set(self._track, "Smooth", {
		BackgroundColor3 = on and self:_accent() or Theme.Get("GlassInsetColor"),
		BackgroundTransparency = on and 0.25 or Theme.Get("GlassInsetTransparency"),
	})
	set(self._trackStroke, "Smooth", {
		Color = on and self:_accent() or Theme.Get("Highlight"),
		Transparency = on and 0.25 or 0.7,
	})
	-- the knob widens while pressed (and stays against its end of the track)
	local width = self._pressed and KNOB_PRESSED or KNOB
	local x = on and (TRACK_W - KNOB_INSET - width) or KNOB_INSET
	set(self._knob, "Smooth", {
		Position = UDim2.new(0, x, 0.5, 0),
		Size = UDim2.fromOffset(width, KNOB),
		BackgroundColor3 = on and Color3.new(1, 1, 1) or Theme.Get("TextMuted"),
	})
end

function Toggle:_setPressed(pressed)
	if self._pressed == pressed then
		return
	end
	self._pressed = pressed
	self._glass:SetPressed(pressed)
	if not self.Checkbox then
		self:_applyControl(true)
	end
end

function Toggle.new(parent, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a Toggle takes a configuration table, e.g. { Name = \"...\", Default = false }")
	assert(typeof(parent) == "Instance", "Lucent: Toggle.new expects the Instance to parent the toggle to")

	local self = setmetatable({}, Toggle)
	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Name = toName(name)
	self.Value = config.Default == true
	self.Tooltip = config.Tooltip
	self.DisabledTooltip = config.DisabledTooltip
	self.Checkbox = config.Checkbox == true
	self.Dangerous = config.Dangerous == true
	self.Disabled = config.Disabled == true
	self.Visible = config.Visible ~= false
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._destroyed = false
	self._hover = false
	self._pressed = false
	self._pressHandled = false
	self._visibleToken = 0

	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY

	-- Root: the slot in the container. Its height collapses when the toggle is hidden.
	local root = Instance.new("Frame")
	root.Name = "Toggle"
	root.Size = UDim2.new(1, 0, 0, self.Visible and HEIGHT or 0)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = self.Visible
	root.Parent = parent
	self.Root = root

	-- Fade: fades the row as one piece; a little larger than the slot so the glass rim is not cut off.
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

	local content = Instance.new("CanvasGroup")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.GroupTransparency = self.Disabled and DIM or 0
	content.ZIndex = 2
	content.Active = false
	content.Parent = surface
	self._content = content

	local controlWidth = self.Checkbox and BOX or TRACK_W
	self._controlWidth = controlWidth
	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.Position = UDim2.fromOffset(SIDE, 0)
	label.Size = UDim2.new(1, -(SIDE * 2 + controlWidth + 8), 1, 0)
	label.BackgroundTransparency = 1
	label.RichText = true
	label.Font = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = self:_textColor()
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = self.Name
	label.Parent = content
	self._label = label

	if self.Checkbox then
		local box = Instance.new("Frame")
		box.Name = "Checkbox"
		box.AnchorPoint = Vector2.new(1, 0.5)
		box.Position = UDim2.new(1, -SIDE, 0.5, 0)
		box.Size = UDim2.fromOffset(BOX, BOX)
		box.BorderSizePixel = 0
		box.Parent = content
		self._box = box

		local boxCorner = Instance.new("UICorner")
		boxCorner.CornerRadius = UDim.new(0, 5)
		boxCorner.Parent = box

		self._boxStroke = Instance.new("UIStroke")
		self._boxStroke.Thickness = 1
		self._boxStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		self._boxStroke.Parent = box

		-- The check mark is an "L" turned 45 degrees: a bar along the bottom and one along the right side.
		local check = Instance.new("Frame")
		check.Name = "Check"
		check.AnchorPoint = Vector2.new(0.5, 0.5)
		check.Position = UDim2.new(0.5, 0, 0.45, 0)
		check.Size = UDim2.fromOffset(0, 0)
		check.Rotation = 45
		check.BackgroundTransparency = 1
		check.BorderSizePixel = 0
		check.Parent = box
		self._check = check

		self._checkBars = {}
		local bottom = Instance.new("Frame")
		bottom.AnchorPoint = Vector2.new(0, 1)
		bottom.Position = UDim2.fromScale(0, 1)
		bottom.Size = UDim2.new(1, 0, 0, 2)
		bottom.BackgroundColor3 = Color3.new(1, 1, 1)
		bottom.BorderSizePixel = 0
		bottom.Parent = check
		local right = Instance.new("Frame")
		right.AnchorPoint = Vector2.new(1, 0)
		right.Position = UDim2.fromScale(1, 0)
		right.Size = UDim2.new(0, 2, 1, 0)
		right.BackgroundColor3 = Color3.new(1, 1, 1)
		right.BorderSizePixel = 0
		right.Parent = check
		for _, bar in ipairs({ bottom, right }) do
			bar.BackgroundTransparency = 1
			local barCorner = Instance.new("UICorner")
			barCorner.CornerRadius = UDim.new(0, 1)
			barCorner.Parent = bar
			table.insert(self._checkBars, bar)
		end
	else
		local track = Instance.new("Frame")
		track.Name = "Switch"
		track.AnchorPoint = Vector2.new(1, 0.5)
		track.Position = UDim2.new(1, -SIDE, 0.5, 0)
		track.Size = UDim2.fromOffset(TRACK_W, TRACK_H)
		track.BorderSizePixel = 0
		track.Parent = content
		self._track = track

		local trackCorner = Instance.new("UICorner")
		trackCorner.CornerRadius = UDim.new(1, 0)
		trackCorner.Parent = track

		self._trackStroke = Instance.new("UIStroke")
		self._trackStroke.Thickness = 1
		self._trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		self._trackStroke.Parent = track

		local knob = Instance.new("Frame")
		knob.Name = "Knob"
		knob.AnchorPoint = Vector2.new(0, 0.5)
		knob.Position = UDim2.new(0, KNOB_INSET, 0.5, 0)
		knob.Size = UDim2.fromOffset(KNOB, KNOB)
		knob.BorderSizePixel = 0
		knob.Parent = track
		self._knob = knob

		local knobCorner = Instance.new("UICorner")
		knobCorner.CornerRadius = UDim.new(1, 0)
		knobCorner.Parent = knob
	end
	self:_applyControl(false)

	-- only the switch (or the checkbox) can be interacted with, not the whole row
	local hit = Instance.new("TextButton")
	hit.Name = "Hit"
	hit.AnchorPoint = Vector2.new(1, 0.5)
	hit.Position = UDim2.new(1, -(SIDE - 4), 0.5, 0)
	hit.Size = UDim2.fromOffset(controlWidth + 8, 28)
	hit.BackgroundTransparency = 1
	hit.BorderSizePixel = 0
	hit.AutoButtonColor = false
	hit.Text = ""
	hit.ZIndex = 4
	hit.Parent = content
	self._hit = hit

	-- interaction: the state flips when the button is pressed
	local janitor = self._janitor
	janitor:Add(hit.MouseEnter:Connect(function()
		self._hover = true
		if not self.Disabled then
			self._glass:SetHover(true)
		end
	end))
	janitor:Add(hit.MouseLeave:Connect(function()
		self._hover = false
		self._pressHandled = false
		self._glass:SetHover(false)
		self:_setPressed(false)
	end))
	janitor:Add(hit.MouseButton1Down:Connect(function()
		if self.Disabled or Overlay.IsOpen() then
			return
		end
		self._pressHandled = true
		self:_setPressed(true)
		self:SetState(not self.Value)
	end))
	janitor:Add(hit.MouseButton1Up:Connect(function()
		self:_setPressed(false)
	end))
	janitor:Add(hit.MouseButton1Click:Connect(function()
		if Overlay.IsOpen() then
			return
		end
		if self._pressHandled then
			self._pressHandled = false
			return
		end
		if not self.Disabled then -- scripted or gamepad activation (no mouse press activated first)
			self:SetState(not self.Value)
		end
	end))

	janitor:Add(Tooltip.Attach(surface, function()
		if self.Disabled then
			return self.DisabledTooltip
		end
		return self.Tooltip
	end))

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" or key == "Danger" then
			Animation.To(label, "Smooth", { TextColor3 = self:_textColor() })
		end
		if key == "Accent" or key == "Danger" or key == "GlassInsetColor" or key == "GlassInsetTransparency" or key == "TextMuted" or key == "Highlight" then
			self:_applyControl(true)
		elseif key == "Font" then
			label.Font = value
		elseif key == "TextSize" then
			label.TextSize = value
		end
	end))

	janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	local callback = config.Callback
	if type(callback) == "function" then
		self:OnChanged(callback)
	end
	return self
end

-- Sets the state. The callbacks run when it really changes, unless options.Callback is false.
-- options: { Callback = boolean } (default true).
function Toggle:SetState(state, options)
	state = state == true
	local fire = true
	if type(options) == "table" then
		fire = options.Callback ~= false
	elseif options == true then
		fire = false
	end
	if self._destroyed or self.Value == state then
		return
	end
	self.Value = state
	self:_applyControl(true)
	if fire then
		self.Changed:Fire(state)
	end
end

-- Calls callback(state) whenever the state changes. Returns a connection.
function Toggle:OnChanged(callback)
	assert(type(callback) == "function", "Lucent: Toggle:OnChanged expects a function")
	return self.Changed:Connect(function(state)
		local ok, err = pcall(callback, state)
		if not ok then
			warn("[Lucent] Toggle callback error: " .. tostring(err))
		end
	end)
end

function Toggle:SetName(name)
	if self._destroyed then
		return
	end
	self.Name = toName(name)
	Animation.SetText(self._label, self.Name)
end

function Toggle:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	Animation.To(self._content, "Smooth", { GroupTransparency = disabled and DIM or 0 })
	if disabled then
		self._glass:SetHover(false)
		self:_setPressed(false)
	elseif self._hover then
		self._glass:SetHover(true)
	end
	Tooltip.Refresh(self.Instance)
end

-- KeyPickers are on the left of the switch. Reserve narrows the name so it never runs under them.
function Toggle:_keyHost()
	return {
		Parent = self.Instance,
		Right = SIDE + self._controlWidth + 8,
		Dim = self._content,
		Reserve = function(width)
			if not self._destroyed then
				self._label.Size = UDim2.new(1, -(SIDE * 2 + self._controlWidth + 8 + width), 1, 0)
			end
		end,
	}
end

-- Chains a KeyPicker onto this toggle.
function Toggle:AddKeyPicker(config)
	assert(not self._destroyed, "Lucent: cannot add a KeyPicker to a destroyed Toggle")
	return KeyPicker.new(self, config)
end

-- Chains a Colorpicker onto this toggle (see Elements/Colorpicker).
function Toggle:AddColorpicker(config)
	assert(not self._destroyed, "Lucent: cannot add a Colorpicker to a destroyed Toggle")
	return Colorpicker.new(self, config)
end

-- Adds a gear that opens a box of more elements (see Elements/Settings).
function Toggle:AddSettings(config)
	assert(not self._destroyed, "Lucent: cannot add Settings to a destroyed Toggle")
	return import("Elements/Settings").new(self, config)
end

-- Fades the toggle in or out; the space it takes shrinks and grows with it, so no gap is left behind.
function Toggle:SetVisible(visible, animate)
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
			Animation.Snap(root, { Size = UDim2.new(1, 0, 0, HEIGHT) })
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 0 })
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, HEIGHT) })
		end
	else
		self._glass:SetHover(false)
		self:_setPressed(false)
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

function Toggle:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._visibleToken += 1
	self._janitor:Cleanup()
	self.Changed:Destroy()
end

function Toggle:Destroy()
	if self._destroyed then
		return
	end
	local root = self.Root
	self:_release()
	root:Destroy()
end

return Toggle
