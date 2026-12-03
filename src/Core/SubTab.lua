-- SubTab: a page inside a tab's panel. Its button is placed in the strip under the panel header;
-- selecting it shows its page (and hides the others) while the panel height adjusts to fit.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Glass = import("Systems/Glass")
local Icons = import("Assets/Icons")
local Textures = import("Assets/Textures")
local Label = import("Elements/Label")
local Divider = import("Elements/Divider")
local Button = import("Elements/Button")
local Toggle = import("Elements/Toggle")
local Input = import("Elements/Input")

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
	self._pageToken = 0

	local button = Instance.new("TextButton")
	button.Name = "SubTab_" .. self.Name
	button.Size = UDim2.fromOffset(0, 26)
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

	self._glass = self._janitor:Add(Glass.Apply(button)) -- The selected sub-tab is the brightest one (its underline carries the accent).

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

	-- The button is sized from its content.
	local function fitButton()
		button.Size = UDim2.fromOffset(holder.AbsoluteSize.X, 26)
	end
	self._janitor:Add(holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitButton))
	fitButton()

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

	-- The selection line grows outward from the bottom center of the button, with a soft glow.
	local underline = Instance.new("Frame")
	underline.Name = "Underline"
	underline.Size = UDim2.new(0, 0, 0, 2)
	underline.AnchorPoint = Vector2.new(0.5, 1)
	underline.Position = UDim2.new(0.5, 0, 1, -1)
	underline.BackgroundColor3 = Theme.Get("Accent")
	underline.BorderSizePixel = 0
	underline.Parent = button
	self._underline = underline

	local underlineCorner = Instance.new("UICorner")
	underlineCorner.CornerRadius = UDim.new(1, 0)
	underlineCorner.Parent = underline

	local glow = Textures.NewGlow(underline, 0.3)
	glow.ImageColor3 = Theme.Get("Accent")
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.new(1, 19, 1, 19)
	self._glow = glow

	-- The page: a vertical list the developer parents elements into.
	local page = Instance.new("CanvasGroup")
	page.Name = "Page_" .. self.Name
	-- The page is a made slightly wider than the content area and padded back in
	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY
	page.Size = UDim2.new(1, bleedX * 2, 0, 0)
	page.AutomaticSize = Enum.AutomaticSize.Y
	page.GroupTransparency = 1
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.LayoutOrder = PAGE_ORDER + order
	page.Visible = false
	page.Parent = panel.Content
	self._janitor:Add(page)
	self.Page = page

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Padding = UDim.new(0, 4)
	pageLayout.Parent = page

	local pagePadding = Instance.new("UIPadding")
	pagePadding.PaddingLeft = UDim.new(0, bleedX)
	pagePadding.PaddingRight = UDim.new(0, bleedX)
	pagePadding.PaddingTop = UDim.new(0, bleedY)
	pagePadding.PaddingBottom = UDim.new(0, bleedY)
	pagePadding.Parent = page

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
			Animation.To(glow, "Smooth", { ImageColor3 = Theme.Get("Accent") })
		elseif key == "GlowTransparency" and self._selected then
			Animation.To(glow, "Smooth", { ImageTransparency = Theme.Get("GlowTransparency") })
		elseif key == "Text" or key == "TextMuted" then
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

	self._glass:SetHover(self._hover)
	self._glass:SetActive(active)
end

-- The line grows from the middle outward on select and collapses back to the middle on deselect.
function SubTab:_applyLine(instant)
	local active = self._selected
	local preset = instant and "Instant" or (active and "Line" or "LineOut")
	Animation.To(self._underline, preset, {
		Size = active and UDim2.new(1, -20, 0, 2) or UDim2.new(0, 0, 0, 2),
	})
	Animation.To(self._glow, instant and "Instant" or (active and "Line" or "LineOut"), {
		ImageTransparency = active and Theme.Get("GlowTransparency") or 1,
	})
end

-- Called by the Tab; use Tab:SelectSubTab(...) / SubTab:Select() instead.
-- animate: true when another page was showing, so the old page fades out before this one fades in.
function SubTab:_setSelected(selected, animate)
	self._selected = selected
	self._pageToken += 1
	local token = self._pageToken
	local page = self.Page

	self:_applyVisuals()
	self:_applyLine(not animate and not selected)

	if selected then
		local function reveal()
			if token ~= self._pageToken then
				return
			end
			page.Visible = true
			Animation.To(page, animate and "Page" or "Instant", { GroupTransparency = 0 })
		end
		if animate then
			task.delay(0.1, reveal)
		else
			reveal()
		end
	elseif page.Visible then
		if animate then
			Animation.To(page, "PageOut", { GroupTransparency = 1 }).Completed:Once(function()
				if token == self._pageToken then
					page.Visible = false
				end
			end)
		else
			page.Visible = false
			page.GroupTransparency = 1
		end
	end
end

-- The Frame elements (buttons, toggles, sliders...) for this page should be parented to.
function SubTab:GetContainer()
	return self.Page
end

-- Adds a Label to the page. config: Text (default nil), Wrap (default true), Size (default 14), Visible (default true).
function SubTab:AddLabel(text, wrap, size, visible)
	return Label.new(self.Page, text, wrap, size, visible)
end

-- Adds a Divider to the page. config: Text (default nil), Margin (default 0), MarginTop and MarginBottom (default Margin).
function SubTab:AddDivider(text, margin, marginTop, marginBottom)
	return Divider.new(self.Page, text, margin, marginTop, marginBottom)
end

-- Adds a Button. config: Text, Func, Icon, Safety, Tooltip, DisabledTooltip, Dangerous, Disabled, Visible.
function SubTab:AddButton(config)
	return Button.new(self.Page, config)
end

-- Adds a Toggle. config: Name, Default, Tooltip, DisabledTooltip, Checkbox, Callback, Dangerous, Disabled, Visible.
function SubTab:AddToggle(config)
	return Toggle.new(self.Page, config)
end

-- Adds an Input. config: Name, Default, InputMode, ClearOnFocus, Placeholder, AllowEmpty, MaxLength, Tooltip, DisabledTooltip,
-- Callback, CallbackOnEnter, Disabled, Visible, and for InputMode = "Numeric" also Minimum, Maximum and Stepper.
function SubTab:AddInput(config)
	return Input.new(self.Page, config)
end

function SubTab:IsSelected()
	return self._selected
end

function SubTab:Select()
	self.Tab:SelectSubTab(self)
end

function SubTab:SetName(name)
	self.Name = name
	Animation.SetText(self.Label, name)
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
