-- Dropdown: a glass row with a name and a field that opens a floating list of selectable values.
--
--   local dropdown = tab:AddDropdown({ Name = "Weapon", Values = { "Sword", "Shield" }, Default = 1 })
--   dropdown:OnChanged(function(value) print(value) end)
--
-- Config:
--	Name                the label above the field                                         default nil (no label)
--	Values              array: each entry is the identity and the text. dictionary: key = identity, value = text.
--	                    A table whose keys are all numbers is an array.				      default {}
--	Default             array index, identity, or a table of identities                   default nil
--	Multi               allow several selected values (Value is then { [identity] = true }) default false
--	DragSelect          drag over rows to select (or unselect) many (Multi only)           default false
--	AllowNone           whether the selection may be empty                                 default true
--	Searchable          show a search box in the list                                      default false
--	MaxVisible          rows shown before the list scrolls (the row pool stays this size)  default 8
--	SpecialType         "Player" or "Team": the values come from the game                  default nil
--	ExcludeLocalPlayer  leave the local player out ("Player")                              default false
--	PlayerImages        show avatar headshots next to players ("Player")                   default false
--	DisabledValues      identities that cannot be selected (dictionary: keys or labels)    default {}
--	KeepDisabledPosition  keep disabled values where they're instead of at the end         default false
--	AutoWidth           the list grows wider than the field so every text fits             default true
--	ValueImages         { [identity or dictionary label] = image }                         default {}
--	Callback, Tooltip, DisabledTooltip, Disabled, Visible
--
-- Methods: SetValue, SetValues, AddValues, SetDisabledValues, AddDisabledValues, SetValueImages, AddValueImages, SetName,
--          SetDisabled, SetVisible, SetDragSelect, GetActiveValues, OnChanged, Destroy.
-- Dropdown.Divider(title) makes a divider entry for array Values (also Lucent:DropdownDivider(title)).
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Chevron = import("Core/Chevron")
local Overlay = import("Systems/Overlay")

local UserInputService = Services.UserInputService
local RunService = Services.RunService
local TextService = Services.TextService
local Players = Services.Players
local Teams = Services.Teams

local Dropdown = {}
Dropdown.__index = Dropdown
Dropdown._dependencyKind = "Dropdown" -- can be the source of a DependencyBox condition

local HEIGHT_NAMED, HEIGHT_PLAIN = 54, 36
local FIELD_H = 24
local SIDE = 10
local ROW_H = 26
local PAD = 4
local SEARCH_H = 32
local ICON = 18
local DOT = 10
local DIM = 0.55
local MENU_GAP = 4
local MENU_Z = 2147482000
local BLEED = 3 -- the list's group is this much larger on every side so the glass rim is not clipped
local OPEN_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local open = nil -- the dropdown whose list is showing; only one at a time
local headshots = {} -- [userId] = image, shared by every dropdown

-- Dividers -------------------------------------------------------------------------------------------------------------

local DividerMeta = {}
DividerMeta.__index = DividerMeta

function Dropdown.Divider(title)
	return setmetatable({ Title = title ~= nil and tostring(title) or nil }, DividerMeta)
end

local function isDivider(value)
	return type(value) == "table" and getmetatable(value) == DividerMeta
end

-- Values ---------------------------------------------------------------------------------------------------------------

local function sortDictionary(list)
	table.sort(list, function(a, b)
		local la, lb = a.Label:lower(), b.Label:lower()
		if la ~= lb then
			return la < lb
		end
		return tostring(a.Id) < tostring(b.Id)
	end)
end

-- Returns "Array" or "Dictionary" and the entries ({ Id, Label } or { Divider = true, Title }) in display order.
local function parseValues(values)
	local entries = {}
	if type(values) ~= "table" then
		return "Array", entries
	end

	local numeric = true
	for key in pairs(values) do
		if type(key) ~= "number" then
			numeric = false
			break
		end
	end

	if numeric then
		local keys, seen = {}, {}
		for key in pairs(values) do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local value = values[key]
			if isDivider(value) then
				table.insert(entries, { Divider = true, Title = value.Title })
			elseif value ~= nil and type(value) ~= "table" and not seen[value] then
				seen[value] = true
				table.insert(entries, { Id = value, Label = tostring(value) })
			end
		end
		return "Array", entries
	end

	for key, value in pairs(values) do
		if not isDivider(value) then
			table.insert(entries, { Id = key, Label = tostring(value) })
		end
	end
	sortDictionary(entries)
	return "Dictionary", entries
end

local function resolveImage(value)
	if value == nil then
		return nil
	end
	if type(value) == "number" then
		return "rbxassetid://" .. math.floor(value)
	end
	if type(value) ~= "string" or value == "" then
		return nil
	end
	if value:match("^%d+$") then
		return "rbxassetid://" .. value
	end
	if value:find("://", 1, true) then
		return value
	end
	local ok, asset = pcall(function()
		return getcustomasset(value)
	end)
	return ok and asset or value
end

-- A plain list of identities, or { [identity] = true }.
local function toList(value)
	local list = {}
	if type(value) ~= "table" then
		if value ~= nil then
			table.insert(list, value)
		end
		return list
	end
	for key, item in pairs(value) do
		if type(item) == "boolean" then
			if item then
				table.insert(list, key)
			end
		else
			table.insert(list, item)
		end
	end
	return list
end

local function copySet(set)
	local copy = {}
	for key in pairs(set) do
		copy[key] = true
	end
	return copy
end

local function inside(object, point, pad)
	pad = pad or 0
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return point.X >= position.X - pad
		and point.X <= position.X + size.X + pad
		and point.Y >= position.Y - pad
		and point.Y <= position.Y + size.Y + pad
end

local function isShown(object)
	local current = object
	while current and not current:IsA("ScreenGui") do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return current ~= nil and current.Enabled
end

-- True when the object's center was scrolled or clipped out of view by an ancestor.
local function clippedOut(object)
	local center = object.AbsolutePosition + object.AbsoluteSize / 2
	local current = object.Parent
	while current and current:IsA("GuiObject") do
		if current.ClipsDescendants and not current:IsA("CanvasGroup") then
			local position, size = current.AbsolutePosition, current.AbsoluteSize
			if center.X < position.X or center.X > position.X + size.X or center.Y < position.Y or center.Y > position.Y + size.Y then
				return true
			end
		end
		current = current.Parent
	end
	return false
end

-- Data -----------------------------------------------------------------------------------------------------------------

-- Reads the game for SpecialType and returns the source entries.
function Dropdown:_collectSpecial()
	local entries = {}
	if self.SpecialType == "Player" then
		local list = Players:GetPlayers()
		table.sort(list, function(a, b)
			return a.DisplayName:lower() < b.DisplayName:lower()
		end)
		for _, player in ipairs(list) do
			local skip = player == self._leaving or (self.ExcludeLocalPlayer and player == Players.LocalPlayer)
			if not skip then
				local label = player.DisplayName == player.Name and player.Name or (player.DisplayName .. " (@" .. player.Name .. ")")
				table.insert(entries, { Id = player.Name, Label = label, UserId = player.UserId })
			end
		end
	else
		for _, team in ipairs(Teams:GetTeams()) do
			table.insert(entries, { Id = team.Name, Label = team.Name, Color = team.TeamColor.Color })
		end
		table.sort(entries, function(a, b)
			return a.Label:lower() < b.Label:lower()
		end)
	end
	return entries
end

function Dropdown:_refreshSpecial()
	if self._destroyed then
		return
	end
	self._source = self:_collectSpecial()
	self._mode = "Array"
	self:_rebuild(true)
end

-- A lookup for disabled values and images: an identity, or (dictionary) a label.
function Dropdown:_looseIds(key)
	local ids = {}
	if self._byId[key] then
		table.insert(ids, key)
	end
	local byLabel = self._byLabel[tostring(key)]
	if byLabel then
		for _, id in ipairs(byLabel) do
			if id ~= key then
				table.insert(ids, id)
			end
		end
	end
	return ids
end

-- An identity from a Default / SetValue argument. Numbers that are not identities are array indexes.
function Dropdown:_resolveId(value)
	if value == nil then
		return nil
	end
	if self._byId[value] then
		return value
	end
	if type(value) == "number" and self._mode == "Array" then
		local item = self._items[math.floor(value)]
		return item and item.Id
	end
	return nil
end

function Dropdown:_toSet(value)
	local set = {}
	for _, item in ipairs(toList(value)) do
		local id = self:_resolveId(item)
		if id ~= nil then
			set[id] = true
		end
	end
	if not self.Multi then
		for _, item in ipairs(self._items) do
			if set[item.Id] then
				return { [item.Id] = true }
			end
		end
		return {}
	end
	return set
end

-- Rebuilds everything derived from the source entries, the disabled list and the images.
function Dropdown:_rebuild(fire)
	local items, byId, byLabel, values = {}, {}, {}, {}
	for _, entry in ipairs(self._source) do
		if not entry.Divider then
			table.insert(items, entry)
			byId[entry.Id] = entry
			byLabel[entry.Label] = byLabel[entry.Label] or {}
			table.insert(byLabel[entry.Label], entry.Id)
		end
	end
	self._items, self._byId, self._byLabel = items, byId, byLabel

	if self._mode == "Dictionary" then
		for _, entry in ipairs(items) do
			values[entry.Id] = entry.Label
		end
	else
		for _, entry in ipairs(items) do
			table.insert(values, entry.Id)
		end
	end
	self.Values = values

	local disabled = {}
	for _, key in ipairs(self._disabledRaw) do
		for _, id in ipairs(self:_looseIds(key)) do
			disabled[id] = true
		end
	end
	self._disabled = disabled

	local images = {}
	for pass = 1, 2 do -- labels first, then identities (an identity takes priority over a label)
		for key, image in pairs(self._imagesRaw) do
			local resolved = resolveImage(image)
			if resolved then
				if pass == 1 then
					for _, id in ipairs(byLabel[tostring(key)] or {}) do
						images[id] = resolved
					end
				elseif byId[key] then
					images[key] = resolved
				end
			end
		end
	end
	self._images = images

	-- display order: dividers split sections; inside a section disabled values move to the list's end unless KeepDisabledPosition
	local display, section = {}, {}
	local function flush()
		if self.KeepDisabledPosition then
			for _, entry in ipairs(section) do
				table.insert(display, entry)
			end
		else
			for _, entry in ipairs(section) do
				if not entry.Disabled then
					table.insert(display, entry)
				end
			end
			for _, entry in ipairs(section) do
				if entry.Disabled then
					table.insert(display, entry)
				end
			end
		end
		table.clear(section)
	end
	for _, entry in ipairs(self._source) do
		if entry.Divider then
			flush()
			table.insert(display, entry)
		else
			table.insert(section, {
				Id = entry.Id,
				Label = entry.Label,
				Disabled = disabled[entry.Id] == true,
				Image = images[entry.Id],
				UserId = entry.UserId,
				Color = entry.Color,
			})
		end
	end
	flush()
	self._display = display
	self._naturalWidth = nil

	-- drop selections that no longer exist
	local kept = {}
	for id in pairs(self._selected) do
		if byId[id] then
			kept[id] = true
		end
	end
	self._dirty = true
	self:_buildView()
	if not self:_setSelection(kept, fire) then
		self:_updateField()
	end
	self:_ensureSelection(fire)
	if self._isOpen then
		self:_layoutMenu(true)
	end
end

-- Show everything or show what matches the search.
function Dropdown:_buildView()
	local query = (self._query or ""):lower()
	if query == "" then
		self._view = self._display
		return
	end
	local view, pending = {}, nil
	for _, entry in ipairs(self._display) do
		if entry.Divider then
			pending = entry
		elseif entry.Label:lower():find(query, 1, true) then
			if pending then
				table.insert(view, pending)
				pending = nil
			end
			table.insert(view, entry)
		end
	end
	self._view = view
end

-- Selection ------------------------------------------------------------------------------------------------------------

function Dropdown:_syncValue()
	if self.Multi then
		self.Value = copySet(self._selected)
	else
		self.Value = next(self._selected)
	end
end

-- Replaces the selection. Returns true when it changed.
function Dropdown:_setSelection(set, fire)
	local old = self._selected
	local changed = false
	for key in pairs(set) do
		if not old[key] then
			changed = true
			break
		end
	end
	if not changed then
		for key in pairs(old) do
			if not set[key] then
				changed = true
				break
			end
		end
	end
	if not changed then
		return false
	end
	self._selected = set
	self:_syncValue()
	self:_updateField()
	self:_renderList()
	if fire then
		self.Changed:Fire(self.Value)
	end
	return true
end

-- Without AllowNone the dropdown always has something selected: the first value that can be.
function Dropdown:_ensureSelection(fire)
	if self.AllowNone or next(self._selected) ~= nil then
		return
	end
	for _, entry in ipairs(self._display) do
		if not entry.Divider and not entry.Disabled then
			self:_setSelection({ [entry.Id] = true }, fire)
			return
		end
	end
end

-- A click on a row.
function Dropdown:_pressRow(index)
	local entry = self._view[index]
	if not entry or entry.Divider or entry.Disabled then
		return
	end
	if self.Multi then
		local target = not self._selected[entry.Id]
		if self.DragSelect then
			self._dragging = true
			self._dragTarget = target
			self._dragLast = index
		end
		self:_applyRange(index, index, target)
		return
	end
	if self._selected[entry.Id] then
		if self.AllowNone then
			self:_setSelection({}, true)
		end
	else
		self:_setSelection({ [entry.Id] = true }, true)
	end
	self:_closeMenu()
end

-- Selects (or unselects) every row between two view indexes in one change.
function Dropdown:_applyRange(a, b, target)
	local set = copySet(self._selected)
	for index = math.min(a, b), math.max(a, b) do
		local entry = self._view[index]
		if entry and not entry.Divider and not entry.Disabled then
			set[entry.Id] = target or nil
		end
	end
	if next(set) == nil and not self.AllowNone then
		return
	end
	self:_setSelection(set, true)
end

-- The field -------------------------------------------------------------------------------------------------------------

function Dropdown:_loadHeadshot(label, entry)
	local userId = entry.UserId
	local cached = headshots[userId]
	if cached then
		label.Image = cached
		return
	end
	label.Image = ""
	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		end)
		if ok and content then
			headshots[userId] = content
			if label.Parent and label:GetAttribute("LucentUser") == userId then
				label.Image = content
			end
		end
	end)
end

function Dropdown:_entryHasIcon(entry)
	return entry.Image ~= nil or (self.PlayerImages and entry.UserId ~= nil)
end

function Dropdown:_updateField()
	if not self._valueLabel then
		return
	end
	local labels, first = {}, nil
	for _, entry in ipairs(self._display) do
		if not entry.Divider and self._selected[entry.Id] then
			table.insert(labels, entry.Label)
			first = first or entry
		end
	end
	local any = #labels > 0
	local text = any and table.concat(labels, ", ") or "None"
	if self._built then
		Animation.SetText(self._valueLabel, text)
	else
		self._valueLabel.Text = text
	end
	Animation.To(self._valueLabel, "Fast", { TextColor3 = any and Theme.Get("Text") or Theme.Get("TextMuted") })

	local showIcon = first ~= nil and not self.Multi and self:_entryHasIcon(first)
	local icon = self._fieldIcon
	if showIcon then
		icon:SetAttribute("LucentUser", first.UserId)
		if first.Image then
			icon.Image = first.Image
		else
			self:_loadHeadshot(icon, first)
		end
		icon.Visible = true
	else
		icon.Visible = false
	end
	self._valueLabel.Position = UDim2.fromOffset(showIcon and (8 + ICON + 6) or 8, 0)
	self._valueLabel.Size = UDim2.new(1, -((showIcon and (8 + ICON + 6) or 8) + 26), 1, 0)
end

function Dropdown:_applyLayout(animate)
	local named = self.Name ~= nil and self.Name ~= ""
	self.Height = named and HEIGHT_NAMED or HEIGHT_PLAIN
	self._label.Visible = named
	self._field.Position = UDim2.new(0, SIDE, 0, named and 26 or 6)
	if self.Visible then
		if animate then
			Animation.To(self.Root, "Fast", { Size = UDim2.new(1, 0, 0, self.Height) })
		else
			Animation.Snap(self.Root, { Size = UDim2.new(1, 0, 0, self.Height) })
		end
	end
end

-- The list -------------------------------------------------------------------------------------------------------------

local function textWidth(text, size, font)
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, size, font, Vector2.new(4000, 100))
	end)
	return ok and bounds.X or #text * size * 0.55
end

function Dropdown:_computeNaturalWidth()
	if self._naturalWidth then
		return self._naturalWidth
	end
	local size, font = Theme.Get("TextSize"), Theme.Get("Font")
	local cache = {}
	local widest = 0
	for _, entry in ipairs(self._display) do
		local width
		if entry.Divider then
			width = entry.Title and (textWidth(entry.Title, size - 2, font) + 24) or 0
		else
			local text = cache[entry.Label]
			if not text then
				text = textWidth(entry.Label, size, font)
				cache[entry.Label] = text
			end
			local left = 10
			if self:_entryHasIcon(entry) then
				left += ICON + 8
			elseif entry.Color then
				left += DOT + 8
			end
			width = left + text + 30
		end
		if width > widest then
			widest = width
		end
	end
	self._naturalWidth = widest
	return widest
end

local function makeRow(list)
	local row = {}
	local frame = Instance.new("Frame")
	frame.Name = "Row"
	frame.Size = UDim2.new(1, 0, 0, ROW_H)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Visible = false
	frame.Parent = list
	row.Frame = frame

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Position = UDim2.fromOffset(2, 1)
	fill.Size = UDim2.new(1, -4, 1, -2)
	fill.BackgroundTransparency = 1
	fill.BorderSizePixel = 0
	fill.Parent = frame
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = fill
	row.Fill = fill

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Size = UDim2.fromOffset(ICON, ICON)
	icon.BackgroundTransparency = 1
	icon.Visible = false
	icon.Parent = frame
	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(1, 0)
	iconCorner.Parent = icon
	row.Icon = icon

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 11, 0.5, 0)
	dot.Size = UDim2.fromOffset(DOT, DOT)
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.Parent = frame
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot
	row.Dot = dot

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, 10, 0.5, 0)
	label.Size = UDim2.new(1, -40, 0, 18)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = frame
	row.Label = label

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0, 0.5)
	title.Position = UDim2.new(0, 10, 0.5, 0)
	title.Size = UDim2.fromOffset(0, 16)
	title.AutomaticSize = Enum.AutomaticSize.X
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Visible = false
	title.Parent = frame
	row.Title = title

	local line = Instance.new("Frame")
	line.Name = "Line"
	line.AnchorPoint = Vector2.new(0, 0.5)
	line.Position = UDim2.new(0, 10, 0.5, 0)
	line.Size = UDim2.new(1, -20, 0, 1)
	line.BorderSizePixel = 0
	line.Visible = false
	line.Parent = frame
	row.Line = line

	-- the check mark is an "L" turned 45 degrees
	local check = Instance.new("Frame")
	check.Name = "Check"
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.new(1, -18, 0.5, -1)
	check.Size = UDim2.fromOffset(5, 9)
	check.Rotation = 45
	check.BackgroundTransparency = 1
	check.Visible = false
	check.Parent = frame
	row.Check = check
	row.CheckBars = {}
	local bottom = Instance.new("Frame")
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Position = UDim2.fromScale(0, 1)
	bottom.Size = UDim2.new(1, 0, 0, 2)
	bottom.BorderSizePixel = 0
	bottom.Parent = check
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	right.Size = UDim2.new(0, 2, 1, 0)
	right.BorderSizePixel = 0
	right.Parent = check
	for _, bar in ipairs({ bottom, right }) do
		table.insert(row.CheckBars, bar)
	end
	return row
end

-- Fills a pooled row with an entry.
function Dropdown:_bindRow(row, entry)
	row.Entry = entry
	local font, size = Theme.Get("Font"), Theme.Get("TextSize")
	if entry.Divider then
		row.Label.Visible, row.Icon.Visible, row.Dot.Visible, row.Check.Visible = false, false, false, false
		row.Line.Visible = true
		row.Line.BackgroundColor3 = Theme.Get("Highlight")
		row.Line.BackgroundTransparency = 0.85
		if entry.Title then
			row.Title.Visible = true
			row.Title.Font = font
			row.Title.TextSize = size - 2
			row.Title.TextColor3 = Theme.Get("TextMuted")
			row.Title.Text = entry.Title
			local width = textWidth(entry.Title, size - 2, font)
			row.Line.Position = UDim2.new(0, 10 + width + 8, 0.5, 0)
			row.Line.Size = UDim2.new(1, -(10 + width + 8 + 10), 0, 1)
		else
			row.Title.Visible = false
			row.Line.Position = UDim2.new(0, 10, 0.5, 0)
			row.Line.Size = UDim2.new(1, -20, 0, 1)
		end
		row.Fill.BackgroundTransparency = 1
		return
	end

	row.Title.Visible, row.Line.Visible = false, false
	local left = 10
	if self:_entryHasIcon(entry) then
		row.Icon:SetAttribute("LucentUser", entry.UserId)
		if entry.Image then
			row.Icon.Image = entry.Image
		else
			self:_loadHeadshot(row.Icon, entry)
		end
		row.Icon.Visible = true
		row.Dot.Visible = false
		left = 10 + ICON + 8
	elseif entry.Color then
		row.Dot.BackgroundColor3 = entry.Color
		row.Dot.Visible = true
		row.Icon.Visible = false
		left = 10 + DOT + 9
	else
		row.Icon.Visible, row.Dot.Visible = false, false
	end
	row.Label.Visible = true
	row.Label.Font = font
	row.Label.TextSize = size
	row.Label.Text = entry.Label
	row.Label.Position = UDim2.new(0, left, 0.5, 0)
	row.Label.Size = UDim2.new(1, -(left + 30), 0, 18)
end

function Dropdown:_styleRow(row, index)
	local entry = row.Entry
	if not entry or entry.Divider then
		return
	end
	local selected = self._selected[entry.Id] == true
	local hovered = self._hoverIndex == index and not entry.Disabled
	local key = (selected and 1 or 0) + (hovered and 2 or 0) + (entry.Disabled and 4 or 0)
	if row.StyleEntry == entry and row.StyleKey == key and not self._dirty then
		return
	end
	local animate = row.StyleEntry == entry and not self._dirty
	row.StyleEntry, row.StyleKey = entry, key

	local color, transparency = row.Fill.BackgroundColor3, 1
	if selected then
		color, transparency = Theme.Get("Accent"), hovered and 0.68 or 0.8
	elseif hovered then
		color, transparency = Theme.Get("Highlight"), Theme.Get("HoverTransparency")
	end
	if animate then
		Animation.To(row.Fill, "Fast", { BackgroundColor3 = color, BackgroundTransparency = transparency })
	else
		Animation.Snap(row.Fill, { BackgroundColor3 = color, BackgroundTransparency = transparency })
	end
	row.Label.TextColor3 = Theme.Get("Text")
	row.Label.TextTransparency = entry.Disabled and DIM or 0
	row.Icon.ImageTransparency = entry.Disabled and DIM or 0
	row.Dot.BackgroundTransparency = entry.Disabled and DIM or 0
	row.Check.Visible = selected
	for _, bar in ipairs(row.CheckBars) do
		bar.BackgroundColor3 = Theme.Get("Accent")
	end
end

function Dropdown:_renderList()
	if not self._menu then
		return
	end
	local view = self._view
	local listHeight = self._listHeight or ROW_H
	local total = #view * ROW_H
	local maxScroll = math.max(0, total - listHeight)
	self._scroll = math.clamp(self._scroll or 0, 0, maxScroll)
	self._scrollTarget = math.clamp(self._scrollTarget or self._scroll, 0, maxScroll)

	-- while the scroll bar is visible, rows stop short of it so it never overlaps a check mark
	local rowSize = UDim2.new(1, maxScroll > 0 and -10 or 0, 0, ROW_H)
	local first = math.floor(self._scroll / ROW_H) + 1
	for slot, row in ipairs(self._pool) do
		local index = first + slot - 1
		local entry = view[index]
		if entry then
			row.Frame.Visible = true
			row.Frame.Size = rowSize
			row.Frame.Position = UDim2.fromOffset(0, (index - 1) * ROW_H - self._scroll)
			if row.Entry ~= entry or self._dirty then
				self:_bindRow(row, entry)
			end
			row.Index = index
			self:_styleRow(row, index)
		else
			row.Frame.Visible = false
			row.Entry = nil
			row.Index = nil
		end
	end
	self._dirty = false
	self._empty.Visible = #view == 0

	local overflow = maxScroll > 0
	self._bar.Visible = overflow
	if overflow then
		local thumbHeight = math.max(18, listHeight * listHeight / total)
		local travel = listHeight - thumbHeight
		self._thumb.Size = UDim2.new(1, 0, 0, thumbHeight)
		self._thumb.Position = UDim2.fromOffset(0, travel * (self._scroll / maxScroll))
	end
end

function Dropdown:_indexAt(point)
	local list = self._list
	local relative = point.Y - list.AbsolutePosition.Y + (self._scroll or 0)
	local index = math.floor(relative / ROW_H) + 1
	if index < 1 or index > #self._view then
		return nil
	end
	return index
end

function Dropdown:_scrollTo(offset, instant)
	local target = math.clamp(offset, 0, self:_maxScroll())
	self._scrollTarget = target
	if instant then
		self._scroll = target
		self:_renderList()
	end
end

function Dropdown:_layoutMenu(animate)
	local menu = self._menu
	if not menu then
		return
	end
	local rows = math.max(1, math.min(#self._view, self.MaxVisible))
	local listHeight = rows * ROW_H
	local searchHeight = self.Searchable and SEARCH_H or 0
	local fieldWidth = self._field.AbsoluteSize.X
	if fieldWidth <= 0 then
		fieldWidth = self.Instance.AbsoluteSize.X - SIDE * 2
	end
	local width = fieldWidth
	if self.AutoWidth then
		width = math.max(fieldWidth, self:_computeNaturalWidth() + PAD * 2 + (#self._view > self.MaxVisible and 8 or 0))
	end
	local gui = self._gui
	if gui then
		width = math.min(width, math.max(fieldWidth, gui.AbsoluteSize.X - 12))
	end
	self._listHeight = listHeight
	self._menuSize = Vector2.new(width, PAD * 2 + searchHeight + listHeight)
	-- the menu group is BLEED larger on every side so the glass rim and the corners are not clipped
	local function set(object, properties)
		if animate then
			Animation.To(object, "Fast", properties)
		else
			Animation.Snap(object, properties)
		end
	end
	set(self._inner, { Size = UDim2.fromOffset(self._menuSize.X, self._menuSize.Y) })
	set(menu, { Size = UDim2.fromOffset(self._menuSize.X + BLEED * 2, self._menuSize.Y + BLEED * 2) })
	self._list.Position = UDim2.fromOffset(PAD, PAD + searchHeight)
	set(self._list, { Size = UDim2.fromOffset(width - PAD * 2, listHeight) })
	self._dirty = true
	self:_renderList()
	self:_place()
end

function Dropdown:_place()
	local menu, gui = self._menu, self._gui
	if not (menu and gui and self._menuSize) then
		return
	end
	local field = self._field
	-- the menu is positioned relative to the gui, whose AbsolutePosition is not always (0, 0)
	local position, size = field.AbsolutePosition - gui.AbsolutePosition, field.AbsoluteSize
	local view = gui.AbsoluteSize
	local menuSize = self._menuSize
	local x = position.X
	if x + menuSize.X > view.X - 6 then
		x = math.max(6, view.X - 6 - menuSize.X)
	end
	local y = position.Y + size.Y + MENU_GAP
	if y + menuSize.Y > view.Y - 6 and position.Y - MENU_GAP - menuSize.Y >= 6 then
		y = position.Y - MENU_GAP - menuSize.Y
	end
	y = math.max(6, math.min(y, view.Y - 6 - menuSize.Y))
	local target = UDim2.fromOffset(x - BLEED, y + (self._slide or 0) - BLEED)
	if menu.Position ~= target then
		menu.Position = target
	end
end

function Dropdown:_mouse()
	-- in the same space as AbsolutePosition
	local mouse = UserInputService:GetMouseLocation()
	local gui = self._gui
	if gui then
		if not gui.IgnoreGuiInset then
			mouse -= Services.GuiService:GetGuiInset()
		end
		mouse += gui.AbsolutePosition
	end
	return mouse
end

function Dropdown:_ensureMenu()
	if self._menu then
		return
	end
	local menu = Instance.new("CanvasGroup")
	menu.Name = "DropdownMenu"
	menu.BackgroundTransparency = 1
	menu.BorderSizePixel = 0
	menu.GroupTransparency = 1
	menu.Visible = false
	menu.ZIndex = MENU_Z
	menu.Active = false
	self._menu = menu

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.Position = UDim2.fromOffset(BLEED, BLEED)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Active = true
	inner.Parent = menu
	self._inner = inner

	-- sits under the list and over everything else while it's open, so clicks outside the list never reach the page
	local blocker = Instance.new("TextButton")
	blocker.Name = "DropdownBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.BorderSizePixel = 0
	blocker.AutoButtonColor = false
	blocker.Text = ""
	blocker.Active = true
	blocker.Visible = false
	blocker.ZIndex = MENU_Z - 1
	self._blocker = blocker
	self._janitor:Add(blocker)
	self._janitor:Add(blocker.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
			if self:_outsidePress(input) then
				self:_closeMenu()
			end
		end
	end))

	-- a solid-ish backing so the list stays readable over the game, with the glass on top
	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.Size = UDim2.fromScale(1, 1)
	backing.BackgroundColor3 = Theme.Get("Surface")
	backing.BackgroundTransparency = 0.08
	backing.BorderSizePixel = 0
	backing.ZIndex = 1
	backing.Parent = inner
	local backingCorner = Instance.new("UICorner")
	backingCorner.CornerRadius = UDim.new(0, 9)
	backingCorner.Parent = backing
	self._backing = backing

	local body = Instance.new("Frame")
	body.Name = "Glass"
	body.Size = UDim2.fromScale(1, 1)
	body.BorderSizePixel = 0
	body.ZIndex = 2
	body.Active = false
	body.Parent = inner
	local bodyCorner = Instance.new("UICorner")
	bodyCorner.CornerRadius = UDim.new(0, 9)
	bodyCorner.Parent = body
	self._janitor:Add(Glass.Apply(body, { Kind = "Raised" }))

	local searchBox
	if self.Searchable then
		local holder = Instance.new("Frame")
		holder.Name = "Search"
		holder.Position = UDim2.fromOffset(PAD, PAD)
		holder.Size = UDim2.new(1, -PAD * 2, 0, SEARCH_H - 6)
		holder.BackgroundColor3 = Theme.Get("GlassInsetColor")
		holder.BackgroundTransparency = 0.35
		holder.BorderSizePixel = 0
		holder.ZIndex = 3
		holder.Parent = inner
		local holderCorner = Instance.new("UICorner")
		holderCorner.CornerRadius = UDim.new(0, 6)
		holderCorner.Parent = holder
		local holderStroke = Instance.new("UIStroke")
		holderStroke.Color = Theme.Get("Highlight")
		holderStroke.Transparency = 0.85
		holderStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		holderStroke.Parent = holder
		self._searchStroke = holderStroke

		searchBox = Instance.new("TextBox")
		searchBox.Name = "Box"
		searchBox.Size = UDim2.fromScale(1, 1)
		searchBox.BackgroundTransparency = 1
		searchBox.ClearTextOnFocus = false
		searchBox.PlaceholderText = "Search..."
		searchBox.PlaceholderColor3 = Theme.Get("TextMuted")
		searchBox.Text = ""
		searchBox.Font = Theme.Get("Font")
		searchBox.TextSize = Theme.Get("TextSize")
		searchBox.TextColor3 = Theme.Get("Text")
		searchBox.TextXAlignment = Enum.TextXAlignment.Left
		searchBox.ZIndex = 4
		searchBox.Parent = holder
		local boxPadding = Instance.new("UIPadding")
		boxPadding.PaddingLeft, boxPadding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
		boxPadding.Parent = searchBox
		self._search = searchBox
	end

	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ClipsDescendants = true
	list.Active = true
	list.ZIndex = 3
	list.Parent = inner
	self._list = list

	-- the rows are in a group so a search can fade and slide them in together
	local content = Instance.new("CanvasGroup")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Parent = list
	self._rowsGroup = content

	local empty = Instance.new("TextLabel")
	empty.Name = "Empty"
	empty.Size = UDim2.new(1, 0, 0, ROW_H)
	empty.BackgroundTransparency = 1
	empty.Font = Theme.Get("Font")
	empty.TextSize = Theme.Get("TextSize")
	empty.TextColor3 = Theme.Get("TextMuted")
	empty.Text = "No results"
	empty.Visible = false
	empty.Parent = content
	self._empty = empty

	self._pool = {}
	for _ = 1, self.MaxVisible + 2 do
		table.insert(self._pool, makeRow(content))
	end

	-- scrollbar: a thin frame inside a wider hit area on the right edge
	local bar = Instance.new("Frame")
	bar.Name = "Scrollbar"
	bar.AnchorPoint = Vector2.new(1, 0)
	bar.Position = UDim2.fromScale(1, 0)
	bar.Size = UDim2.new(0, 10, 1, 0)
	bar.BackgroundTransparency = 1
	bar.Active = true
	bar.ZIndex = 5
	bar.Visible = false
	bar.Parent = list
	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.AnchorPoint = Vector2.new(1, 0)
	thumb.Position = UDim2.fromOffset(0, 0)
	thumb.Size = UDim2.new(1, 0, 0, 20)
	thumb.BackgroundTransparency = 1
	thumb.BorderSizePixel = 0
	thumb.Parent = bar
	local thumbVisual = Instance.new("Frame")
	thumbVisual.AnchorPoint = Vector2.new(1, 0)
	thumbVisual.Position = UDim2.new(1, -2, 0, 0)
	thumbVisual.Size = UDim2.new(0, 3, 1, 0)
	thumbVisual.BackgroundColor3 = Theme.Get("Highlight")
	thumbVisual.BackgroundTransparency = 0.6
	thumbVisual.BorderSizePixel = 0
	thumbVisual.Parent = thumb
	local thumbCorner = Instance.new("UICorner")
	thumbCorner.CornerRadius = UDim.new(1, 0)
	thumbCorner.Parent = thumbVisual
	self._bar, self._thumb = bar, thumb

	local menuJanitor = self._janitor
	menuJanitor:Add(menu)

	menuJanitor:Add(list.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local mouse = self:_mouse()
		if self._bar.Visible and inside(self._bar, mouse, 0) then
			return
		end
		local index = self:_indexAt(mouse)
		if index then
			self:_pressRow(index)
		end
	end))
	menuJanitor:Add(bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self._thumbDrag = true
			self:_thumbTo(self:_mouse().Y)
		end
	end))
	if searchBox then
		menuJanitor:Add(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
			if self._query ~= searchBox.Text then
				self._query = searchBox.Text
				self._scroll, self._scrollTarget = 0, 0
				self:_buildView()
				self:_layoutMenu(true)
				self:_flashRows()
			end
		end))
	end
end

function Dropdown:_thumbTo(y)
	local total = #self._view * ROW_H
	local listHeight = self._listHeight
	local maxScroll = math.max(0, total - listHeight)
	if maxScroll <= 0 then
		return
	end
	local thumbHeight = math.max(18, listHeight * listHeight / total)
	local travel = math.max(1, listHeight - thumbHeight)
	local ratio = math.clamp((y - self._list.AbsolutePosition.Y - thumbHeight / 2) / travel, 0, 1)
	self:_scrollTo(ratio * maxScroll, true)
end

function Dropdown:_step(dt)
	if not isShown(self.Instance) or clippedOut(self.Instance) then
		self:_closeMenu()
		return
	end
	self:_place()
	local mouse = self:_mouse()
	local list = self._list

	-- smooth scrolling: ease toward the target offset
	local diff = (self._scrollTarget or self._scroll) - self._scroll
	if diff ~= 0 then
		if math.abs(diff) < 0.25 then
			self._scroll = self._scrollTarget
		else
			self._scroll += diff * (1 - math.exp(-dt * 16))
		end
		self:_renderList()
	end

	if self._thumbDrag then
		self:_thumbTo(mouse.Y)
	end

	if self._dragging then
		local top = list.AbsolutePosition.Y
		local bottom = top + list.AbsoluteSize.Y
		if mouse.Y < top then
			self:_scrollTo(self._scroll - 420 * dt, true)
		elseif mouse.Y > bottom then
			self:_scrollTo(self._scroll + 420 * dt, true)
		end
		local clamped = Vector2.new(mouse.X, math.clamp(mouse.Y, top, bottom - 1))
		local index = self:_indexAt(clamped)
		if index and index ~= self._dragLast then
			self:_applyRange(self._dragLast, index, self._dragTarget)
			self._dragLast = index
		end
	end

	local hover = nil
	if not self._thumbDrag and not self._dragging and inside(list, mouse, 0) and not (self._bar.Visible and inside(self._bar, mouse, 0)) then
		hover = self:_indexAt(mouse)
	end
	if hover ~= self._hoverIndex then
		self._hoverIndex = hover
		self:_renderList()
	end
end

function Dropdown:_openMenu()
	if self.Disabled or self._isOpen or self._destroyed then
		return
	end
	local gui = self.Instance:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui then
		return
	end
	if open and open ~= self then
		open:_closeMenu()
	end
	open = self
	self._gui = gui
	self:_ensureMenu()
	self._closeToken += 1
	self._isOpen = true
	self._openedAt = os.clock()
	self._hoverIndex = nil
	self._dragging, self._thumbDrag = false, false

	self._query = ""
	if self._search then
		self._search.Text = ""
	end
	self:_buildView()

	-- scroll so the first selected value is visible
	local wanted = 0
	for index, entry in ipairs(self._view) do
		if not entry.Divider and self._selected[entry.Id] then
			wanted = (index - 1) * ROW_H - (self.MaxVisible * ROW_H) / 2 + ROW_H / 2
			break
		end
	end

	local menu = self._menu
	-- the blocker sits under the list and over everything else - clicks outside the list close it
	self._blocker.Parent = gui
	self._blocker.Visible = true
	Overlay.Set(self)
	menu.Parent = gui
	menu.Visible = true
	self._slide = -8
	self:_layoutMenu()
	self:_scrollTo(wanted, true)
	Animation.To(menu, OPEN_INFO, { GroupTransparency = 0 })
	self:_animateSlide(0, 0.22)

	self._glass:SetActive(true)
	self._chevron:SetRotation(270)
	Tooltip.Hide()

	local janitor = self._openJanitor
	janitor:Add(RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end))
	janitor:Add(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			self:_closeMenu()
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
			if self:_outsidePress(input) then
				self:_closeMenu()
			end
		end
	end))
	janitor:Add(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel and inside(menu, self:_mouse(), 0) then
			self:_scrollTo((self._scrollTarget or self._scroll) - input.Position.Z * ROW_H * 2)
		end
	end))
	janitor:Add(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self._dragging, self._thumbDrag = false, false
		end
	end))

	if self._search then
		task.defer(function()
			if self._isOpen and self._search then
				self._search:CaptureFocus()
			end
		end)
	end
end

function Dropdown:_closeMenu()
	if not self._isOpen then
		return
	end
	self._isOpen = false
	if open == self then
		open = nil
	end
	-- cleared a moment later so the press that closed the list cannot also reach whatever is underneath
	task.delay(0.1, function()
		Overlay.Clear(self)
	end)
	self._openJanitor:Cleanup()
	self._dragging, self._thumbDrag = false, false
	self._hoverIndex = nil
	if self._blocker then
		self._blocker.Visible = false
	end
	if self._search and self._search:IsFocused() then
		self._search:ReleaseFocus()
	end
	self._closeToken += 1
	local token = self._closeToken
	local menu = self._menu
	if menu then
		-- fade out while drifting up a little
		Animation.To(menu, CLOSE_INFO, { GroupTransparency = 1 }).Completed:Once(function()
			if token == self._closeToken and not self._isOpen and menu.Parent then
				menu.Visible = false
			end
		end)
		if not self._destroyed then
			self:_animateSlide(-6, 0.22)
		end
	end
	if not self._destroyed then
		self._glass:SetActive(false)
		self._chevron:SetRotation(90)
	end
end

-- Construction ---------------------------------------------------------------------------------------------------------

function Dropdown.new(parent, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a Dropdown takes a configuration table, e.g. { Name = \"...\", Values = { ... } }")
	assert(typeof(parent) == "Instance", "Lucent: Dropdown.new expects the Instance to parent the dropdown to")

	local self = setmetatable({}, Dropdown)
	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Name = name ~= nil and tostring(name) or nil
	self.Multi = config.Multi == true
	self.DragSelect = config.DragSelect == true
	self.AllowNone = config.AllowNone ~= false
	self.Searchable = config.Searchable == true
	self.MaxVisible = math.max(1, math.floor(tonumber(config.MaxVisible) or 8))
	self.SpecialType = config.SpecialType
	if self.SpecialType ~= nil and self.SpecialType ~= "Player" and self.SpecialType ~= "Team" then
		warn(("[Lucent] Dropdown '%s': SpecialType must be \"Player\" or \"Team\", not %s. It was ignored."):format(
			tostring(self.Name),
			tostring(self.SpecialType)
		))
		self.SpecialType = nil
	end
	self.ExcludeLocalPlayer = config.ExcludeLocalPlayer == true
	self.PlayerImages = config.PlayerImages == true
	self.KeepDisabledPosition = config.KeepDisabledPosition == true
	self.AutoWidth = config.AutoWidth ~= false
	self.Tooltip = config.Tooltip
	self.DisabledTooltip = config.DisabledTooltip
	self.Disabled = config.Disabled == true
	self.Visible = config.Visible ~= false
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._openJanitor = Janitor.new()
	self._destroyed = false
	self._isOpen = false
	self._hover = false
	self._visibleToken = 0
	self._closeToken = 0
	self._selected = {}
	self._query = ""
	self._scroll = 0
	self._disabledRaw = toList(config.DisabledValues)
	self._imagesRaw = type(config.ValueImages) == "table" and table.clone(config.ValueImages) or {}
	self._view, self._display, self._items = {}, {}, {}
	self._byId, self._byLabel, self._disabled, self._images = {}, {}, {}, {}
	if self.SpecialType then
		self._source = self:_collectSpecial()
		self._mode = "Array"
	else
		self._mode, self._source = parseValues(config.Values)
	end

	local height = (self.Name ~= nil and self.Name ~= "") and HEIGHT_NAMED or HEIGHT_PLAIN
	self.Height = height
	local bleedX, bleedY = Theme.Layout.RimBleedX, Theme.Layout.RimBleedY

	local root = Instance.new("Frame")
	root.Name = "Dropdown"
	root.Size = UDim2.new(1, 0, 0, self.Visible and height or 0)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = self.Visible
	root.Parent = parent
	self.Root = root

	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.Position = UDim2.fromOffset(-bleedX, -bleedY)
	fade.Size = UDim2.new(1, bleedX * 2, 1, bleedY * 2)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.GroupTransparency = self.Visible and 0 or 1
	fade.Parent = root
	self._fade = fade

	local surface = Instance.new("TextButton")
	surface.Name = "Surface"
	surface.Position = UDim2.fromOffset(bleedX, bleedY)
	surface.Size = UDim2.new(1, -bleedX * 2, 1, -bleedY * 2)
	surface.AutoButtonColor = false
	surface.BorderSizePixel = 0
	surface.Text = ""
	surface.Parent = fade
	self.Instance = surface

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = surface
	self._glass = self._janitor:Add(Glass.Apply(surface))

	local content = Instance.new("CanvasGroup")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.GroupTransparency = self.Disabled and DIM or 0
	content.ZIndex = 2
	content.Active = false
	content.Parent = surface
	self._content = content

	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.Position = UDim2.fromOffset(SIDE, 6)
	label.Size = UDim2.new(1, -SIDE * 2, 0, 16)
	label.BackgroundTransparency = 1
	label.RichText = true
	label.Font = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = Theme.Get("Text")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = self.Name or ""
	label.Parent = content
	self._label = label

	local field = Instance.new("Frame")
	field.Name = "Field"
	field.Size = UDim2.new(1, -SIDE * 2, 0, FIELD_H)
	field.BackgroundColor3 = Theme.Get("GlassInsetColor")
	field.BackgroundTransparency = Theme.Get("GlassInsetTransparency")
	field.BorderSizePixel = 0
	field.Parent = content
	self._field = field
	local fieldCorner = Instance.new("UICorner")
	fieldCorner.CornerRadius = UDim.new(0, 6)
	fieldCorner.Parent = field
	local fieldStroke = Instance.new("UIStroke")
	fieldStroke.Color = Theme.Get("Highlight")
	fieldStroke.Transparency = 0.8
	fieldStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	fieldStroke.Parent = field
	self._fieldStroke = fieldStroke

	local fieldIcon = Instance.new("ImageLabel")
	fieldIcon.Name = "Icon"
	fieldIcon.AnchorPoint = Vector2.new(0, 0.5)
	fieldIcon.Position = UDim2.new(0, 8, 0.5, 0)
	fieldIcon.Size = UDim2.fromOffset(ICON, ICON)
	fieldIcon.BackgroundTransparency = 1
	fieldIcon.Visible = false
	fieldIcon.Parent = field
	local fieldIconCorner = Instance.new("UICorner")
	fieldIconCorner.CornerRadius = UDim.new(1, 0)
	fieldIconCorner.Parent = fieldIcon
	self._fieldIcon = fieldIcon

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Position = UDim2.fromOffset(8, 0)
	valueLabel.Size = UDim2.new(1, -34, 1, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Font = Theme.Get("Font")
	valueLabel.TextSize = Theme.Get("TextSize")
	valueLabel.TextColor3 = Theme.Get("TextMuted")
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.TextTruncate = Enum.TextTruncate.AtEnd
	valueLabel.Text = "None"
	valueLabel.Parent = field
	self._valueLabel = valueLabel

	self._chevron = self._janitor:Add(Chevron.new(field, {
		Position = UDim2.new(1, -14, 0.5, 0),
		Rotation = 90,
	}))

	self:_applyLayout(false)
	self:_rebuild(false)

	-- Default
	local default = config.Default
	if default ~= nil then
		local set = self:_toSet(default)
		if next(set) ~= nil then
			self:_setSelection(set, false)
		end
	end
	self:_ensureSelection(false)
	self:_syncValue()
	self:_updateField()
	self._built = true

	local janitor = self._janitor
	-- only the field (the box with the arrow) opens the list, not the whole row
	field.Active = true
	janitor:Add(field.MouseEnter:Connect(function()
		self._hover = true
		if not self.Disabled then
			self:_setFieldHover(true)
		end
	end))
	janitor:Add(field.MouseLeave:Connect(function()
		self._hover = false
		self:_setFieldHover(false)
	end))
	janitor:Add(field.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if Overlay.IsOpen() then
				return -- a list is open (or this click closed it): the blocker handles closing
			end
			self:_openMenu()
		end
	end))
	janitor:Add(Tooltip.Attach(surface, function()
		if self.Disabled then
			return self.DisabledTooltip
		end
		return self.Tooltip
	end))

	if self.SpecialType == "Player" then
		janitor:Add(Players.PlayerAdded:Connect(function()
			task.defer(function()
				self:_refreshSpecial()
			end)
		end))
		janitor:Add(Players.PlayerRemoving:Connect(function(player)
			self._leaving = player
			self:_refreshSpecial()
			self._leaving = nil
		end))
	elseif self.SpecialType == "Team" then
		janitor:Add(Teams.ChildAdded:Connect(function()
			task.defer(function()
				self:_refreshSpecial()
			end)
		end))
		janitor:Add(Teams.ChildRemoved:Connect(function()
			task.defer(function()
				self:_refreshSpecial()
			end)
		end))
	end

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" then
			Animation.To(label, "Smooth", { TextColor3 = value })
		elseif key == "GlassInsetColor" then
			Animation.To(field, "Smooth", { BackgroundColor3 = value })
		elseif key == "Font" then
			label.Font, valueLabel.Font = value, value
			self._naturalWidth = nil
			self._dirty = true
		elseif key == "TextSize" then
			label.TextSize, valueLabel.TextSize = value, value
			self._naturalWidth = nil
			self._dirty = true
		end
		if key == "Text" or key == "TextMuted" or key == "Accent" or key == "Highlight" or key == "Font" or key == "TextSize" then
			self._dirty = true
			self:_updateField()
			self:_renderList()
			if key == "Highlight" then
				Animation.To(fieldStroke, "Smooth", { Color = value })
			end
		elseif key == "Surface" and self._backing then
			Animation.To(self._backing, "Smooth", { BackgroundColor3 = value })
		end
	end))

	janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	if type(config.Callback) == "function" then
		self:OnChanged(config.Callback)
	end
	return self
end

-- Methods --------------------------------------------------------------------------------------------------------------

function Dropdown:OnChanged(callback)
	assert(type(callback) == "function", "Lucent: Dropdown:OnChanged expects a function")
	return self.Changed:Connect(function(value)
		local ok, err = pcall(callback, value)
		if not ok then
			warn("[Lucent] Dropdown callback error: " .. tostring(err))
		end
	end)
end

-- value: an identity (dictionary: the key), an array index, or a table of identities / { [identity] = true } for Multi.
function Dropdown:SetValue(value, options)
	if self._destroyed then
		return
	end
	local set = self:_toSet(value)
	if next(set) == nil and not self.AllowNone then
		return
	end
	local fire = not (type(options) == "table" and options.Callback == false)
	self:_setSelection(set, fire)
end

function Dropdown:SetValues(values)
	if self._destroyed then
		return
	end
	if self.SpecialType then
		warn("[Lucent] Dropdown: SetValues is ignored because SpecialType = \"" .. self.SpecialType .. "\" supplies the values.")
		return
	end
	self._mode, self._source = parseValues(values)
	self:_rebuild(true)
end

function Dropdown:AddValues(values)
	if self._destroyed or type(values) ~= "table" then
		return
	end
	if self.SpecialType then
		warn("[Lucent] Dropdown: AddValues is ignored because SpecialType = \"" .. self.SpecialType .. "\" supplies the values.")
		return
	end
	local addMode, entries = parseValues(values)
	if self._mode == "Array" and addMode == "Array" then
		for _, entry in ipairs(entries) do
			if entry.Divider or not self._byId[entry.Id] then
				table.insert(self._source, entry)
				if not entry.Divider then
					self._byId[entry.Id] = entry
				end
			end
		end
	else
		if self._mode == "Array" then -- a list becomes { [text] = text }; dividers cannot exist in a dictionary
			local converted = {}
			for _, entry in ipairs(self._source) do
				if not entry.Divider then
					table.insert(converted, entry)
				end
			end
			self._source = converted
			self._mode = "Dictionary"
		end
		local index = {}
		for position, entry in ipairs(self._source) do
			index[entry.Id] = position
		end
		for _, entry in ipairs(entries) do
			if not entry.Divider then
				if index[entry.Id] then
					self._source[index[entry.Id]] = entry
				else
					table.insert(self._source, entry)
				end
			end
		end
		sortDictionary(self._source)
	end
	self:_rebuild(true)
end

function Dropdown:SetDisabledValues(values)
	if self._destroyed then
		return
	end
	self._disabledRaw = toList(values)
	self:_rebuild(true)
end

function Dropdown:AddDisabledValues(values)
	if self._destroyed then
		return
	end
	for _, item in ipairs(toList(values)) do
		table.insert(self._disabledRaw, item)
	end
	self:_rebuild(true)
end

function Dropdown:SetValueImages(images)
	if self._destroyed then
		return
	end
	self._imagesRaw = type(images) == "table" and table.clone(images) or {}
	self:_rebuild(true)
end

function Dropdown:AddValueImages(images)
	if self._destroyed or type(images) ~= "table" then
		return
	end
	for key, image in pairs(images) do
		self._imagesRaw[key] = image
	end
	self:_rebuild(true)
end

-- Settings go on the name's line, at the right. Reserve keeps the name from going under the gear.
function Dropdown:_keyHost()
	return {
		Parent = self._content,
		Right = SIDE,
		Top = true,
		TopOffset = 4,
		Reserve = function(width)
			if not self._destroyed then
				self._label.Size = UDim2.new(1, -(SIDE * 2 + width), 0, 16)
			end
		end,
	}
end

-- Adds a gear that opens a box of more elements (see Elements/Settings).
function Dropdown:AddSettings(config)
	assert(not self._destroyed, "Lucent: cannot add Settings to a destroyed Dropdown")
	return import("Elements/Settings").new(self, config)
end

function Dropdown:SetName(name)
	if self._destroyed then
		return
	end
	self.Name = name ~= nil and tostring(name) or nil
	local text = self.Name or ""
	Animation.SetText(self._label, text, text == "")
	self:_applyLayout(true)
end

function Dropdown:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	if disabled then
		self:_closeMenu()
		self:_setFieldHover(false)
	elseif self._hover then
		self:_setFieldHover(true)
	end
	Animation.To(self._content, "Smooth", { GroupTransparency = disabled and DIM or 0 })
	Tooltip.Refresh(self.Instance)
end

function Dropdown:SetDragSelect(enabled)
	if self._destroyed then
		return
	end
	self.DragSelect = enabled == true
	if not self.DragSelect then
		self._dragging = false
	end
end

function Dropdown:SetVisible(visible, animate)
	visible = visible ~= false
	if self._destroyed or self.Visible == visible then
		return
	end
	self.Visible = visible
	self._visibleToken += 1
	local token = self._visibleToken
	local instant = animate == false
	local root = self.Root

	if visible then
		root.Visible = true
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 0 })
			Animation.Snap(root, { Size = UDim2.new(1, 0, 0, self.Height) })
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 0 })
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, self.Height) })
		end
	else
		self:_closeMenu()
		self:_setFieldHover(false)
		Tooltip.Hide()
		local function finish()
			if token == self._visibleToken and not self._destroyed then
				root.Visible = false
			end
		end
		if instant then
			Animation.Snap(self._fade, { GroupTransparency = 1 })
			Animation.Snap(root, { Size = UDim2.new(1, 0, 0, 0) })
			finish()
		else
			Animation.To(self._fade, "Smooth", { GroupTransparency = 1 })
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, 0) })
			task.delay(0.16, finish)
		end
	end
end

-- The selected identities in list order (a Multi dropdown can return several, a single one at most one).
function Dropdown:GetActiveValues()
	local active = {}
	for _, entry in ipairs(self._items) do
		if self._selected[entry.Id] then
			table.insert(active, entry.Id)
		end
	end
	return active
end

function Dropdown:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:_closeMenu()
	self._visibleToken += 1
	self._openJanitor:Cleanup()
	self._janitor:Cleanup()
	self.Changed:Destroy()
end

function Dropdown:Destroy()
	if self._destroyed then
		return
	end
	local root = self.Root
	self:_release()
	root:Destroy()
end

function Dropdown:_maxScroll()
	return math.max(0, #self._view * ROW_H - (self._listHeight or ROW_H))
end

function Dropdown:_animateSlide(to, duration)
	self._slideId = (self._slideId or 0) + 1
	local id = self._slideId
	local from = self._slide or 0
	task.spawn(function()
		local start = os.clock()
		while id == self._slideId and not self._destroyed do
			local t = math.min(1, (os.clock() - start) / duration)
			self._slide = from + (to - from) * (1 - (1 - t) ^ 3)
			self:_place()
			if t >= 1 then
				break
			end
			task.wait()
		end
	end)
end

-- Fades and slides the rows in after the search query changed and visible content is updated.
function Dropdown:_flashRows()
	local content = self._rowsGroup
	if not content then
		return
	end
	Animation.Snap(content, { GroupTransparency = 0.75, Position = UDim2.fromOffset(0, 6) })
	Animation.To(content, "Smooth", { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
end

function Dropdown:_setFieldHover(on)
	if self._fieldStroke then
		Animation.To(self._fieldStroke, "Fast", { Transparency = on and 0.45 or 0.8 })
	end
end

-- True for a click that landed outside the open list (and not just as it opened).
function Dropdown:_outsidePress(input)
	if os.clock() - (self._openedAt or 0) < 0.15 or not self._inner then
		return false
	end
	local point = Vector2.new(input.Position.X, input.Position.Y)
	return not (inside(self._inner, point, 2) or inside(self._inner, self:_mouse(), 2))
end

return Dropdown
