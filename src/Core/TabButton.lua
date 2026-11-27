-- TabButton: one row in the core window. Shows the tab icon + name and the arrow that turns
-- downward while the tab's panel is open.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Icons = import("Assets/Icons")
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
	row.BackgroundColor3 = Theme.Get("Highlight")
	row.BackgroundTransparency = 1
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

	self._janitor:Add(row.MouseEnter:Connect(function()
		self._hover = true
		self:_applyBackground()
	end))
	self._janitor:Add(row.MouseLeave:Connect(function()
		self._hover = false
		self:_applyBackground()
	end))
	self._janitor:Add(row.MouseButton1Down:Connect(function()
		Animation.To(row, "Fast", { BackgroundTransparency = Theme.Get("PressTransparency") })
	end))
	self._janitor:Add(row.MouseButton1Up:Connect(function()
		self:_applyBackground()
	end))
	self._janitor:Add(row.Activated:Connect(function()
		self.Clicked:Fire()
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Accent" or key == "Text" or key == "TextMuted" then
			self:_applyColors()
		elseif key == "TextSize" then
			label.TextSize = Theme.Get("TextSize")
		elseif key == "Font" then
			label.Font = Theme.Get("Font")
		end
	end))

	return self
end

function TabButton:_applyBackground()
	Animation.To(self.Root, "Fast", {
		BackgroundTransparency = self._hover and Theme.Get("HoverTransparency") or 1,
	})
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
	self.Chevron:SetRotation(open and 90 or 0)
end

function TabButton:SetName(name)
	self.Label.Text = name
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
