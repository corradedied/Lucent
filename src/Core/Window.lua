-- Window: the core window (the "navigation"). Lists every tab vertically, owns tab creation and
-- the menu's visibility (toggle key, fade, animated background blur). Built by Lucent:CreateNavigation.
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Glass = import("Systems/Glass")
local Draggable = import("Systems/Draggable")
local Cursor = import("Systems/Cursor")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Overlay = import("Systems/Overlay")
local Search = import("Systems/Search")
local Icons = import("Assets/Icons")
local Textures = import("Assets/Textures")
local Tab = import("Core/Tab")
local Dialog = import("Systems/Lazy")(import, "Elements/Dialog")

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
		if ok and found then
			return found
		end
	end
	warn(("Lucent: %q is not a key (use an Enum.KeyCode or its name, like \"RightShift\", or false for no hotkey), using RightShift instead"):format(tostring(key)))
	return DEFAULT_TOGGLE_KEY
end

-- config:
--   Title, Subtitle -> header text
--   Logo -> any icon source (see Assets/Icons); false hides it; default is the Lucent mark
--   LogoSize -> logo size in pixels (default Theme.Layout.LogoSize)
--   Position (Vector2), Width (number)
--   Compact                icons only: the header shows just the logo and every tab row just its icon, and the
--                          window narrows to fit (default false; see SetCompact)
--   Draggable              default true
--   UnlockCursor           unlock and show the mouse while the menu is open (default true)
--   DragSmoothing          how tightly windows follow the pointer while dragging (default 20; higher is tighter,
--                          0 or false drags instantly)
--   ToggleKey              Enum.KeyCode or its name; false disables the hotkey (default RightShift)
--   Visible                default true
--   Blur, BlurSize         background blur while open: true (default), false, "Auto", "Native", or "Screen" / Theme "BlurSize"
--   Search                 the global search bar, window.Search (default on; false disables; a table configures it,
--                          see Systems/Search: Position, Width, Placeholder, MaxResults, Draggable, FocusKey...)
function Window.new(gui, config)
	config = config or {}
	local self = setmetatable({}, Window)
	local layout = Theme.Layout

	self.Gui = gui
	self.Tabs = {}
	self.Dialogs = {} -- the dialogs that are open (see AddDialog)
	self._cursorHolds = 0 -- open dialogs: each requires the mouse, even while the menu is hidden
	self.TabAdded = Signal.new()
	self.TabRemoved = Signal.new()
	self.VisibleChanged = Signal.new()
	self.CollapsedChanged = Signal.new()
	self.CompactChanged = Signal.new()
	self.Destroyed = Signal.new()
	self._destroyed = false
	self._order = 0
	self._z = 2
	self._janitor = Janitor.new()
	self._janitor:Add(gui)
	self._visible = false
	self._collapsed = false
	self._compact = config.Compact == true
	self._width = config.Width or layout.PanelWidth -- the width used while not compact
	self._bodyGoal = 0 -- the height the body is currently tweening toward
	self._fadeToken = 0
	self._title = config.Title or "Lucent"
	self._subtitle = config.Subtitle
	self._logoSource = config.Logo
	if self._logoSource == nil then
		self._logoSource = Icons.Logo
	end
	self._logoSize = config.LogoSize or layout.LogoSize
	self._toggleKey = toKeyCode(config.ToggleKey)
	self._dragSmoothing = config.DragSmoothing
	self._unlockCursor = config.UnlockCursor ~= false
	self._cursor = Cursor.new()
	self._janitor:Add(self._cursor)

	self.Blur = Acrylic.Blur.new(gui, { Enabled = config.Blur, Size = config.BlurSize })
	self._janitor:Add(self.Blur)

	local position = config.Position or Vector2.new(24, 72)
	local panel = Acrylic.CreatePanel(gui, {
		Name = "Core",
		Blur = 2, -- gets its blur before the tab panels
		Width = config.Width,
		Position = UDim2.fromOffset(position.X, position.Y),
	})
	self._janitor:Add(panel)
	self.Root = panel.Root
	Depth.Inside(self.Root, "Surface", 0.6)
	self.Root.ZIndex = 2 -- the shadow sits one layer below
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

	local textHolder = Instance.new("CanvasGroup") -- a group so the title block fades out as one in compact mode
	textHolder.Name = "Text"
	textHolder.BackgroundTransparency = 1
	textHolder.BorderSizePixel = 0
	textHolder.GroupTransparency = self._compact and 1 or 0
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
	title.FontFace = Theme.Get("FontBold")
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
	subtitle.FontFace = Theme.Get("Font")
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
	Glass.FadeDivider(divider)
	self._divider = divider

	-- Body (clipped - its height is what animates, as in TabPanel). The window is as tall as its
	-- header plus this body, so tweening the body tweens the whole window.
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ClipsDescendants = true
	body.LayoutOrder = 3
	body.Parent = panel.Stack
	self._body = body

	-- Vertical list of tab rows. It sizes itself to its rows; the body above eases to match.
	local list = Instance.new("Frame")
	list.Name = "Tabs"
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Parent = body
	self._list = list

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = list

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, layout.Padding)
	padding.PaddingBottom = UDim.new(0, layout.Padding)
	padding.PaddingLeft = UDim.new(0, layout.Padding)
	padding.PaddingRight = UDim.new(0, layout.Padding)
	padding.Parent = list

	-- Tabs added/removed: follow the list's new height smoothly while the window is unfolded. Width
	-- changes fire this signal too, so only react when the height itself differs from the goal.
	self._janitor:Add(list:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self._visible and not self._collapsed and math.abs(list.AbsoluteSize.Y - self._bodyGoal) > 0.5 then
			self:_syncBody("Smooth")
		end
	end))

	-- The search bar is the first row of the list, so the tab rows are under it.
	if config.Search ~= false then
		self.Search = Search.new(self, config.Search)
		self._janitor:Add(self.Search)
	end

	self:SetTitle(self._title, false)
	self:SetSubtitle(self._subtitle, false)
	self:SetLogo(self._logoSource, nil, false)

	self._drag = Draggable.new(header, self.Root, {
		Bounds = gui,
		Enabled = config.Draggable ~= false,
		Smoothing = function()
			return self._dragSmoothing
		end,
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
				Animation.To(self._logoGlow, "Smooth", { ImageColor3 = Theme.Get("Accent") })
			end
		elseif key == "Text" then
			Animation.To(title, "Smooth", { TextColor3 = Theme.Get("Text") })
		elseif key == "TextMuted" then
			Animation.To(subtitle, "Smooth", { TextColor3 = Theme.Get("TextMuted") })
		elseif key == "FontBold" then
			title.FontFace = Theme.Get("FontBold")
		elseif key == "Font" then
			subtitle.FontFace = Theme.Get("Font")
		elseif key == "StrokeColor" then
			divider.BackgroundColor3 = Theme.Get("StrokeColor")
		elseif key == "DividerTransparency" and not self._collapsed then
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

-- Width of the core window in compact mode: wide enough for the logo (or a lettered badge) plus margins.
function Window:_compactWidth()
	local layout = Theme.Layout
	local logoSpan = self._logo and (self._logoSize + 28) or 0
	return math.max(logoSpan, layout.RowHeight + layout.Padding * 2 + 8)
end

-- Eases the window to its current width: the compact width or the regular one.
function Window:_applyWidth(animate)
	local width = self._compact and self:_compactWidth() or self._width
	local goal = { Size = UDim2.fromOffset(width, 0) }
	if animate == false then
		Animation.Snap(self.Root, goal)
	else
		Animation.To(self.Root, "Glide", goal)
	end
end

-- animate: false snaps; anything else eases the header to its new layout.
function Window:_layoutHeader(animate)
	local layout = Theme.Layout
	local compact = self._compact
	local hasLogo = self._logo ~= nil
	local hasSubtitle = not compact and self._subtitle ~= nil and self._subtitle ~= ""

	local height = layout.HeaderHeight
	if hasLogo then
		height = math.max(height, self._logoSize + 16)
	elseif hasSubtitle then
		height = math.max(height, 52)
	end

	local textX = (hasLogo and not compact) and (14 + self._logoSize + 12) or 16
	local goals = {
		[self._header] = { Size = UDim2.new(1, 0, 0, height) },
		[self._textHolder] = {
			Position = UDim2.fromOffset(textX, 0),
			Size = UDim2.new(1, -(textX + 12), 1, 0),
		},
		[self._subtitleLabel] = { Size = UDim2.new(1, 0, 0, hasSubtitle and (layout.SubtitleSize + 3) or 0) },
	}
	if hasLogo then
		-- Left-aligned next to the title or centered over the icon column in compact mode.
		goals[self._logo.Root] = {
			Position = compact and UDim2.new(0.5, -math.floor(self._logoSize / 2), 0.5, 0) or UDim2.new(0, 14, 0.5, 0),
		}
	end
	for object, properties in pairs(goals) do
		if animate == false then
			Animation.Snap(object, properties)
		else
			Animation.To(object, "Glide", properties)
		end
	end
	if compact then
		self:_applyWidth(animate) -- a logo or logo-size change can change the compact width
	end
end

function Window:SetTitle(text, animate)
	self._title = tostring(text or "")
	Animation.SetText(self._titleLabel, self._title, animate == false)
	if self._logo then
		self._logo:SetName(self._title)
	end
end

function Window:SetSubtitle(text, animate)
	if text == false then
		text = nil
	end
	local label = self._subtitleLabel
	local hadSubtitle = self._subtitle ~= nil and self._subtitle ~= ""
	self._subtitle = text and tostring(text) or nil

	if self._subtitle then
		if hadSubtitle then
			Animation.SetText(label, self._subtitle, animate == false)
		else
			label.Text = self._subtitle
			Animation.To(label, animate == false and "Instant" or "Smooth", { TextTransparency = 0 })
		end
	else
		Animation.To(label, animate == false and "Instant" or "Smooth", { TextTransparency = 1 })
	end
	self:_layoutHeader(animate)
end

-- Any icon source (see Assets/Icons). false removes the logo.
function Window:SetLogo(source, tint, animate)
	self._logoSource = source
	if source == false then
		if self._logo then
			self._logo:Destroy()
			self._logo = nil
			self._logoGlow = nil
		end
		self:_layoutHeader(animate)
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

		-- A faint accent halo behind the logo.
		local glow = Textures.NewGlow(self._logo.Root, 0.3)
		glow.ImageColor3 = Theme.Get("Accent")
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.new(1, 19, 1, 19)
		glow.ZIndex = 0
		Animation.To(glow, animate == false and "Instant" or "Smooth", { ImageTransparency = 0.78 })
		self._logoGlow = glow
	else
		self._logo:Set(source, self._title, tint == true)
	end
	self:_layoutHeader(animate)
end

function Window:SetLogoSize(size, animate)
	self._logoSize = math.clamp(size, 16, 96)
	if self._logo then
		self._logo:SetSize(self._logoSize, animate)
	end
	self:_layoutHeader(animate)
end

-- Animates the logo between keeping its own colors (false) and taking the accent color (true).
function Window:SetLogoTint(tint)
	if self._logo then
		self._logo:SetTint(tint)
	end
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

function Window:SetPosition(position, animate)
	local goal = UDim2.fromOffset(position.X, position.Y)
	if animate == false then
		Animation.Snap(self.Root, { Position = goal })
	else
		Animation.To(self.Root, "Glide", { Position = goal })
	end
end

function Window:GetPosition()
	return Vector2.new(self.Root.Position.X.Offset, self.Root.Position.Y.Offset)
end

-- The width used while the window is not compact since compact mode picks its own width based on the current content.
function Window:SetWidth(width, animate)
	self._width = width
	if not self._compact then
		self:_applyWidth(animate)
	end
end

-- Compact mode: only icons. The header keeps just the logo, every tab row keeps just its icon, and the
-- window narrows.
function Window:SetCompact(compact, animate)
	compact = compact and true or false
	if compact == self._compact then
		return
	end
	self._compact = compact

	Animation.To(self._textHolder, animate == false and "Instant" or "Smooth", { GroupTransparency = compact and 1 or 0 })
	if not compact then
		-- If the subtitle's height is folded away while compact, use _layoutHeader to restore.
		self:_applyWidth(animate)
	end
	self:_layoutHeader(animate)
	for _, tab in ipairs(self.Tabs) do
		tab.Button:SetCompact(compact, animate)
	end
	self.CompactChanged:Fire(compact)
end

function Window:IsCompact()
	return self._compact
end

function Window:ToggleCompact(animate)
	self:SetCompact(not self._compact, animate)
end

-- Folds the tab list up into the header (true) or unfolds it again (false).
function Window:SetCollapsed(collapsed, animate)
	collapsed = collapsed and true or false
	if collapsed == self._collapsed then
		return
	end
	self._collapsed = collapsed

	-- The divider under the header belongs to the body: it fades out with it.
	local divider = { BackgroundTransparency = collapsed and 1 or Theme.Get("DividerTransparency") }
	if animate == false then
		Animation.Snap(self._divider, divider)
		self:_syncBody(false)
	else
		Animation.To(self._divider, "Smooth", divider)
		self:_syncBody(collapsed and "Collapse" or "Expand")
	end
	self.CollapsedChanged:Fire(collapsed)
end

function Window:IsCollapsed()
	return self._collapsed
end

function Window:ToggleCollapsed(animate)
	self:SetCollapsed(not self._collapsed, animate)
end

function Window:SetDraggable(enabled)
	self._drag:SetEnabled(enabled)
end

function Window:IsDraggable()
	return self._drag.Enabled
end

-- Follow speed for dragging the core window and every tab panel
function Window:SetDragSmoothing(smoothing)
	self._dragSmoothing = smoothing
end

function Window:GetDragSmoothing()
	return self._dragSmoothing
end

-- Whether the mouse is unlocked and shown while the menu is open.
function Window:SetUnlockCursor(enabled)
	self._unlockCursor = enabled and true or false
	self:_syncCursor()
end

function Window:GetUnlockCursor()
	return self._unlockCursor
end

-- The mouse is free while the menu and any dialog is open (UnlockCursor).
function Window:_syncCursor()
	self._cursor:SetActive((self._visible and self._unlockCursor) or self._cursorHolds > 0)
end

-- Brings a window/panel above everything else.
function Window:Raise(guiObject)
	self._z += 2 -- every panel owns two layers: its shadow and itself
	guiObject.ZIndex = self._z
end

-- Visibility ------------------------------------------------------------------------------------

function Window:IsVisible()
	return self._visible
end

-- Eases the body to its target height: preset is an Animation preset name, or false to snap.
function Window:_syncBody(preset)
	local height = (self._visible and not self._collapsed) and self._list.AbsoluteSize.Y or 0
	self._bodyGoal = height
	local goal = { Size = UDim2.new(1, 0, 0, height) }
	if preset == false then
		Animation.Snap(self._body, goal)
	else
		Animation.To(self._body, preset or "Smooth", goal)
	end
end

function Window:_presentCore()
	self._fadeToken += 1
	local token = self._fadeToken

	if self._visible then
		self.Root.Visible = true
		Animation.To(self.Root, "Show", { GroupTransparency = 0 })
		self:_syncBody("Expand") -- unfolds downward from the header while it fades in
	else
		local fade = Animation.To(self.Root, "Hide", { GroupTransparency = 1 })
		self:_syncBody("Collapse") -- folds back up into the header while it fades out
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
	if not visible then
		Overlay.Close()
	end

	self:_presentCore()
	for _, tab in ipairs(self.Tabs) do
		tab.Panel:SetMenuVisible(visible)
	end
	self.Blur:SetVisible(visible)
	self:_syncCursor()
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

-- Makes a custom-made row (a GuiObject in a tab's content) findable in the search bar. See Search:Add.
function Window:AddToSearch(instance, config)
	if not self.Search then
		return nil
	end
	return self.Search:Add(instance, config)
end

-- Turns the background blur on/off or picks its mode. optionally overrides BlurSize for this window.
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
function Window:CreateTab(config)
	return self:AddTab(config)
end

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

-- Dialogs ---------------------------------------------------------------------------------------------------------------

-- Opens a modal dialog (see Elements/Dialog). It darkens and blocks everything behind it, takes the same Add methods
-- as a tab and is closed with dialog:Dismiss() or by a footer button / the background.
function Window:AddDialog(config)
	assert(not self._destroyed, "Lucent: AddDialog was called on a destroyed window")
	return Dialog.new(self, config)
end

function Window:CreateDialog(config)
	return self:AddDialog(config)
end

function Window:GetDialogs()
	return table.clone(self.Dialogs)
end

-- Dismisses every open dialog (instantly by default).
function Window:DismissDialogs(animate)
	for _, dialog in ipairs(table.clone(self.Dialogs)) do
		dialog:Dismiss(animate ~= true)
	end
end

function Window:_dialogOpened(dialog)
	table.insert(self.Dialogs, dialog)
	self._cursorHolds += 1
	self:_syncCursor()
end

function Window:_dialogClosed(dialog)
	local index = table.find(self.Dialogs, dialog)
	if not index then
		return
	end
	table.remove(self.Dialogs, index)
	self._cursorHolds = math.max(0, self._cursorHolds - 1)
	if not self._destroyed then
		self:_syncCursor()
	end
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
	if self._destroyed then
		return
	end
	self._destroyed = true

	self:DismissDialogs()
	for _, tab in ipairs(table.clone(self.Tabs)) do
		tab:Destroy()
	end
	table.clear(self.Tabs)
	self.Destroyed:Fire()
	self.Destroyed:Destroy()
	self.TabAdded:Destroy()
	self.TabRemoved:Destroy()
	self.VisibleChanged:Destroy()
	self.CollapsedChanged:Destroy()
	self.CompactChanged:Destroy()
	self._fadeToken += 1
	Animation.CancelIn(self.Gui)
	self._janitor:Cleanup()
end

return Window
