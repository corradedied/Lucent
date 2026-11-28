-- TabButton: one row in the core window. Shows the tab icon + name and the arrow that turns
-- downward while the tab's panel is open. The row is a pane of glass (Systems/Glass): faint at rest,
-- brighter on hover, accent-tinted while its panel is open.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Glass = import("Systems/Glass")
local Icons = import("Assets/Icons")
local Textures = import("Assets/Textures")
local Chevron = import("Core/Chevron")

local TabButton = {}
TabButton.__index = TabButton

function TabButton.new(tab, parent)
	local self = setmetatable({}, TabButton)
	local layout = Theme.Layout

	self.Tab = tab
	self.Clicked = Signal.new()
	self._janitor = Janitor.new()
	self._open = false
	self._hover = false

	local row = Instance.new("TextButton")
	row.Name = "Tab_" .. tab.Name
	row.Size = UDim2.new(1, 0, 0, layout.RowHeight)
	row.BorderSizePixel = 0
	row.AutoButtonColor = false
	row.Text = ""
	row.LayoutOrder = tab.Order
	row.Parent = parent
	self._janitor:Add(row)
	self.Root = row

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, layout.RowCorner)
	corner.Parent = row

	self._glass = self._janitor:Add(Glass.Apply(row, { Accent = true }))

	self.Icon = Icons.new(row, {
		Icon = tab.Icon,
		Name = tab.Name,
		Size = layout.IconSize,
		Color = Theme.Get("Text"),
		Tint = tab.IconTint,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
	})

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, -72, 1, 0)
	label.Position = UDim2.fromOffset(14 + layout.IconSize + 10, 0)
	label.BackgroundTransparency = 1
	label.Font = Theme.Get("Font")
	label.Text = tab.Name
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = Theme.Get("Text")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = row
	self.Label = label

	self.Chevron = Chevron.new(row, {
		Position = UDim2.new(1, -18, 0.5, 0),
		Color = Theme.Get("TextMuted"),
	})

	-- Glowing accent bar on the left edge while the tab is open.
	local indicator = Instance.new("Frame")
	indicator.Name = "Indicator"
	indicator.Size = UDim2.fromOffset(3, 0)
	indicator.AnchorPoint = Vector2.new(0, 0.5)
	indicator.Position = UDim2.new(0, 3, 0.5, 0)
	indicator.BackgroundColor3 = Theme.Get("Accent")
	indicator.BorderSizePixel = 0
	indicator.Parent = row
	self._indicator = indicator

	local indicatorCorner = Instance.new("UICorner")
	indicatorCorner.CornerRadius = UDim.new(1, 0)
	indicatorCorner.Parent = indicator

	local glow = Textures.NewGlow(indicator, 0.3)
	glow.ImageColor3 = Theme.Get("Accent")
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.new(1, 19, 1, 19)
	self._glow = glow

	self._janitor:Add(row.MouseEnter:Connect(function()
		self._hover = true
		self:_applyBackground()
	end))
	self._janitor:Add(row.MouseLeave:Connect(function()
		self._hover = false
		self:_applyBackground()
	end))
	self._janitor:Add(row.MouseButton1Down:Connect(function()
		self._glass:SetPressed(true)
	end))
	self._janitor:Add(row.MouseButton1Up:Connect(function()
		self._glass:SetPressed(false)
	end))
	self._janitor:Add(row.Activated:Connect(function()
		self.Clicked:Fire()
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Accent" or key == "Text" or key == "TextMuted" then
			self:_applyColors()
			if key == "Accent" then
				Animation.To(self._indicator, "Smooth", { BackgroundColor3 = Theme.Get("Accent") })
				Animation.To(self._glow, "Smooth", { ImageColor3 = Theme.Get("Accent") })
			end
		elseif key == "GlowTransparency" and self._open then
			Animation.To(self._glow, "Smooth", { ImageTransparency = Theme.Get("GlowTransparency") })
		elseif key == "TextSize" then
			label.TextSize = Theme.Get("TextSize")
		elseif key == "Font" then
			label.Font = Theme.Get("Font")
		end
	end))

	return self
end

function TabButton:_applyBackground()
	self._glass:SetHover(self._hover)
	self._glass:SetActive(self._open)
end

function TabButton:_applyColors()
	local open = self._open
	local main = open and Theme.Get("Accent") or Theme.Get("Text")
	local arrow = open and Theme.Get("Accent") or Theme.Get("TextMuted")
	Animation.To(self.Label, "Smooth", { TextColor3 = main })
	self.Icon:SetColor(main, "Smooth")
	self.Chevron:SetColor(arrow)
end

-- Marks the row open/closed: accent colors + the arrow tweens to point down (or back to right).
function TabButton:SetOpen(open)
	if self._open == open then
		return
	end
	self._open = open
	self:_applyColors()
	self:_applyBackground()
	self.Chevron:SetRotation(open and 90 or 0)
	Animation.To(self._indicator, "Line", { Size = UDim2.fromOffset(3, open and 16 or 0) })
	Animation.To(self._glow, "Smooth", { ImageTransparency = open and Theme.Get("GlowTransparency") or 1 })
end

function TabButton:SetName(name)
	Animation.SetText(self.Label, name)
	self.Root.Name = "Tab_" .. name
end

function TabButton:SetIcon(icon, tint)
	self.Icon:Set(icon, self.Tab.Name, tint)
end

function TabButton:Destroy()
	self.Clicked:Destroy()
	self._janitor:Cleanup()
end

return TabButton
