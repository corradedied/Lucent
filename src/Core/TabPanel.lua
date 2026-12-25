-- TabPanel: the floating, draggable panel a tab opens. The header doesn't move while the body
-- expands downward (and collapses back up); clicking the header folds/unfolds the body.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Glass = import("Systems/Glass")
local Draggable = import("Systems/Draggable")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Icons = import("Assets/Icons")
local Chevron = import("Core/Chevron")

local TabPanel = {}
TabPanel.__index = TabPanel

function TabPanel.new(tab, window)
	local self = setmetatable({}, TabPanel)
	local layout = Theme.Layout

	self.Tab = tab
	self.Window = window
	self.Shown = false -- logically open (fading in / visible)
	self.MenuVisible = window:IsVisible() -- the whole menu is showing
	self.Collapsed = false
	self.Placed = false -- has been given its first position
	self.CollapsedChanged = Signal.new()
	self._janitor = Janitor.new()
	self._token = 0

	local panel = Acrylic.CreatePanel(window:GetGui(), { Name = "Panel_" .. tab.Name, Blur = 1 })
	self._janitor:Add(panel)
	self.Root = panel.Root
	self.Root.Visible = false
	self.Root.Active = true

	-- Header -----------------------------------------------------------------------------
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, layout.HeaderHeight)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.Active = true
	header.LayoutOrder = 1
	header.Parent = panel.Stack

	self.Icon = Icons.new(header, {
		Icon = tab.Icon,
		Name = tab.Name,
		Size = layout.IconSize,
		Color = Theme.Get("Text"),
		Tint = tab.IconTint,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
	})

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -72, 1, 0)
	title.Position = UDim2.fromOffset(14 + layout.IconSize + 10, 0)
	title.BackgroundTransparency = 1
	title.FontFace = Theme.Get("Font")
	title.Text = tab.Name
	title.TextSize = Theme.Get("TextSize")
	title.TextColor3 = Theme.Get("Text")
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = header
	self.Title = title

	self.Chevron = Chevron.new(header, {
		Position = UDim2.new(1, -18, 0.5, 0),
		Color = Theme.Get("TextMuted"),
	})

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.Position = UDim2.new(0, 0, 1, -1)
	divider.BackgroundColor3 = Theme.Get("StrokeColor")
	divider.BackgroundTransparency = 1
	divider.BorderSizePixel = 0
	divider.Parent = header
	Glass.FadeDivider(divider)
	self._divider = divider

	-- Body (clipped; its height is what animates) --------------------------------------------
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ClipsDescendants = true
	body.LayoutOrder = 2
	body.Parent = panel.Stack
	self._body = body

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, 0, 0, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Parent = body
	self.Content = content

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center -- the strip and pages are made slightly wider than the content (see RimBleedX)
	list.Padding = UDim.new(0, 4) -- glass rows need some space between their rims
	list.Parent = content
	self._list = list

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, layout.Padding)
	padding.PaddingBottom = UDim.new(0, layout.Padding + 2)
	padding.PaddingLeft = UDim.new(0, layout.Padding)
	padding.PaddingRight = UDim.new(0, layout.Padding)
	padding.Parent = content

	-- Strip for sub-tab buttons; only shown once the tab has a sub-tab (see Tab:AddSubTab).
	local strip = Instance.new("ScrollingFrame")
	strip.Name = "SubTabs"
	-- The strip is RimBleedX wider on each side and padded back in
	strip.Size = UDim2.new(1, layout.RimBleedX * 2, 0, 36)
	strip.BackgroundTransparency = 1
	strip.BorderSizePixel = 0
	strip.ScrollBarThickness = 0
	strip.ScrollingDirection = Enum.ScrollingDirection.X
	strip.AutomaticCanvasSize = Enum.AutomaticSize.X
	strip.CanvasSize = UDim2.new()
	strip.LayoutOrder = -1
	strip.Visible = false
	strip.Parent = content
	self.Strip = strip

	local stripLayout = Instance.new("UIListLayout")
	stripLayout.FillDirection = Enum.FillDirection.Horizontal
	stripLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	stripLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stripLayout.Padding = UDim.new(0, 4)
	stripLayout.Parent = strip

	local stripPadding = Instance.new("UIPadding")
	stripPadding.PaddingTop = UDim.new(0, 3)
	stripPadding.PaddingLeft = UDim.new(0, layout.RimBleedX)
	stripPadding.PaddingRight = UDim.new(0, layout.RimBleedX)
	stripPadding.Parent = strip

	-- Content grew/shrank (elements added, dropdown opened...): follow it smoothly while open.
	local function onContentChanged()
		if self.Shown and not self.Collapsed then
			self:_sync("Smooth")
		end
	end
	self._janitor:Add(content:GetPropertyChangedSignal("AbsoluteSize"):Connect(onContentChanged))
	self._janitor:Add(list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(onContentChanged))

	-- Dragging by the header; a click (no movement) folds/unfolds the body.
	self._drag = Draggable.new(header, self.Root, {
		Bounds = window:GetGui(),
		Smoothing = function()
			return window:GetDragSmoothing()
		end,
		OnBegan = function()
			window:Raise(self.Root)
		end,
		OnClick = function()
			self:SetCollapsed(not self.Collapsed)
		end,
	})
	self._janitor:Add(self._drag)

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "TextSize" then
			title.TextSize = Theme.Get("TextSize")
		elseif key == "Font" then
			title.FontFace = Theme.Get("Font")
		elseif key == "StrokeColor" then
			divider.BackgroundColor3 = Theme.Get("StrokeColor")
		elseif key == "Text" or key == "TextMuted" or key == "Accent" then
			local open = self.Shown and not self.Collapsed
			Animation.To(title, "Smooth", { TextColor3 = Theme.Get("Text") })
			self.Icon:SetColor(self.Shown and Theme.Get("Accent") or Theme.Get("Text"), "Smooth")
			self.Chevron:SetColor(open and Theme.Get("Accent") or Theme.Get("TextMuted"))
		end
	end))

	return self
end

function TabPanel:_targetHeight()
	if self._list.AbsoluteContentSize.Y <= 0 then
		return 0 -- nothing inside: the panel is just its header
	end
	return self.Content.AbsoluteSize.Y
end

function TabPanel:_sync(preset)
	local height = (self.Shown and not self.Collapsed) and self:_targetHeight() or 0
	Animation.To(self._body, preset, { Size = UDim2.new(1, 0, 0, height) })
end

function TabPanel:_setDivider(visible)
	Animation.To(self._divider, "Smooth", {
		BackgroundTransparency = visible and Theme.Get("DividerTransparency") or 1,
	})
end

function TabPanel:SetPosition(x, y)
	self.Root.Position = UDim2.fromOffset(x, y)
	self.Placed = true
end

-- Fades the panel to match its state: visible only while the tab is open AND the menu is showing.
function TabPanel:_present(preset)
	self._token += 1
	local token = self._token

	if self.Shown and self.MenuVisible then
		self.Root.Visible = true
		Animation.To(self.Root, preset, { GroupTransparency = 0 })
	else
		local fade = Animation.To(self.Root, preset, { GroupTransparency = 1 })
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and token == self._token then
				self.Root.Visible = false
			end
		end)
	end
end

-- Fades the panel in and expands the body downward.
function TabPanel:Show()
	self.Shown = true
	self.Collapsed = false

	self:_present("Smooth")
	self.Chevron:SetRotation(90)
	self.Chevron:SetColor(Theme.Get("Accent"))
	self.Icon:SetColor(Theme.Get("Accent"), "Smooth")
	self:_setDivider(true)
	self:_sync("Expand")
end

-- Collapses the body upward, fades out, then hides the panel.
function TabPanel:Hide()
	self.Shown = false

	self.Chevron:SetRotation(0)
	self.Chevron:SetColor(Theme.Get("TextMuted"))
	self.Icon:SetColor(Theme.Get("Text"), "Smooth")
	self:_setDivider(false)
	self:_sync("Collapse")
	self:_present("Collapse")
end

-- The window's menu toggled: fade this panel with it without touching its open/collapsed state.
function TabPanel:SetMenuVisible(visible)
	if self.MenuVisible == visible then
		return
	end
	self.MenuVisible = visible
	self:_present(visible and "Show" or "Hide")
end

function TabPanel:SetStripVisible(visible)
	self.Strip.Visible = visible
end

function TabPanel:SetCollapsed(collapsed)
	if not self.Shown or self.Collapsed == collapsed then
		return
	end
	self.Collapsed = collapsed
	self.Chevron:SetRotation(collapsed and 0 or 90)
	self:_setDivider(not collapsed)
	self:_sync(collapsed and "Collapse" or "Expand")
	self.CollapsedChanged:Fire(collapsed)
end

function TabPanel:SetWidth(width, animate)
	local goal = UDim2.fromOffset(width, 0)
	if animate == false then
		self.Root.Size = goal
	else
		Animation.To(self.Root, "Glide", { Size = goal })
	end
end

function TabPanel:SetName(name)
	Animation.SetText(self.Title, name)
	self.Root.Name = "Panel_" .. name
end

function TabPanel:SetIcon(icon, tint)
	self.Icon:Set(icon, self.Tab.Name, tint)
end

function TabPanel:Destroy()
	self._token += 1
	self.CollapsedChanged:Destroy()
	self._janitor:Cleanup()
end

return TabPanel
