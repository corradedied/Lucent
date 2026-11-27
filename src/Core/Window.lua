-- Window: the core window. Always present; lists every tab vertically, owns tab creation and
-- the menu's visibility (toggle key, fade, animated background blur).
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Draggable = import("Systems/Draggable")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Icons = import("Assets/Icons")
local Tab = import("Core/Tab")

local Window = {}
Window.__index = Window

local DEFAULT_TOGGLE_KEY = Enum.KeyCode.RightShift

local function toKeyCode(key)
	if key == false then
		return nil
	end
	if key == nil then
		return DEFAULT_TOGGLE_KEY
	end
	if typeof(key) == "EnumItem" then
		return key
	end
	if type(key) == "string" then
		local ok, found = pcall(function()
			return Enum.KeyCode[key]
		end)
		if ok then
			return found
		end
	end
	return DEFAULT_TOGGLE_KEY
end

-- config (all optional):
--   Title, Subtitle -> header text (the title is shown in capitals)
--   Logo -> any icon source (see Assets/Icons); false hides it; default is the Lucent mark
--   LogoSize -> logo size in pixels (default Theme.Layout.LogoSize)
--   Position (Vector2), Width (number)
--   Draggable              default true
--   ToggleKey              Enum.KeyCode or its name; false disables the hotkey (default RightShift)
--   Visible                default true
--   Blur, BlurSize         animated background blur while open (default true / Theme "BlurSize")
function Window.new(gui, config)
	config = config or {}
	local self = setmetatable({}, Window)
	local layout = Theme.Layout

	self.Gui = gui
	self.Tabs = {}
	self.TabAdded = Signal.new()
	self.TabRemoved = Signal.new()
	self.VisibleChanged = Signal.new() -- (visible)
	self._order = 0
	self._z = 1
	self._janitor = Janitor.new()
	self._visible = false
	self._fadeToken = 0
	self._title = config.Title or "Lucent"
	self._subtitle = config.Subtitle
	self._logoSource = config.Logo
	if self._logoSource == nil then
		self._logoSource = Icons.Logo
	end
	self._logoSize = config.LogoSize or layout.LogoSize
	self._toggleKey = toKeyCode(config.ToggleKey)

	self.Blur = Acrylic.Blur.new(gui, { Enabled = config.Blur ~= false, Size = config.BlurSize })
	self._janitor:Add(self.Blur)

	local position = config.Position or Vector2.new(24, 72)
	local panel = Acrylic.CreatePanel(gui, {
		Name = "Core",
		Width = config.Width,
		Position = UDim2.fromOffset(position.X, position.Y),
	})
	self._janitor:Add(panel)
	self.Root = panel.Root
	self.Root.ZIndex = 1
	self.Root.Active = true

	-- Header: logo + title/subtitle. Dragging it moves the whole core window.
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.Active = true
	header.LayoutOrder = 1
	header.Parent = panel.Stack
	self._header = header

	local textHolder = Instance.new("Frame")
	textHolder.Name = "Text"
	textHolder.BackgroundTransparency = 1
	textHolder.BorderSizePixel = 0
	textHolder.Parent = header
	self._textHolder = textHolder

	local textLayout = Instance.new("UIListLayout")
	textLayout.SortOrder = Enum.SortOrder.LayoutOrder
	textLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	textLayout.Padding = UDim.new(0, 1)
	textLayout.Parent = textHolder

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, layout.TitleSize + 3)
	title.BackgroundTransparency = 1
	title.Font = Theme.Get("FontBold")
	title.TextSize = layout.TitleSize
	title.TextColor3 = Theme.Get("Text")
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.LayoutOrder = 1
	title.Parent = textHolder
	self._titleLabel = title

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.Size = UDim2.new(1, 0, 0, layout.SubtitleSize + 3)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Theme.Get("Font")
	subtitle.TextSize = layout.SubtitleSize
	subtitle.TextColor3 = Theme.Get("TextMuted")
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.LayoutOrder = 2
	subtitle.Parent = textHolder
	self._subtitleLabel = subtitle

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = Theme.Get("StrokeColor")
	divider.BackgroundTransparency = Theme.Get("DividerTransparency")
	divider.BorderSizePixel = 0
	divider.LayoutOrder = 2
	divider.Parent = panel.Stack
	self._divider = divider

	-- Vertical list of tab rows.
	local list = Instance.new("Frame")
	list.Name = "Tabs"
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.LayoutOrder = 3
	list.Parent = panel.Stack
	self._list = list

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 2)
	listLayout.Parent = list

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, layout.Padding)
	padding.PaddingBottom = UDim.new(0, layout.Padding)
	padding.PaddingLeft = UDim.new(0, layout.Padding)
	padding.PaddingRight = UDim.new(0, layout.Padding)
	padding.Parent = list

	self:SetTitle(self._title)
	self:SetSubtitle(self._subtitle)
	self:SetLogo(self._logoSource)

	self._drag = Draggable.new(header, self.Root, {
		Bounds = gui,
		Enabled = config.Draggable ~= false,
		OnBegan = function()
			self:Raise(self.Root)
		end,
	})
	self._janitor:Add(self._drag)

	self._janitor:Add(Services.UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not self._toggleKey then
			return
		end
		if input.KeyCode == self._toggleKey then
			self:Toggle()
		end
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Accent" then
			if self._logo then
				self._logo:SetColor(Theme.Get("Accent"), "Smooth")
			end
		elseif key == "Text" then
			Animation.To(title, "Smooth", { TextColor3 = Theme.Get("Text") })
		elseif key == "TextMuted" then
			Animation.To(subtitle, "Smooth", { TextColor3 = Theme.Get("TextMuted") })
		elseif key == "FontBold" then
			title.Font = Theme.Get("FontBold")
		elseif key == "Font" then
			subtitle.Font = Theme.Get("Font")
		elseif key == "StrokeColor" then
			divider.BackgroundColor3 = Theme.Get("StrokeColor")
		elseif key == "DividerTransparency" then
			divider.BackgroundTransparency = Theme.Get("DividerTransparency")
		end
	end))

	if config.Visible ~= false then
		self:SetVisible(true)
	else
		self.Root.Visible = false
	end

	return self
end

-- Header ----------------------------------------------------------------------------------------

function Window:_layoutHeader()
	local layout = Theme.Layout
	local hasLogo = self._logo ~= nil
	local hasSubtitle = self._subtitle ~= nil and self._subtitle ~= ""

	local height = layout.HeaderHeight
	if hasLogo then
		height = math.max(height, self._logoSize + 16)
	elseif hasSubtitle then
		height = math.max(height, 52)
	end
	self._header.Size = UDim2.new(1, 0, 0, height)

	local textX = hasLogo and (14 + self._logoSize + 12) or 16
	self._textHolder.Position = UDim2.fromOffset(textX, 0)
	self._textHolder.Size = UDim2.new(1, -(textX + 12), 1, 0)
	self._subtitleLabel.Visible = hasSubtitle
end

function Window:SetTitle(text)
	self._title = tostring(text or "")
	self._titleLabel.Text = string.upper(self._title)
	if self._logo then
		self._logo:SetName(self._title)
	end
end

function Window:SetSubtitle(text)
	if text == false then
		text = nil
	end
	self._subtitle = text and tostring(text) or nil
	self._subtitleLabel.Text = self._subtitle or ""
	self:_layoutHeader()
end

-- Any icon source (see Assets/Icons). false/nil-like removes the logo.
function Window:SetLogo(source, tint)
	self._logoSource = source
	if source == false then
		if self._logo then
			self._logo:Destroy()
			self._logo = nil
		end
		self:_layoutHeader()
		return
	end

	if not self._logo then
		self._logo = Icons.new(self._header, {
			Icon = source,
			Name = self._title,
			Size = self._logoSize,
			Color = Theme.Get("Accent"),
			Tint = tint == true, -- the logo keeps its own colors unless asked otherwise
			Fallback = "dot",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
		})
		self._logo.Root.Name = "Logo"
	else
		self._logo:Set(source, self._title, tint == true)
	end
	self:_layoutHeader()
end

function Window:SetLogoSize(size)
	self._logoSize = math.clamp(size, 16, 96)
	if self._logo then
		self._logo:SetSize(self._logoSize)
	end
	self:_layoutHeader()
end

-- Window ----------------------------------------------------------------------------------------

function Window:GetGui()
	return self.Gui
end

function Window:GetList()
	return self._list
end

function Window:GetTabs()
	return self.Tabs
end

function Window:GetTab(name)
	for _, tab in ipairs(self.Tabs) do
		if tab.Name == name then
			return tab
		end
	end
	return nil
end

function Window:SetPosition(position)
	self.Root.Position = UDim2.fromOffset(position.X, position.Y)
end

function Window:GetPosition()
	return Vector2.new(self.Root.Position.X.Offset, self.Root.Position.Y.Offset)
end

function Window:SetWidth(width)
	self.Root.Size = UDim2.fromOffset(width, 0)
end

function Window:SetDraggable(enabled)
	self._drag:SetEnabled(enabled)
end

function Window:IsDraggable()
	return self._drag.Enabled
end

-- Brings a window/panel above everything else.
function Window:Raise(guiObject)
	self._z += 1
	guiObject.ZIndex = self._z
end

-- Visibility ------------------------------------------------------------------------------------

function Window:IsVisible()
	return self._visible
end

function Window:_presentCore()
	self._fadeToken += 1
	local token = self._fadeToken

	if self._visible then
		self.Root.Visible = true
		Animation.To(self.Root, "Show", { GroupTransparency = 0 })
	else
		local fade = Animation.To(self.Root, "Hide", { GroupTransparency = 1 })
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and token == self._fadeToken then
				self.Root.Visible = false
			end
		end)
	end
end

-- Shows/hides the whole menu: core window + open panels fade, and the background blur eases
-- in or out. Open panels keep their state while the menu is hidden.
function Window:SetVisible(visible)
	visible = visible and true or false
	if visible == self._visible then
		return
	end
	self._visible = visible

	self:_presentCore()
	for _, tab in ipairs(self.Tabs) do
		tab.Panel:SetMenuVisible(visible)
	end
	self.Blur:SetVisible(visible)
	self.VisibleChanged:Fire(visible)
end

function Window:Show()
	self:SetVisible(true)
end

function Window:Hide()
	self:SetVisible(false)
end

function Window:Toggle()
	self:SetVisible(not self._visible)
end

-- Enum.KeyCode, its name ("RightShift"), or false to disable the hotkey.
function Window:SetToggleKey(key)
	self._toggleKey = toKeyCode(key)
end

function Window:GetToggleKey()
	return self._toggleKey
end

-- Turns the background blur on/off; optionally overrides its strength for this window.
function Window:SetBlur(enabled, size)
	self.Blur:SetEnabled(enabled)
	if size ~= nil then
		self.Blur:SetSize(size)
	end
end

function Window:SetBlurSize(size)
	self.Blur:SetSize(size)
end

-- Tabs ------------------------------------------------------------------------------------------

-- config: Name (required), Icon (any icon source), IconTint (default true), Open (open immediately)
function Window:AddTab(config)
	assert(type(config) == "table" and type(config.Name) == "string", "Lucent: AddTab expects { Name = string, Icon = ... }")
	self._order += 1
	local tab = Tab.new(self, config, self._order)
	table.insert(self.Tabs, tab)
	self.TabAdded:Fire(tab)
	return tab
end

function Window:RemoveTab(tab)
	local index = table.find(self.Tabs, tab)
	if not index then
		return
	end
	table.remove(self.Tabs, index)
	tab:Destroy()
	self.TabRemoved:Fire(tab)
end

-- First-open placement: panels line up in a row to the right of the core window in creation
-- order, wrapping (with a small cascade) when the row would leave the screen.
function Window:PlaceTab(tab)
	local layout = Theme.Layout
	local screen = self.Gui.AbsoluteSize
	-- Position offsets, not AbsolutePosition: AbsolutePosition carries the Roblox top-bar inset.
	local origin = Vector2.new(self.Root.Position.X.Offset, self.Root.Position.Y.Offset)
	local left = origin.X + self.Root.AbsoluteSize.X + layout.Gap
	local step = layout.PanelWidth + layout.Gap

	local columns = math.max(1, math.floor((screen.X - left) / step))
	local index = tab.Order - 1
	local column = index % columns
	local row = math.floor(index / columns)

	local target = Vector2.new(left + column * step, origin.Y + row * 56)
	target = Draggable.Clamp(target, Vector2.new(layout.PanelWidth, layout.HeaderHeight), screen)
	tab.Panel:SetPosition(target.X, target.Y)
end

function Window:Destroy()
	for _, tab in ipairs(table.clone(self.Tabs)) do
		tab:Destroy()
	end
	table.clear(self.Tabs)
	self.TabAdded:Destroy()
	self.TabRemoved:Destroy()
	self.VisibleChanged:Destroy()
	self._fadeToken += 1
	self._janitor:Cleanup()
end

return Window
