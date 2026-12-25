-- Glass: the frosted-glass look shared by everything that sits on a panel (tab rows, sub-tabs,
-- option rows, chips). Elements are inside a panel's CanvasGroup, where UIBlur doesn't work, so the effect is built from layers:
--   fill    a translucent tint whose transparency follows the hover / press / active state
--   sheen   a top-lit gradient that gives the pane its "thick glass" body
--   rim     a 1px gradient stroke that is bright on the top-left edge and fades away (light catching an edge)
-- The panels' background blur (Systems/Effects/Blur) then shows through all of it.
--
--   local glass = Glass.Apply(frame, { Kind = "Raised" })      -- "Inset" for darker wells / chips
--   glass:SetHover(true) / :SetPressed(true) / :SetActive(true)
--   Glass.Interactive(button, { Kind = "Raised" })              -- Apply + hover/press wiring
--   Glass.Chip(parent, "RIGHTSHIFT")                            -- small inset badge, as used for keybinds
--
-- Every value comes from the Theme (Glass* keys) and follows live Theme changes.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Quality = import("Systems/Quality")

local Glass = {}
Glass.__index = Glass

-- The rim fades from bright (top-left) through nothing (middle) to a faint bounce light (bottom-right).
local RIM = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.35, 0.62),
	NumberSequenceKeypoint.new(0.7, 0.82),
	NumberSequenceKeypoint.new(1, 0.45),
})

-- The sheen is strongest at the top and gone by the middle. Its intensity is the frame's own
-- BackgroundTransparency, so it tweens like any other property.
local SHEEN = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.45, 0.72),
	NumberSequenceKeypoint.new(1, 1),
})

local function cornerOf(object, fallback)
	local existing = object:FindFirstChildOfClass("UICorner")
	if existing then
		return existing.CornerRadius
	end
	local radius = UDim.new(0, fallback or Theme.Layout.RowCorner)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
	return radius
end

-- Works out the look for the current state.
-- Returns fill color, fill transparency, rim color, rim transparency, sheen transparency.
function Glass:_look()
	local state = self._state
	local level = state.Pressed and 3 or (state.Hover and 2 or 1)

	if self._lookFn then
		return self._lookFn(state, level)
	end

	if self.Kind == "Inset" then
		local base = Theme.Get("GlassInsetTransparency")
		local fill = { base, base - 0.1, base - 0.2 }
		local rim = Theme.Get("GlassRimTransparency")
		local rimLevels = { rim - 0.1, rim - 0.2, rim - 0.3 }
		if state.Active and self.Accent then
			local accent = Theme.Get("Accent")
			return accent, 0.78 - 0.06 * (level - 1), accent, 0.3, 0.92
		end
		return Theme.Get("GlassInsetColor"), fill[level], Theme.Get("Highlight"), rimLevels[level], 0.96
	end

	local base = Theme.Get("GlassTransparency")
	local fill = { base, Theme.Get("GlassHoverTransparency"), Theme.Get("GlassPressTransparency") }
	local rim = Theme.Get("GlassRimTransparency")
	local rimLevels = { rim, rim - 0.18, rim - 0.28 }
	local sheen = Theme.Get("GlassSheenTransparency")
	local sheenLevels = { sheen, sheen - 0.08, sheen - 0.14 }

	if state.Active then
		if self.Accent then
			-- accent glass: tinted fill and an accent-colored rim
			local accent = Theme.Get("Accent")
			return accent, 0.84 - 0.06 * (level - 1), accent, 0.38 - 0.06 * (level - 1), sheenLevels[level] - 0.04
		end
		-- bright glass: the same white pane, one step lighter
		local lifted = math.min(level + 1, 3)
		return Theme.Get("Highlight"), fill[lifted], Theme.Get("Highlight"), rimLevels[lifted], sheenLevels[lifted]
	end

	return Theme.Get("Highlight"), fill[level], Theme.Get("Highlight"), rimLevels[level], sheenLevels[level]
end

function Glass:Refresh(instant)
	if self._destroyed then
		return
	end
	local fillColor, fillTransparency, rimColor, rimTransparency, sheenTransparency = self:_look()

	-- On Low quality the state changes don't tweens, and the sheen and rim aren't drawn at all.
	if instant or Quality.IsLow() then
		-- set directly: a zero-length tween would still show the default (opaque) fill for a frame
		local object, rim, sheen = self.Object, self.Rim, self.Sheen
		object.BackgroundColor3 = fillColor
		object.BackgroundTransparency = fillTransparency
		rim.Color = rimColor
		rim.Transparency = rimTransparency
		sheen.BackgroundTransparency = sheenTransparency
		return
	end

	Animation.To(self.Object, "Fast", {
		BackgroundColor3 = fillColor,
		BackgroundTransparency = fillTransparency,
	})
	Animation.To(self.Rim, "Fast", { Color = rimColor, Transparency = rimTransparency })
	Animation.To(self.Sheen, "Fast", { BackgroundTransparency = sheenTransparency })
end

function Glass:_set(key, value)
	if self._state[key] == value then
		return
	end
	self._state[key] = value
	self:Refresh()
end

function Glass:SetHover(hover)
	self:_set("Hover", hover and true or false)
end

function Glass:SetPressed(pressed)
	self:_set("Pressed", pressed and true or false)
end

function Glass:SetDisabled(disabled)
	self:_set("Disabled", disabled and true or false)
end

function Glass:SetActive(active)
	self:_set("Active", active and true or false)
end

function Glass:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Cleanup()
end

-- object: any GuiObject with a background that has no UIListLayout of its own
-- (the sheen layer is a child and would join the list). options:
--   Kind    "Raised" (default, a light pane) or "Inset" (a darker well, for chips and inputs)
--   Accent 	true: the active state turns accent-colored instead of simply brighter
--   Corner		corner radius in pixels when the object has no UICorner yet
--   Look		function(state, level) -> fill color, fill transparency, rim color, rim transparency, sheen transparency;
--			replaces the built-in look (state: Hover, Pressed, Active, Disabled; level: 1 rest, 2 hover, 3 pressed)
function Glass.Apply(object, options)
	options = options or {}
	local self = setmetatable({}, Glass)
	self.Object = object
	self._lookFn = options.Look
	self.Kind = options.Kind or "Raised"
	self.Accent = options.Accent == true
	self._state = { Hover = false, Pressed = false, Active = options.Active == true }
	self._janitor = Janitor.new()
	self._destroyed = false

	local radius = cornerOf(object, options.Corner)
	object.BorderSizePixel = 0

	local sheen = Instance.new("Frame")
	sheen.Name = "GlassSheen"
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BackgroundTransparency = 1
	sheen.BorderSizePixel = 0
	sheen.Active = false
	sheen.ZIndex = 0
	sheen.Parent = object
	self._janitor:Add(sheen)
	self.Sheen = sheen

	-- A UIPadding on the object insets every child, the sheen included. Counter it so
	-- the sheen always covers the whole pane.
	local paddingConnections = {}
	local function fitPadding()
		local padding = object:FindFirstChildOfClass("UIPadding")
		if not padding then
			sheen.Position = UDim2.new()
			sheen.Size = UDim2.fromScale(1, 1)
			return
		end
		local size = object.AbsoluteSize
		local left = padding.PaddingLeft.Offset + padding.PaddingLeft.Scale * size.X
		local right = padding.PaddingRight.Offset + padding.PaddingRight.Scale * size.X
		local top = padding.PaddingTop.Offset + padding.PaddingTop.Scale * size.Y
		local bottom = padding.PaddingBottom.Offset + padding.PaddingBottom.Scale * size.Y
		sheen.Position = UDim2.fromOffset(-left, -top)
		sheen.Size = UDim2.new(1, left + right, 1, top + bottom)
	end
	local function bindPadding()
		for _, connection in ipairs(paddingConnections) do
			connection:Disconnect()
		end
		table.clear(paddingConnections)
		fitPadding()
		local padding = object:FindFirstChildOfClass("UIPadding")
		if padding then
			for _, property in ipairs({ "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" }) do
				table.insert(paddingConnections, padding:GetPropertyChangedSignal(property):Connect(fitPadding))
			end
			-- scale-based padding depends on the object's size
			table.insert(paddingConnections, object:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPadding))
		end
	end
	bindPadding()
	self._janitor:Add(object.ChildAdded:Connect(function(child)
		if child:IsA("UIPadding") then
			bindPadding()
		end
	end))
	self._janitor:Add(object.ChildRemoved:Connect(function(child)
		if child:IsA("UIPadding") then
			bindPadding()
		end
	end))
	self._janitor:Add(function()
		for _, connection in ipairs(paddingConnections) do
			connection:Disconnect()
		end
		table.clear(paddingConnections)
	end)

	local sheenCorner = Instance.new("UICorner")
	sheenCorner.CornerRadius = radius
	sheenCorner.Parent = sheen

	local sheenGradient = Instance.new("UIGradient")
	sheenGradient.Rotation = 90
	sheenGradient.Transparency = SHEEN
	sheenGradient.Parent = sheen

	local rim = Instance.new("UIStroke")
	rim.Name = "GlassRim"
	rim.Thickness = 1
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- never the text of a TextButton
	rim.Color = Theme.Get("Highlight")
	rim.Transparency = 1
	rim.Parent = object
	self._janitor:Add(rim)
	self.Rim = rim

	local rimGradient = Instance.new("UIGradient")
	rimGradient.Rotation = 35
	rimGradient.Transparency = RIM
	rimGradient.Parent = rim

	-- Low quality: the sheen layer and the rim are the extra work of the glass, and are left out.
	local function applyQuality()
		local full = not Quality.IsLow()
		sheen.Visible = full
		rim.Enabled = full
		self:Refresh(true)
	end
	applyQuality()
	self._janitor:Add(Quality.Changed:Connect(applyQuality))

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key:sub(1, 5) == "Glass" or key == "Accent" or key == "Highlight" then
			self:Refresh()
		end
	end))
	self._janitor:Add(object.Destroying:Connect(function()
		self:Destroy()
	end))

	return self
end

-- Apply + mouse wiring for plain buttons: hover and press states follow the cursor.
-- Returns the glass handle; Glass.Interactive(...).Object is the button.
function Glass.Interactive(button, options)
	local self = Glass.Apply(button, options)
	local janitor = self._janitor
	janitor:Add(button.MouseEnter:Connect(function()
		self:SetHover(true)
	end))
	janitor:Add(button.MouseLeave:Connect(function()
		self:SetHover(false)
		self:SetPressed(false)
	end))
	janitor:Add(button.MouseButton1Down:Connect(function()
		self:SetPressed(true)
	end))
	janitor:Add(button.MouseButton1Up:Connect(function()
		self:SetPressed(false)
	end))
	return self
end

-- A small inset badge ("RIGHTSHIFT", a value, a count). Returns the badge Frame and its glass handle;
-- the badge sizes itself to the text. Parent/position it however you like.
function Glass.Chip(parent, text, options)
	options = options or {}

	local chip = Instance.new("Frame")
	chip.Name = "Chip"
	chip.Size = UDim2.fromOffset(0, options.Height or 20)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.AnchorPoint = options.AnchorPoint or Vector2.zero
	chip.Position = options.Position or UDim2.new()
	chip.BackgroundTransparency = 1
	chip.LayoutOrder = options.LayoutOrder or 0
	chip.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = chip

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(0, 0, 1, 0)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Get("FontBold")
	label.Text = text
	label.TextSize = Theme.Get("TextSize") - 3
	label.TextColor3 = Theme.Get("Text")
	label.Parent = chip

	-- padding lives on the label: on the chip it would also shrink the glass layers
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = label

	local glass = Glass.Apply(chip, { Kind = "Inset", Accent = options.Accent })

	glass._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Text" then
			Animation.To(label, "Smooth", { TextColor3 = Theme.Get("Text") })
		elseif key == "FontBold" then
			label.FontFace = Theme.Get("FontBold")
		elseif key == "TextSize" then
			label.TextSize = Theme.Get("TextSize") - 3
		end
	end))

	return chip, glass, label
end

-- Fades a 1px divider out toward both ends so it reads as a light line on glass, not a ruler.
function Glass.FadeDivider(divider)
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0),
		NumberSequenceKeypoint.new(0.88, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = divider
	return gradient
end

return Glass
