-- SubTab: a page inside a tab's panel. Its button is placed in the strip under the panel header;
-- selecting it shows its page (and hides the others) while the panel height adjusts to fit.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Icons = import("Assets/Icons")

local PAGE_ORDER = 1000000 -- pages sort after the tab's own (shared) elements

local SubTab = {}
SubTab.__index = SubTab

-- config: Name (required), Icon (any icon source), IconTint (default true)
function SubTab.new(tab, config, order)
	local self = setmetatable({}, SubTab)
	local panel = tab.Panel

	self.Tab = tab
	self.Name = config.Name
	self.Icon = config.Icon
	self.IconTint = config.IconTint ~= false
	self.Order = order
	self.Selected = Signal.new() -- fires when this sub-tab becomes the selected one
	self._janitor = Janitor.new()
	self._selected = false
	self._hover = false

	local button = Instance.new("TextButton")
	button.Name = "SubTab_" .. self.Name
	button.Size = UDim2.fromOffset(0, 26)
	button.AutomaticSize = Enum.AutomaticSize.X
	button.BackgroundColor3 = Theme.Get("Highlight")
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.LayoutOrder = order
	button.Parent = panel.Strip
	self._janitor:Add(button)
	self.Button = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner - 1)
	corner.Parent = button

	-- Content holder: the layout is placed here so the underline can sit freely on the button.
	local holder = Instance.new("Frame")
	holder.Name = "Content"
	holder.Size = UDim2.new(0, 0, 1, 0)
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Parent = button

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = holder

	if config.Icon ~= nil then
		self._icon = Icons.new(holder, {
			Icon = config.Icon,
			Name = self.Name,
			Size = 14,
			Color = Theme.Get("TextMuted"),
			Tint = self.IconTint,
		})
		self._icon.Root.LayoutOrder = 1
	end

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(0, 0, 1, 0)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.BackgroundTransparency = 1
	label.Font = Theme.Get("Font")
	label.Text = self.Name
	label.TextSize = Theme.Get("TextSize") - 1
	label.TextColor3 = Theme.Get("TextMuted")
	label.LayoutOrder = 2
	label.Parent = holder
	self.Label = label

	local underline = Instance.new("Frame")
	underline.Name = "Underline"
	underline.Size = UDim2.new(1, -20, 0, 2)
	underline.AnchorPoint = Vector2.new(0.5, 1)
	underline.Position = UDim2.new(0.5, 0, 1, -1)
	underline.BackgroundColor3 = Theme.Get("Accent")
	underline.BackgroundTransparency = 1
	underline.BorderSizePixel = 0
	underline.Parent = button
	self._underline = underline

	local underlineCorner = Instance.new("UICorner")
	underlineCorner.CornerRadius = UDim.new(1, 0)
	underlineCorner.Parent = underline

	-- The page: a vertical list the developer parents elements into.
	local page = Instance.new("Frame")
	page.Name = "Page_" .. self.Name
	page.Size = UDim2.new(1, 0, 0, 0)
	page.AutomaticSize = Enum.AutomaticSize.Y
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.LayoutOrder = PAGE_ORDER + order
	page.Visible = false
	page.Parent = panel.Content
	self._janitor:Add(page)
	self.Page = page

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Padding = UDim.new(0, 2)
	pageLayout.Parent = page

	self._janitor:Add(button.MouseEnter:Connect(function()
		self._hover = true
		self:_applyVisuals()
	end))
	self._janitor:Add(button.MouseLeave:Connect(function()
		self._hover = false
		self:_applyVisuals()
	end))
	self._janitor:Add(button.Activated:Connect(function()
		tab:SelectSubTab(self)
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Accent" then
			Animation.To(underline, "Smooth", { BackgroundColor3 = Theme.Get("Accent") })
		elseif key == "Text" or key == "TextMuted" or key == "HoverTransparency" then
			self:_applyVisuals()
		elseif key == "Font" then
			label.Font = Theme.Get("Font")
		elseif key == "TextSize" then
			label.TextSize = Theme.Get("TextSize") - 1
		end
	end))

	return self
end

function SubTab:_applyVisuals()
	local active = self._selected
	local color = (active or self._hover) and Theme.Get("Text") or Theme.Get("TextMuted")
	Animation.To(self.Label, "Fast", { TextColor3 = color })
	if self._icon then
		self._icon:SetColor(color, "Fast")
	end

	local hover = Theme.Get("HoverTransparency")
	local background = active and hover or (self._hover and (hover + (1 - hover) * 0.5) or 1)
	Animation.To(self.Button, "Fast", { BackgroundTransparency = background })
	Animation.To(self._underline, "Smooth", { BackgroundTransparency = active and 0 or 1 })
end

-- Called by the Tab; use Tab:SelectSubTab(...) / SubTab:Select() instead.
function SubTab:_setSelected(selected)
	self._selected = selected
	self.Page.Visible = selected
	self:_applyVisuals()
end

-- The Frame elements (buttons, toggles, sliders...) for this page should be parented to.
function SubTab:GetContainer()
	return self.Page
end

function SubTab:IsSelected()
	return self._selected
end

function SubTab:Select()
	self.Tab:SelectSubTab(self)
end

function SubTab:SetName(name)
	self.Name = name
	self.Label.Text = name
	self.Button.Name = "SubTab_" .. name
	self.Page.Name = "Page_" .. name
	if self._icon then
		self._icon:SetName(name)
	end
end

function SubTab:SetIcon(icon, tint)
	self.Icon = icon
	if tint ~= nil then
		self.IconTint = tint
	end
	if self._icon then
		self._icon:Set(icon, self.Name, tint)
	end
end

function SubTab:Destroy()
	self.Selected:Destroy()
	self._janitor:Cleanup()
end

return SubTab
