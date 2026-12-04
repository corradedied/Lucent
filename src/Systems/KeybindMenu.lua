-- KeybindMenu: the floating overlay that lists every registered KeyPicker next to its current state.
--
--	It's created together with the navigation window and reachable as
--	Lucent.KeybindMenu (the object) and Lucent.KeybindFrame (its Instance). It's hidden by default.
--
--	Active keybinds are bright, the others are dimmed. KeyPickers made with NoUI = true never appear here.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Glass = import("Systems/Glass")
local Draggable = import("Systems/Draggable")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Chevron = import("Core/Chevron")

local TextService = Services.TextService

local KeybindMenu = {}
KeybindMenu.__index = KeybindMenu

KeybindMenu.Pickers = {} -- every registered KeyPicker, in creation order
KeybindMenu.Current = nil -- the menu made by CreateNavigation

local HEADER_H = 36
local ROW_H = 20
local PAD = 8
local MIN_WIDTH = 170
local MAX_WIDTH = 360
local Z = 1000000 -- above the panels. the dropdown / context menus are on top

function KeybindMenu.Register(picker)
	table.insert(KeybindMenu.Pickers, picker)
	KeybindMenu.Update()
end

function KeybindMenu.Unregister(picker)
	local index = table.find(KeybindMenu.Pickers, picker)
	if index then
		table.remove(KeybindMenu.Pickers, index)
	end
	KeybindMenu.Update()
end

function KeybindMenu.Update()
	local current = KeybindMenu.Current
	if current then
		current:Refresh()
	end
end

-- gui: the navigation window (only used to know when the Lucent menu is open)
function KeybindMenu.new(gui, window, options)
	options = options or {}
	local self = setmetatable({}, KeybindMenu)
	self.VisibleChanged = Signal.new()
	self.CollapsedChanged = Signal.new()
	self._janitor = Janitor.new()
	self._destroyed = false
	self._visible = false
	self._collapsed = false
	self._token = 0
	self._entries = {} -- pooled entry rows
	self._refreshQueued = false
	self._width = MIN_WIDTH

	local position = options.Position or Vector2.new(24, 330)
	local panel = Acrylic.CreatePanel(gui, {
		Name = "KeybindMenu",
		Width = MIN_WIDTH,
		Position = UDim2.fromOffset(position.X, position.Y),
	})
	self._janitor:Add(panel)
	self._panel = panel
	self.Root = panel.Root
	self.Frame = panel.Root
	self.Root.ZIndex = Z
	self.Root.Visible = false

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER_H)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.Active = false -- true while the Lucent window is open, so the HUD never takes clicks in game
	header.LayoutOrder = 1
	header.Parent = panel.Stack
	self._header = header

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(14, 0)
	title.Size = UDim2.new(1, -44, 1, 0)
	title.BackgroundTransparency = 1
	title.Font = Theme.Get("FontBold")
	title.Text = "Keybinds"
	title.TextSize = Theme.Get("TextSize")
	title.TextColor3 = Theme.Get("Text")
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = header
	self._title = title

	-- the tabs' right-facing chevron faces right while collapsed, turned down while the list is open
	self._chevron = Chevron.new(header, {
		Position = UDim2.new(1, -18, 0.5, 0),
		Color = Theme.Get("TextMuted"),
		Rotation = 90,
	})

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.Position = UDim2.new(0, 0, 1, -1)
	divider.BackgroundColor3 = Theme.Get("StrokeColor")
	divider.BackgroundTransparency = Theme.Get("DividerTransparency")
	divider.BorderSizePixel = 0
	divider.Parent = header
	Glass.FadeDivider(divider)
	self._divider = divider

	-- Body (clipped - its height animates when collapsing)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.ClipsDescendants = true
	body.LayoutOrder = 2
	body.Parent = panel.Stack
	self._body = body

	local list = Instance.new("Frame")
	list.Name = "List"
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Parent = body
	self._list = list

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, PAD + 6)
	padding.PaddingRight = UDim.new(0, PAD + 6)
	padding.Parent = list

	local empty = Instance.new("TextLabel")
	empty.Name = "Empty"
	empty.Size = UDim2.new(1, 0, 0, ROW_H)
	empty.BackgroundTransparency = 1
	empty.Font = Theme.Get("Font")
	empty.Text = "No keybinds"
	empty.TextSize = Theme.Get("TextSize") - 1
	empty.TextColor3 = Theme.Get("TextMuted")
	empty.TextTransparency = 0.35
	empty.TextXAlignment = Enum.TextXAlignment.Left
	empty.LayoutOrder = 1000000
	empty.Visible = false
	empty.Parent = list
	self._empty = empty

	self._janitor:Add(list:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not self._collapsed then
			self:_syncBody("Smooth")
		end
	end))

	self._drag = Draggable.new(header, self.Root, {
		Bounds = gui,
		Enabled = true,
		OnClick = function()
			self:ToggleCollapsed()
		end,
	})
	self._janitor:Add(self._drag)

	if window and window.VisibleChanged then
		header.Active = window:IsVisible()
		self._janitor:Add(window.VisibleChanged:Connect(function(visible)
			header.Active = visible
		end))
	end

	self._janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" then
			Animation.To(title, "Smooth", { TextColor3 = value })
		elseif key == "FontBold" then
			title.Font = value
		elseif key == "TextMuted" then
			self._chevron:SetColor(value)
			empty.TextColor3 = value
			self:Refresh()
		elseif key == "Accent" or key == "Font" or key == "TextSize" then
			self:Refresh()
		elseif key == "StrokeColor" then
			divider.BackgroundColor3 = value
		elseif key == "DividerTransparency" and not self._collapsed then
			divider.BackgroundTransparency = value
		end
	end))

	KeybindMenu.Current = self
	self:Refresh()
	if options.Visible then
		self:SetVisible(true)
	end
	return self
end

-- Body ------------------------------------------------------------------------------------------------------------

function KeybindMenu:_syncBody(preset)
	local height = self._collapsed and 0 or self._list.AbsoluteSize.Y
	local goal = { Size = UDim2.new(1, 0, 0, height) }
	if preset == false then
		Animation.Snap(self._body, goal)
	else
		Animation.To(self._body, preset or "Smooth", goal)
	end
end

function KeybindMenu:_setWidth(width)
	width = math.clamp(math.ceil(width), MIN_WIDTH, MAX_WIDTH)
	if width == self._width then
		return
	end
	self._width = width
	Animation.To(self.Root, "Smooth", { Size = UDim2.fromOffset(width, 0) })
end

-- Entries ---------------------------------------------------------------------------------------------------------

local FAST = "Fast"

-- An entry is a row of three labels ([KEY], name, (mode)) so a change in one of them animates independently.
function KeybindMenu:_entry(index)
	local entry = self._entries[index]
	if entry then
		return entry
	end
	local row = Instance.new("Frame")
	row.Name = "Entry"
	row.Size = UDim2.new(1, 0, 0, 0)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ClipsDescendants = true
	row.LayoutOrder = index
	row.Visible = false
	row.Parent = self._list

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = row

	local function make(order)
		local label = Instance.new("TextLabel")
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.new(0, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Font = Theme.Get("Font")
		label.TextSize = Theme.Get("TextSize") - 1
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTransparency = 1
		label.LayoutOrder = order
		label.Text = ""
		label.Parent = row
		return label
	end
	entry = { Row = row, Key = make(1), Name = make(2), Mode = make(3), Shown = false, Hide = 0 }
	self._entries[index] = entry
	return entry
end

-- Puts text on a label: faded in when the entry is new, otherwise the old text fades out and the new one in.
local function put(label, text, fresh)
	if fresh then
		label.Text = text
		Animation.Snap(label, { TextTransparency = 1 })
		Animation.To(label, "Smooth", { TextTransparency = 0 })
	elseif label.Text ~= text then
		Animation.SetText(label, text)
	end
end

-- Updates the lines. Calls in the same frame are merged.
function KeybindMenu:Refresh()
	if self._destroyed or self._refreshQueued then
		return
	end
	self._refreshQueued = true
	task.defer(function()
		self._refreshQueued = false
		if not self._destroyed then
			self:_rebuild()
		end
	end)
end

function KeybindMenu:_rebuild()
	local accent, muted, text = Theme.Get("Accent"), Theme.Get("TextMuted"), Theme.Get("Text")
	local size = Theme.Get("TextSize") - 1
	local font = Theme.Get("Font")
	local count, widest = 0, 0

	for _, picker in ipairs(KeybindMenu.Pickers) do
		if not picker.NoUI and not picker._destroyed then
			count += 1
			local active = picker:GetState() or (picker._flashUntil or 0) > os.clock()
			local key = "[" .. picker:GetKeyText() .. "]"
			local mode = "(" .. picker.Mode .. ")"
			local entry = self:_entry(count)
			local fresh = not entry.Shown

			if fresh then
				entry.Shown = true
				entry.Hide += 1
				entry.Row.Visible = true
				Animation.Snap(entry.Row, { Size = UDim2.new(1, 0, 0, 0) })
				Animation.To(entry.Row, "Smooth", { Size = UDim2.new(1, 0, 0, ROW_H) })
			end
			for _, label in ipairs({ entry.Key, entry.Name, entry.Mode }) do
				label.Font = font
				label.TextSize = size
			end
			put(entry.Key, key, fresh)
			put(entry.Name, picker.Name, fresh)
			put(entry.Mode, mode, fresh)

			local nameColor = active and text or muted
			if picker.Disabled then
				nameColor = muted:Lerp(Color3.new(0, 0, 0), 0.35)
			end
			Animation.To(entry.Key, FAST, { TextColor3 = active and accent or muted })
			Animation.To(entry.Name, FAST, { TextColor3 = nameColor })
			Animation.To(entry.Mode, FAST, { TextColor3 = muted })

			local ok, bounds = pcall(function()
				return TextService:GetTextSize(key .. " " .. picker.Name .. " " .. mode, size, font, Vector2.new(1000, 1000))
			end)
			if ok then
				widest = math.max(widest, bounds.X)
			end
		end
	end

	-- entries that are no longer needed shrink away
	for index = count + 1, #self._entries do
		local entry = self._entries[index]
		if entry and entry.Shown then
			entry.Shown = false
			entry.Hide += 1
			local token = entry.Hide
			Animation.To(entry.Row, "Smooth", { Size = UDim2.new(1, 0, 0, 0) })
			for _, label in ipairs({ entry.Key, entry.Name, entry.Mode }) do
				Animation.To(label, FAST, { TextTransparency = 1 })
			end
			task.delay(0.35, function()
				if token == entry.Hide and not entry.Shown and not self._destroyed then
					entry.Row.Visible = false
				end
			end)
		end
	end

	if count == 0 then
		self._empty.Visible = true
		Animation.To(self._empty, "Smooth", { TextTransparency = 0.35 })
	else
		Animation.To(self._empty, FAST, { TextTransparency = 1 })
		task.delay(0.15, function()
			if not self._destroyed and self._shownCount ~= 0 then
				self._empty.Visible = false
			end
		end)
	end
	self._shownCount = count
	self:_setWidth(widest + (PAD + 6) * 2 + 10)
end

-- Visibility ------------------------------------------------------------------------------------------------------

function KeybindMenu:IsVisible()
	return self._visible
end

function KeybindMenu:SetVisible(visible)
	visible = visible == true
	if self._destroyed or self._visible == visible then
		return
	end
	self._visible = visible
	self._token += 1
	local token = self._token
	local root = self.Root
	if visible then
		root.Visible = true
		Animation.To(root, "Show", { GroupTransparency = 0 })
		self:_syncBody(false)
	else
		Animation.To(root, "Hide", { GroupTransparency = 1 }).Completed:Once(function()
			if token == self._token and not self._destroyed then
				root.Visible = false
			end
		end)
	end
	self.VisibleChanged:Fire(visible)
end

function KeybindMenu:ToggleVisible()
	self:SetVisible(not self._visible)
end

-- Collapsing hides the list and shrinks the frame to the title bar.
function KeybindMenu:SetCollapsed(collapsed, animate)
	collapsed = collapsed == true
	if self._destroyed or self._collapsed == collapsed then
		return
	end
	self._collapsed = collapsed
	self._chevron:SetRotation(collapsed and 0 or 90, animate ~= false)
	if animate == false then
		Animation.Snap(self._divider, { BackgroundTransparency = collapsed and 1 or Theme.Get("DividerTransparency") })
		self:_syncBody(false)
	else
		Animation.To(self._divider, "Smooth", { BackgroundTransparency = collapsed and 1 or Theme.Get("DividerTransparency") })
		self:_syncBody(collapsed and "Collapse" or "Expand")
	end
	self.CollapsedChanged:Fire(collapsed)
end

function KeybindMenu:IsCollapsed()
	return self._collapsed
end

function KeybindMenu:ToggleCollapsed(animate)
	self:SetCollapsed(not self._collapsed, animate)
end

function KeybindMenu:SetPosition(position)
	self.Root.Position = UDim2.fromOffset(position.X, position.Y)
end

function KeybindMenu:GetPosition()
	return Vector2.new(self.Root.Position.X.Offset, self.Root.Position.Y.Offset)
end

function KeybindMenu:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	if KeybindMenu.Current == self then
		KeybindMenu.Current = nil
	end
	self._token += 1
	self.VisibleChanged:Destroy()
	self.CollapsedChanged:Destroy()
	self._chevron:Destroy()
	self._janitor:Cleanup()
end

return KeybindMenu
