-- Button: a glass button that runs a callback when it's clicked.
--
--	tab:AddButton({ Text = "Click me", Func = function() print("clicked") end })
--	tab:AddButton({ Text = "Primary" }):AddButton({ Text = "Sub button" })
--
-- Config:
--	Text             the label (w/RichText)			                       default nil
--	Func             called when the button is clicked                     default nil
--	Icon             an icon shown on the left of the text (any Icons source)  default nil
--	Safety           requires a double click							   default false
--	Tooltip          text shown while hovering                             default nil
--	DisabledTooltip  text shown while hovering a disabled button           default nil
--	Dangerous        draws the text red, for risky actions                 default false
--	Disabled         ignores clicks and dims the button                    default false
--	Visible          whether the button is shown                           default true
--
-- Methods: SetIcon(icon, tint), SetDisabled(disabled), SetVisible(visible), AddButton(config), AddInput(config), Destroy().
-- button:AddInput(config) places an Input next to the button (which turns into a SubButton).
--
-- Button vs SubButton: A button created by Tab:AddButton gets the whole row. button:AddButton(config) places a SubButton next to it and the buttons share the row.
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")
local KeyPicker = import("Systems/Lazy")(import, "Elements/KeyPicker")
local Icons = import("Assets/Icons")

local UserInputService = Services.UserInputService

local Button = {}
Button.__index = Button

local Row = {}
Row.__index = Row

local HEIGHT = 32
local GAP = 6 -- space between buttons in one row
local MIN_WIDTH = 84 -- narrowest a button may get before the next one wraps to a new row
local FALLBACK_WIDTH = 208 -- row width assumed before the first layout pass
local SAFETY_SECONDS = 2
local SAFETY_TEXT = "Click again to confirm"
local ICON_SIZE = 16
local SIDE_PADDING = 10
local RIPPLE = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local function toText(text)
	if text == nil then
		return ""
	end
	return tostring(text)
end

----------------------------------------------------------------------------------------------------------------------
-- Row: the strip one Button and its SubButton share
----------------------------------------------------------------------------------------------------------------------

function Row.new(parent)
	local self = setmetatable({}, Row)
	self.Parent = parent
	self.Buttons = {}
	self._hideToken = 0

	local root = Instance.new("Frame")
	root.Name = "ButtonRow"
	root.Size = UDim2.new(1, 0, 0, HEIGHT)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = parent
	self.Root = root
	return self
end

function Row:CanFit()
	local width = self.Root.AbsoluteSize.X
	if width < 1 then
		width = FALLBACK_WIDTH
	end
	local count = #self.Buttons
	return (count + 1) * MIN_WIDTH + GAP * count <= width
end

-- Lays the members of the row out side by side. They share the row equally, except that a member with Half = true always takes half of the row.
function Row:Layout(animate)
	local shown = {}
	for _, member in ipairs(self.Buttons) do
		if member.Visible then
			table.insert(shown, member)
		end
	end
	local count, halves, rowHeight = #shown, 0, HEIGHT
	for _, member in ipairs(shown) do
		rowHeight = math.max(rowHeight, member.Height or HEIGHT)
		if member.Half then
			halves += 1
		end
	end
	local others = count - halves

	local scale, offset = 0, 0 -- where the next member starts
	for index, member in ipairs(shown) do
		local widthScale, widthOffset
		if halves ~= 1 then
			widthScale, widthOffset = 1 / count, -GAP * (count - 1) / count
		elseif member.Half then
			widthScale, widthOffset = 0.5, -GAP / 2
		else
			widthScale, widthOffset = 0.5 / others, (-GAP / 2 - GAP * (others - 1)) / others
		end
		local height = member.Height or HEIGHT
		local size = UDim2.new(widthScale, widthOffset, 0, height)
		local position = UDim2.new(scale, offset, 0, rowHeight - height)
		scale += widthScale
		offset += widthOffset + GAP

		if animate and member._placed then
			Animation.To(member.Cell, "Smooth", { Size = size, Position = position })
		else
			Animation.Snap(member.Cell, { Size = size, Position = position })
		end
		member._placed = true
	end

	-- a row with nothing shown takes no space
	self._hideToken += 1
	local full, empty = UDim2.new(1, 0, 0, rowHeight), UDim2.new(1, 0, 0, 0)
	if count > 0 then
		self.Root.Visible = true
		if animate then
			Animation.To(self.Root, "Fast", { Size = full })
		else
			Animation.Snap(self.Root, { Size = full })
		end
	else
		local token = self._hideToken
		-- collapse the row's height with the fade so no gap is left behind
		if animate then
			Animation.To(self.Root, "Fast", { Size = empty })
		else
			Animation.Snap(self.Root, { Size = empty })
		end
		task.delay(0.16, function()
			if token == self._hideToken and self.Root.Parent then
				self.Root.Visible = false
			end
		end)
	end
end

function Row:Remove(button)
	local index = table.find(self.Buttons, button)
	if index then
		table.remove(self.Buttons, index)
	end
	if #self.Buttons == 0 then
		pcall(function()
			self.Root:Destroy()
		end)
	else
		self:Layout(true)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Button
----------------------------------------------------------------------------------------------------------------------

function Button:_textColor()
	return self.Dangerous and Theme.Get("Danger") or Theme.Get("Text")
end

function Button:_fit()
	local content, label = self._content, self._label
	local room = content.AbsoluteSize.X - SIDE_PADDING * 2 - (self._keyWidth or 0)
	if self._icon then
		room -= ICON_SIZE + 6
	end
	self._labelLimit.MaxSize = Vector2.new(math.max(room, 8), math.huge)
	label.Visible = label.Text ~= ""
end

function Button.new(parent, config, row)
	config = config or {}
	assert(type(config) == "table", "Lucent: a Button takes a configuration table, e.g. { Text = \"...\", Func = function() end }")
	assert(typeof(parent) == "Instance", "Lucent: Button.new expects the Instance to parent the button to")

	local self = setmetatable({}, Button)
	self.Text = toText(config.Text)
	self.Func = config.Func
	self.Icon = config.Icon
	self.Safety = config.Safety == true
	self.Tooltip = config.Tooltip
	self.DisabledTooltip = config.DisabledTooltip
	self.Dangerous = config.Dangerous == true
	self.Disabled = config.Disabled == true
	self.Visible = config.Visible ~= false
	self.Height = HEIGHT
	self._janitor = Janitor.new()
	self._destroyed = false
	self._hover = false
	self._armed = false
	self._armToken = 0
	self._visibleToken = 0
	self._lastRipple = 0

	if not row then
		row = Row.new(parent)
		self.Type = "Button"
	else
		self.Type = "SubButton"
	end
	self._row = row
	table.insert(row.Buttons, self)

	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY

	-- Cell: the slot the row contains this button.
	local cell = Instance.new("Frame")
	cell.Name = self.Type
	cell.BackgroundTransparency = 1
	cell.BorderSizePixel = 0
	cell.Visible = self.Visible
	cell.Parent = row.Root
	self.Cell = cell

	-- Fade: fades the button as a whole. it's slightly larger than the cell so the glass rim around the button is not cut off.
	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.Position = UDim2.fromOffset(-bleedX, -bleedY)
	fade.Size = UDim2.new(1, bleedX * 2, 1, bleedY * 2)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.GroupTransparency = self.Visible and 0 or 1
	fade.Parent = cell
	self._fade = fade

	local button = Instance.new("TextButton")
	button.Name = "Surface"
	button.Position = UDim2.fromOffset(bleedX, bleedY)
	button.Size = UDim2.new(1, -bleedX * 2, 1, -bleedY * 2)
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Text = ""
	button.Parent = fade
	self.Instance = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = button

	self._glass = self._janitor:Add(Glass.Apply(button, { Accent = true }))
	Depth.Apply(button, "Button")

	-- Ripples live in a CanvasGroup so they're clipped to the rounded corners.
	local ripples = Instance.new("CanvasGroup")
	ripples.Name = "Ripples"
	ripples.Size = UDim2.fromScale(1, 1)
	ripples.BackgroundTransparency = 1
	ripples.BorderSizePixel = 0
	ripples.ZIndex = 1
	ripples.Active = false
	ripples.Parent = button
	self._ripples = ripples

	local rippleCorner = Instance.new("UICorner")
	rippleCorner.CornerRadius = corner.CornerRadius
	rippleCorner.Parent = ripples

	local content = Instance.new("CanvasGroup")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.GroupTransparency = self.Disabled and 0.55 or 0
	content.ZIndex = 2
	content.Active = false
	content.Parent = button
	self._content = content

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = content

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.new(0, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.RichText = true
	label.FontFace = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = self:_textColor()
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = self.Text
	label.LayoutOrder = 1
	label.Parent = content
	self._label = label

	self._labelLimit = Instance.new("UISizeConstraint")
	self._labelLimit.Parent = label

	if self.Icon ~= nil then
		self._icon = Icons.new(content, {
			Icon = self.Icon,
			Name = self.Text,
			Size = ICON_SIZE,
			Color = self:_textColor(),
		})
		self._icon.Root.LayoutOrder = 0
	end

	self._janitor:Add(content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_fit()
	end))
	self:_fit()

	-- interaction
	local janitor = self._janitor
	janitor:Add(button.MouseEnter:Connect(function()
		self._hover = true
		if not self.Disabled then
			self._glass:SetHover(true)
		end
	end))
	janitor:Add(button.MouseLeave:Connect(function()
		self._hover = false
		self._pressHandled = false
		self._glass:SetHover(false)
		self._glass:SetPressed(false)
	end))
	janitor:Add(button.MouseButton1Down:Connect(function()
		if self.Disabled or Overlay.IsOpen() then
			return
		end
		self._glass:SetPressed(true)
		self:_ripple(true)
		self._pressHandled = true
		self:_click()
	end))
	janitor:Add(button.MouseButton1Up:Connect(function()
		self._glass:SetPressed(false)
	end))
	janitor:Add(button.MouseButton1Click:Connect(function()
		if Overlay.IsOpen() then
			return
		end
		if self._pressHandled then
			self._pressHandled = false
			return
		end
		self:_click()
	end))

	janitor:Add(Tooltip.Attach(button, function()
		if self.Disabled then
			return self.DisabledTooltip
		end
		return self.Tooltip
	end))

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" or key == "Danger" then
			local color = self:_textColor()
			Animation.To(label, "Smooth", { TextColor3 = color })
			if self._icon then
				self._icon:SetColor(color, "Smooth")
			end
		elseif key == "Font" then
			label.FontFace = value
		elseif key == "TextSize" then
			label.TextSize = value
		end
	end))

	-- If the tab or window is destroyed, release the connections.
	janitor:Add(cell.Destroying:Connect(function()
		self:_release()
	end))

	row:Layout(false)
	return self
end

-- An expanding, fading circle from where the button was pressed (or from the middle when it was not pressed with a mouse).
function Button:_ripple(fromMouse)
	if self._destroyed then
		return
	end
	local button = self.Instance
	local size = button.AbsoluteSize
	local origin
	if fromMouse then
		local mouse = UserInputService:GetMouseLocation() - button.AbsolutePosition
		origin = Vector2.new(math.clamp(mouse.X, 0, size.X), math.clamp(mouse.Y, 0, size.Y))
	else
		origin = size / 2
	end
	self._lastRipple = os.clock()

	local reach = math.max(
		(origin - Vector2.new(0, 0)).Magnitude,
		(origin - Vector2.new(size.X, 0)).Magnitude,
		(origin - Vector2.new(0, size.Y)).Magnitude,
		(origin - size).Magnitude
	)

	local circle = Instance.new("Frame")
	circle.Name = "Ripple"
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromOffset(origin.X, origin.Y)
	circle.Size = UDim2.fromOffset(0, 0)
	circle.BackgroundColor3 = self.Dangerous and Theme.Get("Danger") or Theme.Get("Highlight")
	circle.BackgroundTransparency = 0.78
	circle.BorderSizePixel = 0
	circle.Parent = self._ripples

	local circleCorner = Instance.new("UICorner")
	circleCorner.CornerRadius = UDim.new(1, 0)
	circleCorner.Parent = circle

	Animation.To(circle, RIPPLE, { Size = UDim2.fromOffset(reach * 2, reach * 2) })
	Animation.To(circle, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 })
		.Completed:Once(function()
			circle:Destroy()
		end)
end

function Button:_arm()
	self._armed = true
	self._armToken += 1
	local token = self._armToken
	self._glass:SetActive(true)
	Animation.SetText(self._label, SAFETY_TEXT)
	task.delay(SAFETY_SECONDS, function()
		if token == self._armToken then
			self:_disarm()
		end
	end)
end

function Button:_disarm()
	if not self._armed then
		return
	end
	self._armed = false
	self._armToken += 1
	if self._destroyed then
		return
	end
	self._glass:SetActive(false)
	Animation.SetText(self._label, self.Text)
end

function Button:_click()
	if self._destroyed or self.Disabled then
		return
	end
	if os.clock() - self._lastRipple > 0.25 then
		self:_ripple(false) -- clicked externally (via a script or a gamepad)
	end
	if self.Safety and not self._armed then
		self:_arm()
		return
	end
	self:_disarm()

	local func = self.Func
	if func then
		task.spawn(function()
			local ok, err = pcall(func)
			if not ok then
				warn("[Lucent] Button callback error: " .. tostring(err))
			end
		end)
	end
end

-- Sets or clears the icon. icon: any icon source (see Assets/Icons); nil removes it. tint: optional override.
function Button:SetIcon(icon, tint)
	if self._destroyed then
		return
	end
	self.Icon = icon
	if icon == nil then
		if self._icon then
			self._icon:Destroy()
			self._icon = nil
			self:_fit()
		end
		return
	end
	if self._icon then
		self._icon:Set(icon, self.Text, tint)
	else
		self._icon = Icons.new(self._content, {
			Icon = icon,
			Name = self.Text,
			Size = ICON_SIZE,
			Color = self:_textColor(),
			Tint = tint,
		})
		self._icon.Root.LayoutOrder = 0
		self:_fit()
	end
end

function Button:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	self:_disarm()
	Animation.To(self._content, "Smooth", { GroupTransparency = disabled and 0.55 or 0 })
	if disabled then
		self._glass:SetHover(false)
		self._glass:SetPressed(false)
	elseif self._hover then
		self._glass:SetHover(true)
	end
	Tooltip.Refresh(self.Instance)
end

function Button:SetVisible(visible, animate)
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
		self:_disarm()
		self._glass:SetHover(false)
		self._glass:SetPressed(false)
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

-- KeyPickers are on the right edge. Reserve keeps the text clear of anything else.
function Button:_keyHost()
	return {
		Parent = self.Instance,
		Right = SIDE_PADDING,
		Dim = self._content,
		Reserve = function(width)
			if self._destroyed then
				return
			end
			self._keyWidth = width
			local padding = self._content:FindFirstChildOfClass("UIPadding")
			if not padding then
				padding = Instance.new("UIPadding")
				padding.Parent = self._content
			end
			padding.PaddingRight = UDim.new(0, width)
			self:_fit()
		end,
	}
end

-- Chains a KeyPicker onto this button. With SyncState = true, pressing the key clicks the button.
function Button:AddKeyPicker(config)
	assert(not self._destroyed, "Lucent: cannot add a KeyPicker to a destroyed Button")
	return KeyPicker.new(self, config)
end

-- Adds a gear that opens a box of more elements (see Elements/Settings).
function Button:AddSettings(config)
	assert(not self._destroyed, "Lucent: cannot add Settings to a destroyed Button")
	return import("Elements/Settings").new(self, config)
end

-- Adds a SubButton next to this button and returns it. When the row is full, the new button starts a new row instead.
function Button:AddButton(config)
	assert(not self._destroyed, "Lucent: cannot add a button next to a destroyed Button")
	local row = self._row
	if row:CanFit() then
		return Button.new(row.Parent, config, row)
	end
	return Button.new(row.Parent, config)
end

-- Adds an Input next to this button (the button turns into a SubButton) and returns it. When the row is full, the
-- Input starts a new row instead.
function Button:AddInput(config)
	assert(not self._destroyed, "Lucent: cannot add an input next to a destroyed Button")
	local Input = import("Elements/Input") -- loaded on demand: Input itself needs this module
	local row = self._row
	if row:CanFit() then
		self.Type = "SubButton"
		self.Cell.Name = "SubButton"
		return Input.new(row.Parent, config, row)
	end
	return Input.new(row.Parent, config)
end

function Button:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._armToken += 1
	self._visibleToken += 1
	self._janitor:Cleanup()
	self._row:Remove(self)
end

function Button:Destroy()
	if self._destroyed then
		return
	end
	local cell = self.Cell
	self:_release()
	cell:Destroy()
end

Button.Row = Row -- Elements/Input shares the row

return Button
