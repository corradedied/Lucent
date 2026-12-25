-- Search: the global search bar of a window. Every element that is added to a tab (a Toggle, a Slider, a Button...) is indexed by its
-- name. Typing in the bar finds them with a fuzzy match, and a result takes you to the option: it opens the tab, selects the
-- sub-tab and lights the option up with a flickering glow (Systems/Spotlight).
--
--   local search = window.Search            -- made by Lucent:CreateNavigation (the Search option, see init.lua)
--   search:Focus()                           -- the same as pressing / or Ctrl+F while the menu is open
--   search:SetQuery("aim")                   -- types into the bar
--   search:Jump(toggle)                      -- opens the toggle's tab and lights it up
--   search:Add(row, { Kind = "Button" })     -- makes a custom-made row you findable
--   search:Find("aimbt")                     -- the matches as a list, without any interface
--   search:SetPosition("Top")                -- "Window" (at the top of the core window, above tabs), "Top",
--                                            -- or a Vector2 / UDim2 for the top-left corner of a floating bar
--
-- In the results: a click or pressing Enter clears the search and jumps to the option. The arrow keys move the selection.
--
-- Search.Register(element, kind, config) is called by the Builder for every element.
-- Elements can be excluded with GlobalSearch = false and add words that find them with Keywords = { "..." }.
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Glass = import("Systems/Glass")
local Quality = import("Systems/Quality")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Overlay = import("Systems/Overlay")
local Shadow = import("Systems/Shadow")
local Draggable = import("Systems/Draggable")
local Fuzzy = import("Systems/Fuzzy")
local Spotlight = import("Systems/Lazy")(import, "Systems/Spotlight")
local Icons = import("Assets/Icons")
local Textures = import("Assets/Textures")

local UserInputService = Services.UserInputService
local RunService = Services.RunService

local SEARCH_ICON = "lucent:search"
local CLEAR_ICON = "lucent:x"

local BAR_HEIGHT = 34
local SLOT_HEIGHT = BAR_HEIGHT + 4 -- the bar and 2px above and below it for its ring
local FADE_BLEED = 4 -- the bar sits inside a CanvasGroup (it fades as a whole); this is the room its ring has
local FLOAT_WIDTH = 340
local FLOAT_TOP = 14

local ROW_HEIGHT = 44
local ROW_GAP = 2
local MAX_ROWS = 7
local FOOTER_HEIGHT = 26
local EMPTY_HEIGHT = 74
local LIST_PADDING = 6
local RESULTS_WIDTH = 320 -- the least width of the list
local BLEED = 3 -- spare room around the list so its glass rim is not clipped
local RESULTS_Z = 2147481500 -- over every panel and under the dropdowns' lists (2147482000)
local BAR_Z = 2147481600 -- a floating bar, over its own list
local DEFAULT_MAX = 30

local Search = {}
Search.__index = Search

local instances = {} -- [ScreenGui] = Search
local KIND_LABELS = {
	Toggle = "Toggle",
	Button = "Button",
	Slider = "Slider",
	Dropdown = "Dropdown",
	Input = "Input",
	KeyPicker = "Keybind",
	Colorpicker = "Color",
	Label = "Label",
	Custom = "Custom",
	Divider = "Section",
	Tab = "Tab",
	SubTab = "Page",
}
local KIND_BOOST = { Tab = 40, SubTab = 20, Divider = 8 }
local LABEL_LIMIT = 60

-- Registering -----------------------------------------------------------------------------------------------------------

local function nameOf(element, kind)
	local name
	if kind == "Button" or kind == "Label" or kind == "Divider" then
		name = element.Text
	else
		name = element.Name
	end
	if name == nil then
		return nil
	end
	return tostring(name)
end

local function anchorOf(element)
	if type(element.Label) == "table" and typeof(element.Label.Root) == "Instance" then
		return element.Label.Root -- a KeyPicker / Colorpicker with a row of its own
	end
	local anchor = element.Cell or element.Root or element.Instance
	if typeof(anchor) == "Instance" then
		return anchor
	end
	return nil
end

-- Called by the Builder after every element it creates. kind: "Toggle", "Slider", any elements.
function Search.Register(element, kind, config, host)
	if type(element) ~= "table" or kind == "Image" then
		return
	end
	local settings = type(config) == "table" and config or nil
	if settings and settings.GlobalSearch == false then
		return
	end
	-- an element without it's own name has nothing to find it by ("Toggle" is not a name)
	local named = type(config) == "string"
	if settings then
		named = settings.Name ~= nil or settings.Text ~= nil or settings.Title ~= nil
	end
	if not named then
		return
	end

	local anchor = anchorOf(element)
	if not anchor then
		return
	end

	-- The window it belongs to is found through the interface itself: the element's ancestors lead to the ScreenGui.
	local chain = {}
	local node = anchor.Parent
	local owner = nil
	while node do
		chain[node] = true
		if instances[node] then
			owner = instances[node]
			break
		end
		node = node.Parent
	end
	if not owner then
		return
	end
	owner:_register(element, kind, anchor, chain, settings, host)
end

function Search:_register(element, kind, anchor, chain, settings, host)
	local tab, subTab
	for _, candidate in ipairs(self.Window.Tabs) do
		if chain[candidate.Panel.Content] then
			tab = candidate
			for _, page in ipairs(candidate.SubTabs) do
				if chain[page.Page] then
					subTab = page
					break
				end
			end
			break
		end
	end
	if not tab then
		return -- if it's a dialog or a settings menu, it has no place to jump to
	end

	-- the dependency box the element is in determines whether it can be seen
	local box = element.DependencyBox -- the box of its own (DependsOn = ...)
	if not box and type(host) == "table" and type(host.IsRevealed) == "function" then
		box = host -- the box it was added to
	end

	self._order += 1
	local keywords = nil
	if settings and type(settings.Keywords) == "table" then
		keywords = table.concat(settings.Keywords, " ")
	elseif settings and type(settings.Keywords) == "string" then
		keywords = settings.Keywords
	end
	local entry = {
		Kind = kind,
		Element = element,
		Anchor = anchor,
		Tab = tab,
		SubTab = subTab,
		Box = box,
		Keywords = keywords,
		Order = self._order,
		_labelCheck = kind == "Label",
	}
	table.insert(self._entries, entry)
	self._byElement[element] = entry
end

-- Your own rows ---------------------------------------------------------------------------------------------------------

-- The text a custom row is found by: what it's named, otherwise the text it shows (w/stripped rich text tags).
local function textOfInstance(instance)
	if instance:IsA("TextButton") or instance:IsA("TextLabel") or instance:IsA("TextBox") then
		local text = instance.Text
		if instance.RichText then
			text = text:gsub("<[^>]*>", "")
		end
		return text
	end
	return nil
end

-- Makes a custom-made GuiObject findable: a custom row, button, or label inside a tab's content. A result takes the user to it like any other option.
--   Name       the text it's found by (default: the Text of the object)
--   Keywords   { string } or string, extra words that find it
--   Kind       the small tag shown on the result: "Button", "Toggle", ... or any text (default "Custom")
-- Returns { Instance, Remove() }, or nil when the object is not inside one of this window's tabs. A row that is destroyed or
-- hidden leaves the results by itself. GlobalSearch = false skips it.
function Search:Add(instance, config)
	assert(typeof(instance) == "Instance" and instance:IsA("GuiObject"), "Lucent: Search:Add expects a GuiObject (a row you made, inside a tab)")
	if type(config) == "string" then
		config = { Name = config }
	end
	config = config or {}
	assert(type(config) == "table", "Lucent: Search:Add settings must be a table, like { Name = \"Reset Theme\", Keywords = { \"default\" } }")
	if config.GlobalSearch == false then
		return nil
	end

	local known = self._byElement[instance]
	if known then
		return known.Handle
	end

	local kind = type(config.Kind) == "string" and config.Kind ~= "" and config.Kind or "Custom"
	local name = config.Name
	local proxy = setmetatable({ Instance = instance, Cell = instance }, {
		__index = function(_, key)
			if key == "Name" or key == "Text" then
				if name ~= nil then
					return name
				end
				return textOfInstance(instance)
			elseif key == "Visible" then
				return instance.Visible
			end
			return nil
		end,
	})

	-- the ancestors up to this window's ScreenGui determine which tab/sub-tab the row is in
	local chain = {}
	local node = instance.Parent
	while node and node ~= self.Gui do
		chain[node] = true
		node = node.Parent
	end
	if not node then
		warn("Lucent: Search:Add ignored a row that is not inside this window")
		return nil
	end

	local before = #self._entries
	self:_register(proxy, kind, instance, chain, config, nil)
	local entry = self._byElement[proxy]
	if #self._entries == before or not entry then
		warn("Lucent: Search:Add ignored a row that is not inside the content of a tab (use tab:GetContainer() as its parent)")
		return nil
	end

	local handle = {
		Instance = instance,
		Remove = function()
			local index = table.find(self._entries, entry)
			if index then
				table.remove(self._entries, index)
			end
			self._byElement[proxy] = nil
			self._byElement[instance] = nil
			entry.Handle = nil
		end,
	}
	entry.Handle = handle
	self._byElement[instance] = entry -- search:Jump(row) works too
	return handle
end

-- Reading ---------------------------------------------------------------------------------------------------------------

local function isRevealed(entry)
	local element = entry.Element
	if element.Visible == false then
		return false
	end
	local box = entry.Box
	if box and type(box.IsRevealed) == "function" and not box:IsRevealed() then
		return false
	end
	return true
end

-- The prepared (and cached) name, path and keywords of an entry, or nil when it shouldn't be listed.
function Search:_prepare(entry)
	local raw
	if entry.Kind == "Tab" then
		raw = entry.Tab.Name
	elseif entry.Kind == "SubTab" then
		raw = entry.SubTab.Name
	else
		raw = nameOf(entry.Element, entry.Kind)
	end
	if raw == nil then
		return nil
	end
	if raw ~= entry._raw then
		entry._raw = raw
		entry._name = Fuzzy.Prepare(raw)
	end
	if #entry._name.Chars == 0 then
		return nil
	end
	if entry._labelCheck and #entry._name.Chars > LABEL_LIMIT then
		return nil
	end

	local pathRaw
	if entry.Kind == "Tab" then
		pathRaw = ""
	elseif entry.Kind == "SubTab" then
		pathRaw = entry.Tab.Name
	elseif entry.SubTab then
		pathRaw = entry.Tab.Name .. " " .. entry.SubTab.Name
	else
		pathRaw = entry.Tab.Name
	end
	if pathRaw ~= entry._pathRaw then
		entry._pathRaw = pathRaw
		entry._path = pathRaw ~= "" and Fuzzy.Prepare(pathRaw) or nil
	end
	if entry.Keywords and not entry._keywords then
		entry._keywords = Fuzzy.Prepare(entry.Keywords)
	end
	return entry
end

-- Every entry that can be found currently: the elements, plus the tabs and sub-tabs themselves.
function Search:_collect()
	local gui = self.Gui
	local list = {}
	local kept = {}
	for _, entry in ipairs(self._entries) do
		if entry.Anchor:IsDescendantOf(gui) and not entry.Tab._destroyed then
			table.insert(kept, entry)
			if isRevealed(entry) then
				table.insert(list, entry)
			end
		end
	end
	self._entries = kept -- elements that were destroyed leave the index

	for _, tab in ipairs(self.Window.Tabs) do
		local entry = self._structure[tab]
		if not entry then
			self._order += 1
			entry = { Kind = "Tab", Tab = tab, Anchor = tab.Button.Root, Order = self._order }
			self._structure[tab] = entry
		end
		table.insert(list, entry)
		for _, subTab in ipairs(tab.SubTabs) do
			local sub = self._structure[subTab]
			if not sub then
				self._order += 1
				sub = { Kind = "SubTab", Tab = tab, SubTab = subTab, Anchor = subTab.Button, Order = self._order }
				self._structure[subTab] = sub
			end
			table.insert(list, sub)
		end
	end
	return list
end

-- The matches of a query, best first: { { Entry, Score, Marks, Name (prepared) }, ... }.
function Search:_match(query, limit)
	local compiled = Fuzzy.Compile(query)
	if not compiled then
		return {}
	end
	local found = {}
	for _, entry in ipairs(self:_collect()) do
		if self:_prepare(entry) then
			local score, marks = Fuzzy.Score(compiled, { Name = entry._name, Path = entry._path, Keywords = entry._keywords })
			if score then
				table.insert(found, {
					Entry = entry,
					Score = score + (KIND_BOOST[entry.Kind] or 0),
					Marks = marks,
					Name = entry._name,
				})
			end
		end
	end
	table.sort(found, function(a, b)
		if a.Score ~= b.Score then
			return a.Score > b.Score
		end
		return a.Entry.Order < b.Entry.Order
	end)
	limit = limit or self._max
	while #found > limit do
		table.remove(found)
	end
	return found
end

local function describe(result)
	local entry = result.Entry
	return {
		Name = entry._name.Text,
		Kind = entry.Kind,
		Element = entry.Element,
		Tab = entry.Tab,
		SubTab = entry.SubTab,
		Score = result.Score,
	}
end

-- The matches of a query as plain data, without touching the interface: { { Name, Kind, Element, Tab, SubTab, Score }, ... }.
function Search:Find(query, limit)
	local list = {}
	for _, result in ipairs(self:_match(tostring(query or ""), limit)) do
		table.insert(list, describe(result))
	end
	return list
end

-- Position ---------------------------------------------------------------------------------------------------------------

local function parsePosition(value)
	if value == nil or value == "Window" or value == "Dock" or value == "Docked" then
		return { Kind = "Window" }
	elseif value == "Top" then
		return { Kind = "Top" }
	elseif typeof(value) == "Vector2" then
		return { Kind = "Custom", Value = UDim2.fromOffset(value.X, value.Y) }
	elseif typeof(value) == "UDim2" then
		return { Kind = "Custom", Value = value }
	end
	error('Lucent: the Search Position must be "Window", "Top", a Vector2 or a UDim2')
end

-- config:
--   Enabled         false builds the search without showing it (SetEnabled(true) shows it)
--   Position        "Window" (default: the top of the core window, the tabs move down), "Top" (a floating bar at the top of
--                   the screen), or a Vector2 / UDim2: the top-left corner of a floating bar
--   AnchorPoint     Vector2: which point of a floating bar the Position uses (default 0, 0)
--   Offset          Vector2: moves a floating bar from its Position
--   Width           width of the floating bar (default 340)
--   Placeholder     the hint in the empty bar (default "Search...")
--   MaxResults      how many matches are listed (default 30)
--   Draggable       a floating bar can be moved by its magnifier (default true)
--   HighlightDuration  seconds the option that was jumped to stays lit (default 3.2)
--   FocusKey        Enum.KeyCode or its name that focuses the bar while the menu is open (default "Slash"; false: none).
--                   Ctrl+F always works.
function Search.new(window, config)
	config = type(config) == "table" and config or {}
	local self = setmetatable({}, Search)

	self.Window = window
	self.Gui = window.Gui
	self.Jumped = Signal.new()
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._destroyed = false
	self._entries = {}
	self._byElement = setmetatable({}, { __mode = "k" })
	self._structure = setmetatable({}, { __mode = "k" })
	self._order = 0
	self._query = ""
	self._results = {}
	self._selected = 0
	self._open = false
	self._focused = false
	self._enabled = config.Enabled ~= false
	self._max = math.max(1, math.floor(tonumber(config.MaxResults) or DEFAULT_MAX))
	self._width = tonumber(config.Width) or FLOAT_WIDTH
	self._anchor = typeof(config.AnchorPoint) == "Vector2" and config.AnchorPoint or Vector2.zero
	self._offset = typeof(config.Offset) == "Vector2" and config.Offset or Vector2.zero
	self._position = parsePosition(config.Position)
	self._placeholder = config.Placeholder == nil and "Search..." or tostring(config.Placeholder)
	self._draggable = config.Draggable ~= false
	self._tempFloat = false
	self._dragged = nil
	self._mount = nil
	self._mountToken = 0
	self._rows = {}
	self._resultsToken = 0
	self._holdToken = 0
	self._spot = nil
	self._spotToken = 0
	self._queryToken = 0
	self._highlight = math.max(0.5, tonumber(config.HighlightDuration) or 3.2)

	local focusKey = config.FocusKey
	if focusKey == nil then
		focusKey = "Slash"
	end
	if type(focusKey) == "string" then
		local ok, found = pcall(function()
			return Enum.KeyCode[focusKey]
		end)
		focusKey = ok and found or nil
	end
	self._focusKey = typeof(focusKey) == "EnumItem" and focusKey or nil

	instances[self.Gui] = self
	self._janitor:Add(function()
		if instances[self.Gui] == self then
			instances[self.Gui] = nil
		end
	end)

	self:_build()
	self:_connect()
	self:_applyMount(false)
	return self
end

-- Interface -------------------------------------------------------------------------------------------------------------

function Search:_build()
	local gui = self.Gui
	local janitor = self._janitor
	local accent = Theme.Get("Accent")

	-- The slot in the window's list is as tall as the bar while docked, so the tab rows are pushed down.
	local slot = Instance.new("Frame")
	slot.Name = "Search"
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.Size = UDim2.new(1, 0, 0, 0)
	slot.LayoutOrder = 0 -- tab rows start at 1
	slot.Parent = self.Window:GetList()
	janitor:Add(slot)
	self._slot = slot

	local dockHolder = Instance.new("Frame")
	dockHolder.Name = "Dock"
	dockHolder.BackgroundTransparency = 1
	dockHolder.BorderSizePixel = 0
	dockHolder.Position = UDim2.fromOffset(2, 2)
	dockHolder.Size = UDim2.new(1, -4, 0, BAR_HEIGHT)
	dockHolder.Parent = slot
	self._dockHolder = dockHolder

	-- A floating bar is in the gui, above the panels.
	local floatHolder = Instance.new("Frame")
	floatHolder.Name = "SearchBar"
	floatHolder.BackgroundTransparency = 1
	floatHolder.BorderSizePixel = 0
	floatHolder.Size = UDim2.fromOffset(self._width, BAR_HEIGHT)
	floatHolder.ZIndex = BAR_Z
	floatHolder.Visible = false
	floatHolder.Parent = gui
	janitor:Add(floatHolder)
	self._floatHolder = floatHolder

	local glow = Textures.NewGlow(floatHolder, 0.7)
	glow.Name = "BarGlow"
	glow.ImageColor3 = accent
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.new(1, Textures.Core * 1.4, 1, Textures.Core * 1.4)
	glow.ZIndex = BAR_Z - 1
	self._glow = glow

	-- the whole bar fades as a whole
	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.Position = UDim2.fromOffset(-FADE_BLEED, -FADE_BLEED)
	fade.Size = UDim2.new(1, FADE_BLEED * 2, 1, FADE_BLEED * 2)
	fade.GroupTransparency = 1
	fade.ZIndex = BAR_Z
	fade.Parent = dockHolder
	janitor:Add(fade)
	self._fade = fade

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Position = UDim2.fromOffset(FADE_BLEED, FADE_BLEED)
	bar.Size = UDim2.new(1, -FADE_BLEED * 2, 1, -FADE_BLEED * 2)
	bar.BorderSizePixel = 0
	bar.Parent = fade
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner + 2)
	corner.Parent = bar
	self._bar = bar
	self._glass = janitor:Add(Glass.Apply(bar, { Kind = "Inset", Accent = true }))

	-- the ring that lights up while the bar has focus; its gradient keeps turning
	local ring = Instance.new("UIStroke")
	ring.Name = "Ring"
	ring.Thickness = 1.5
	ring.Color = Color3.new(1, 1, 1)
	ring.Transparency = 1
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Parent = bar
	local ringGradient = Instance.new("UIGradient")
	ringGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent),
		ColorSequenceKeypoint.new(0.3, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.6, accent),
		ColorSequenceKeypoint.new(1, accent),
	})
	ringGradient.Parent = ring
	self._ring, self._ringGradient = ring, ringGradient

	-- a band of light that moves over the bar when it's focused
	local sweep = Instance.new("Frame")
	sweep.Name = "Sweep"
	sweep.BackgroundColor3 = Color3.new(1, 1, 1)
	sweep.BackgroundTransparency = 0.82
	sweep.BorderSizePixel = 0
	sweep.Size = UDim2.fromScale(1, 1)
	sweep.ZIndex = 3
	sweep.Active = false
	sweep.Parent = bar
	local sweepCorner = Instance.new("UICorner")
	sweepCorner.CornerRadius = corner.CornerRadius
	sweepCorner.Parent = sweep
	local sweepGradient = Instance.new("UIGradient")
	sweepGradient.Rotation = 18
	sweepGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sweepGradient.Offset = Vector2.new(-1.2, 0)
	sweepGradient.Parent = sweep
	self._sweep = sweepGradient

	-- the magnifier is the handle of the floating bar AND as the whole button of a compact one
	local grip = Instance.new("TextButton")
	grip.Name = "Grip"
	grip.AutoButtonColor = false
	grip.Text = ""
	grip.BackgroundTransparency = 1
	grip.BorderSizePixel = 0
	grip.Size = UDim2.new(0, BAR_HEIGHT, 1, 0)
	grip.ZIndex = 2
	grip.Parent = bar
	self._grip = grip

	local icon = Icons.new(grip, {
		Icon = SEARCH_ICON,
		Name = "S",
		Size = 16,
		Color = Theme.Get("TextMuted"),
		Tint = true,
		Fallback = "dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 1, 0.5, 0),
	})
	self._icon = icon

	local textBox = Instance.new("TextBox")
	textBox.Name = "Query"
	textBox.BackgroundTransparency = 1
	textBox.BorderSizePixel = 0
	textBox.Position = UDim2.fromOffset(BAR_HEIGHT - 2, 0)
	textBox.Size = UDim2.new(1, -(BAR_HEIGHT - 2) - 40, 1, 0)
	textBox.ClearTextOnFocus = false
	textBox.MultiLine = false
	textBox.TextWrapped = false
	textBox.ClipsDescendants = true
	textBox.RichText = false
	textBox.Text = ""
	textBox.PlaceholderText = self._placeholder
	textBox.PlaceholderColor3 = Theme.Get("TextMuted")
	textBox.FontFace = Theme.Get("Font")
	textBox.TextSize = Theme.Get("TextSize")
	textBox.TextColor3 = Theme.Get("Text")
	textBox.TextXAlignment = Enum.TextXAlignment.Left
	textBox.ZIndex = 2
	textBox.Parent = bar
	self._box = textBox

	-- the number of matches, then the button that clears the bar
	local count = Instance.new("TextLabel")
	count.Name = "Count"
	count.BackgroundTransparency = 1
	count.AnchorPoint = Vector2.new(1, 0.5)
	count.Position = UDim2.new(1, -30, 0.5, 0)
	count.Size = UDim2.fromOffset(28, 16)
	count.FontFace = Theme.Get("FontBold")
	count.TextSize = Theme.Get("TextSize") - 3
	count.TextColor3 = accent
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.TextTransparency = 1
	count.Text = ""
	count.ZIndex = 2
	count.Parent = bar
	self._count = count

	local clear = Instance.new("TextButton")
	clear.Name = "Clear"
	clear.AutoButtonColor = false
	clear.Text = ""
	clear.BorderSizePixel = 0
	clear.AnchorPoint = Vector2.new(1, 0.5)
	clear.Position = UDim2.new(1, -6, 0.5, 0)
	clear.Size = UDim2.fromOffset(20, 20)
	clear.Visible = false
	clear.ZIndex = 2
	clear.Parent = bar
	local clearCorner = Instance.new("UICorner")
	clearCorner.CornerRadius = UDim.new(1, 0)
	clearCorner.Parent = clear
	janitor:Add(Glass.Interactive(clear, { Kind = "Raised" }))
	local clearIcon = Icons.new(clear, {
		Icon = CLEAR_ICON,
		Name = "x",
		Size = 10,
		Color = Theme.Get("TextMuted"),
		Tint = true,
		Fallback = "none",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	self._clear, self._clearIcon = clear, clearIcon

	-- the key that focuses the bar, shown while it's empty
	local hint
	do
		local chip, _, label = Glass.Chip(bar, self._focusKey and (self._focusKey == Enum.KeyCode.Slash and "/" or string.upper(self._focusKey.Name)) or "CTRL F", {
			Height = 18,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
		})
		chip.ZIndex = 2
		label.ZIndex = 2
		label.TextTransparency = 0.25
		hint = chip
	end
	self._hint = hint

	-- The list of results, over every panel. It's made once and reused.
	local results = Instance.new("CanvasGroup")
	results.Name = "SearchResults"
	results.BackgroundTransparency = 1
	results.BorderSizePixel = 0
	results.ZIndex = RESULTS_Z
	results.GroupTransparency = 1
	results.Visible = false
	results.Size = UDim2.fromOffset(RESULTS_WIDTH, 0)
	results.Parent = gui
	janitor:Add(results)
	self._results_frame = results

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.BackgroundTransparency = 1
	inner.Position = UDim2.fromOffset(BLEED, BLEED)
	inner.Size = UDim2.new(1, -BLEED * 2, 1, -BLEED * 2)
	inner.Parent = results

	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.BackgroundColor3 = Theme.Get("Surface")
	backing.BackgroundTransparency = 0.08
	backing.BorderSizePixel = 0
	backing.Size = UDim2.fromScale(1, 1)
	backing.Parent = inner
	local backingCorner = Instance.new("UICorner")
	backingCorner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner + 3)
	backingCorner.Parent = backing
	self._backing = backing

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BorderSizePixel = 0
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = inner
	local bodyCorner = Instance.new("UICorner")
	bodyCorner.CornerRadius = backingCorner.CornerRadius
	bodyCorner.Parent = body
	janitor:Add(Glass.Apply(body, { Kind = "Raised" }))
	Depth.Apply(body, "Surface", 0.7)
	self._body = body

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, LIST_PADDING)
	scroll.Size = UDim2.new(1, 0, 1, -(LIST_PADDING + FOOTER_HEIGHT))
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = accent
	scroll.ScrollBarImageTransparency = 0.45
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.None
	scroll.ElasticBehavior = Enum.ElasticBehavior.Never
	scroll.ClipsDescendants = true
	scroll.Parent = body
	self._scroll = scroll

	local empty = Instance.new("TextLabel")
	empty.Name = "Empty"
	empty.BackgroundTransparency = 1
	empty.Position = UDim2.fromOffset(0, 8)
	empty.Size = UDim2.new(1, 0, 0, EMPTY_HEIGHT - FOOTER_HEIGHT - 8)
	empty.FontFace = Theme.Get("Font")
	empty.TextSize = Theme.Get("TextSize") - 1
	empty.TextColor3 = Theme.Get("TextMuted")
	empty.TextWrapped = true
	empty.RichText = true
	empty.TextTransparency = 1
	empty.Text = ""
	empty.Parent = body
	self._empty = empty

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.BackgroundTransparency = 1
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT)
	footer.Parent = body
	local line = Instance.new("Frame")
	line.Name = "Line"
	line.BackgroundColor3 = Theme.Get("StrokeColor")
	line.BackgroundTransparency = Theme.Get("DividerTransparency")
	line.BorderSizePixel = 0
	line.Size = UDim2.new(1, 0, 0, 1)
	line.Parent = footer
	Glass.FadeDivider(line)
	local total = Instance.new("TextLabel")
	total.Name = "Total"
	total.BackgroundTransparency = 1
	total.Position = UDim2.fromOffset(12, 1)
	total.Size = UDim2.new(0.3, -12, 1, -1)
	total.FontFace = Theme.Get("FontBold")
	total.TextSize = Theme.Get("TextSize") - 3
	total.TextColor3 = accent
	total.TextXAlignment = Enum.TextXAlignment.Left
	total.Text = ""
	total.Parent = footer
	local tips = Instance.new("TextLabel")
	tips.Name = "Tips"
	tips.BackgroundTransparency = 1
	tips.AnchorPoint = Vector2.new(1, 0)
	tips.Position = UDim2.new(1, -12, 0, 1)
	tips.Size = UDim2.new(0.7, -12, 1, -1)
	tips.FontFace = Theme.Get("Font")
	tips.TextSize = Theme.Get("TextSize") - 3
	tips.TextColor3 = Theme.Get("TextMuted")
	tips.TextXAlignment = Enum.TextXAlignment.Right
	tips.TextTruncate = Enum.TextTruncate.AtEnd
	tips.Text = "Click & enter: jump"
	tips.Parent = footer
	self._total = total

	self._shadow = janitor:Add(Shadow.new(results))

	-- Theme
	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Accent" then
			glow.ImageColor3 = value
			count.TextColor3 = value
			total.TextColor3 = value
			scroll.ScrollBarImageColor3 = value
			ringGradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, value),
				ColorSequenceKeypoint.new(0.3, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.6, value),
				ColorSequenceKeypoint.new(1, value),
			})
			if self._focused then
				icon:SetColor(value, "Smooth")
			end
		elseif key == "Text" then
			textBox.TextColor3 = value
		elseif key == "TextMuted" then
			textBox.PlaceholderColor3 = value
			tips.TextColor3 = value
			empty.TextColor3 = value
			if not self._focused then
				icon:SetColor(value, "Smooth")
			end
			clearIcon:SetColor(value, "Smooth")
		elseif key == "Surface" then
			backing.BackgroundColor3 = value
		elseif key == "Font" then
			textBox.FontFace = value
			tips.FontFace = value
			empty.FontFace = value
		elseif key == "FontBold" then
			count.FontFace = value
			total.FontFace = value
		elseif key == "TextSize" then
			textBox.TextSize = value
		end
	end))

	-- a floating bar can be dragged by the magnifier
	self._drag = janitor:Add(Draggable.new(grip, floatHolder, {
		Bounds = gui,
		Enabled = false,
		Smoothing = function()
			return self.Window._dragSmoothing
		end,
		OnEnded = function()
			self._dragged = true -- from now on, the bar stays where it was left
		end,
		OnClick = function()
			self:Focus()
		end,
	}))
end

-- Docked: the slot holds the bar and the tabs go under it. Floating: the bar is top of the window. Off: neither.
function Search:_desiredMount()
	if not self._enabled then
		return "off"
	end
	if self._position.Kind == "Window" then
		if self.Window._compact and self._tempFloat then
			return "float"
		end
		return "dock"
	end
	return "float"
end

function Search:_screen()
	return self.Gui.AbsoluteSize
end

-- Where the floating bar's top-left corner goes, in pixels of the gui.
function Search:_floatPoint()
	local screen = self:_screen()
	local size = Vector2.new(self._width, BAR_HEIGHT)
	local point
	if self._dragged and self._position.Kind ~= "Window" then
		point = Vector2.new(self._floatHolder.Position.X.Offset, self._floatHolder.Position.Y.Offset)
	elseif self._position.Kind == "Top" then
		point = Vector2.new((screen.X - size.X) / 2, FLOAT_TOP) + self._offset
	elseif self._position.Kind == "Custom" then
		local value = self._position.Value
		point = Vector2.new(
			value.X.Scale * screen.X + value.X.Offset,
			value.Y.Scale * screen.Y + value.Y.Offset
		) - self._anchor * size + self._offset
	else
		-- docked, but the window is compact: the bar opens over the window's header
		local root = self.Window.Root
		point = Vector2.new(root.Position.X.Offset + 6, root.Position.Y.Offset + 6)
		self._width = math.max(self._width, 260)
	end
	return Draggable.Clamp(point, size, screen)
end

function Search:_layoutFloat(animate)
	local point = self:_floatPoint()
	local holder = self._floatHolder
	holder.Size = UDim2.fromOffset(self._width, BAR_HEIGHT)
	local goal = UDim2.fromOffset(point.X, point.Y)
	if animate then
		Animation.To(holder, "Glide", { Position = goal })
	else
		Animation.Snap(holder, { Position = goal })
	end
	self._drag:SetEnabled(self._draggable and self._mount == "float")
end

-- Toggles the floating bar with the window's menu.
function Search:_syncFloatFade()
	if self._mount ~= "float" then
		return
	end
	local visible = self.Window:IsVisible()
	self._fadeToken = (self._fadeToken or 0) + 1
	local token = self._fadeToken
	if visible then
		self._floatHolder.Visible = true
		Animation.To(self._fade, "Show", { GroupTransparency = 0 })
		Animation.To(self._glow, "Smooth", { ImageTransparency = self._focused and 0.72 or 1 })
	else
		Animation.To(self._glow, "Hide", { ImageTransparency = 1 })
		Animation.To(self._fade, "Hide", { GroupTransparency = 1 }).Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and token == self._fadeToken and self._mount == "float" then
				self._floatHolder.Visible = false
			end
		end)
	end
end

-- Moves the bar to where it can be: a slide-down of the tabs when docking, a fade when it floats.
function Search:_applyMount(animate)
	local want = self:_desiredMount()
	local iconOnly = want == "dock" and self.Window._compact
	if want == self._mount then
		if want == "float" then
			self:_layoutFloat(animate)
		end
		self:_setIconOnly(iconOnly, animate)
		return
	end

	self._mountToken += 1
	local token = self._mountToken
	local previous = self._mount
	self._mount = want
	self:_closeResults(true)

	local function arrive()
		if token ~= self._mountToken then
			return
		end
		local duration = animate and "Expand" or "Instant"
		if want == "dock" then
			self._floatHolder.Visible = false
			self._fade.Parent = self._dockHolder
			self._fade.ZIndex = 1
			self._slot.ClipsDescendants = true
			Animation.To(self._slot, duration, { Size = UDim2.new(1, 0, 0, SLOT_HEIGHT) }).Completed:Once(function()
				if token == self._mountToken then
					self._slot.ClipsDescendants = false
				end
			end)
			self:_setIconOnly(iconOnly, false)
			Animation.To(self._fade, animate and "Show" or "Instant", { GroupTransparency = 0 })
			self._drag:SetEnabled(false)
		elseif want == "float" then
			self._fade.Parent = self._floatHolder
			self._fade.ZIndex = BAR_Z
			self:_setIconOnly(false, false)
			self._slot.ClipsDescendants = true
			Animation.To(self._slot, animate and "Collapse" or "Instant", { Size = UDim2.new(1, 0, 0, 0) })
			self:_layoutFloat(false)
			if self.Window:IsVisible() then
				self._floatHolder.Visible = true
				Animation.To(self._fade, animate and "Show" or "Instant", { GroupTransparency = 0 })
			end
			self._drag:SetEnabled(self._draggable)
		else
			self._floatHolder.Visible = false
			self._slot.ClipsDescendants = true
			Animation.To(self._slot, animate and "Collapse" or "Instant", { Size = UDim2.new(1, 0, 0, 0) })
			self._drag:SetEnabled(false)
		end
	end

	if animate and previous ~= nil and previous ~= "off" then
		Animation.To(self._fade, "Fast", { GroupTransparency = 1 }).Completed:Once(arrive)
	else
		arrive()
	end
end

-- A compact window shows only the magnifier.
function Search:_setIconOnly(iconOnly, animate)
	if self._iconOnly == iconOnly then
		return
	end
	self._iconOnly = iconOnly
	local preset = animate == false and "Instant" or "Smooth"
	local parts = { self._box, self._count, self._clear, self._hint }
	for _, part in ipairs(parts) do
		part.Visible = not iconOnly and (part ~= self._clear or self._query ~= "")
	end
	self._grip.Size = iconOnly and UDim2.fromScale(1, 1) or UDim2.new(0, BAR_HEIGHT, 1, 0)
	Animation.To(self._icon.Root, preset, {
		Position = iconOnly and UDim2.new(0.5, 0, 0.5, 0) or UDim2.new(0.5, 1, 0.5, 0),
	})
end

-- Events ----------------------------------------------------------------------------------------------------------------

function Search:_connect()
	local janitor = self._janitor
	local window = self.Window
	local box = self._box

	janitor:Add(box:GetPropertyChangedSignal("Text"):Connect(function()
		if self._settingText then
			return
		end
		-- the focus key just pressed typed its character: restore the text
		if self._guardChar and os.clock() < (self._guardUntil or 0) and box.Text == (self._guardBefore or "") .. self._guardChar then
			local before = self._guardBefore or ""
			self._guardChar = nil
			self._settingText = true
			box.Text = before
			self._settingText = false
			return
		end
		self:_onQuery(box.Text)
	end))
	janitor:Add(box.Focused:Connect(function()
		self:_setFocused(true)
	end))
	janitor:Add(box.FocusLost:Connect(function(enter)
		self:_setFocused(false)
		if enter and self._open and self._selected > 0 then
			self:_activate(self._selected)
		end
	end))

	janitor:Add(self._bar.MouseEnter:Connect(function()
		self._glass:SetHover(true)
	end))
	janitor:Add(self._bar.MouseLeave:Connect(function()
		self._glass:SetHover(false)
	end))

	janitor:Add(self._grip.Activated:Connect(function()
		if self._mount == "dock" then
			if self._iconOnly then
				self._tempFloat = true
				self:_applyMount(true)
				task.delay(0.25, function()
					self:Focus()
				end)
			else
				self:Focus()
			end
		end
	end))

	janitor:Add(self._clear.Activated:Connect(function()
		self:Clear()
		self:Focus()
	end))

	janitor:Add(window.VisibleChanged:Connect(function(visible)
		if not visible then
			self:_closeResults(false)
			box:ReleaseFocus()
			self:_endTempFloat()
		end
		self:_syncFloatFade()
	end))
	janitor:Add(window.CompactChanged:Connect(function()
		if not window._compact then
			self._tempFloat = false
		end
		self:_applyMount(true)
	end))
	janitor:Add(self.Gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self._mount == "float" then
			self:_layoutFloat(false)
		end
		if self._open then
			self:_placeResults(false)
		end
	end))
	-- the list stays under the bar while the bar (or the window) moves
	janitor:Add(self._fade:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
		if self._open then
			self:_placeResults(false)
		end
	end))
	janitor:Add(self._fade:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self._open then
			self:_placeResults(false)
		end
	end))

	janitor:Add(UserInputService.InputBegan:Connect(function(input, processed)
		self:_onInput(input, processed)
	end))
end

function Search:_onInput(input, processed)
	local kind = input.UserInputType
	if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
		-- a click outside the bar that was not taken by anything closes the list (see _closeResults)
		if self._open then
			-- an input's position is measured the way gui objects are (not from the top of the screen, which is the mouse location)
			local point = Vector2.new(input.Position.X, input.Position.Y)
			if not self:_over(point) then
				self:_closeResults(true, true)
			end
		end
		return
	end
	if kind ~= Enum.UserInputType.Keyboard then
		return
	end

	local key = input.KeyCode
	if key == Enum.KeyCode.Escape and (self._open or self._focused) then
		self:_closeResults(true)
		self._box:ReleaseFocus()
		self:_endTempFloat()
		return
	end
	if self._focused then
		if key == Enum.KeyCode.Down then
			self:_move(1)
		elseif key == Enum.KeyCode.Up then
			self:_move(-1)
		end
		return
	end

	if processed or not self.Window:IsVisible() or not self._enabled then
		return
	end
	local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
	if (key == Enum.KeyCode.F and ctrl) or (self._focusKey and key == self._focusKey and not ctrl) then
		-- the keys used to toggle the search is taken out in the Text handler
		self._guardChar = nil
		if not ctrl then
			self._guardChar = key == Enum.KeyCode.Slash and "/" or (#key.Name == 1 and string.lower(key.Name) or nil)
			self._guardBefore = self._box.Text
		end
		self._guardUntil = os.clock() + 0.5
		task.defer(function()
			self:Focus()
		end)
	end
end

local function contains(object, point)
	if not object or not object.Visible then
		return false
	end
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return point.X >= position.X and point.X <= position.X + size.X and point.Y >= position.Y and point.Y <= position.Y + size.Y
end

-- Whether a point (an input's position) is on the bar or the open list.
function Search:_over(point)
	return contains(self._fade, point) or contains(self._results_frame, point)
end

function Search:_endTempFloat()
	if self._tempFloat and self._query == "" then
		self._tempFloat = false
		self:_applyMount(true)
	end
end

-- The bar -------------------------------------------------------------------------------------------------------------

function Search:_setFocused(focused)
	if self._focused == focused then
		return
	end
	self._focused = focused
	local accent = Theme.Get("Accent")

	self._glass:SetActive(focused)
	self._icon:SetColor(focused and accent or Theme.Get("TextMuted"), "Smooth")
	self._icon:SetSize(focused and 18 or 16)
	Animation.To(self._ring, "Smooth", { Transparency = focused and 0.3 or 1 })
	Animation.To(self._glow, "Smooth", { ImageTransparency = (focused and self._mount == "float") and 0.72 or 1 })
	self:_updateAccessories()

	if self._spin then
		self._spin:Disconnect()
		self._spin = nil
	end
	if focused then
		-- the light that goes around the ring, and one across the bar
		self._sweep.Offset = Vector2.new(-1.2, 0)
		Animation.To(self._sweep, TweenInfo.new(0.85, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Offset = Vector2.new(1.2, 0),
		})
		if not Quality.IsLow() then -- Low quality: the ring doesn't spin
			self._spin = RunService.RenderStepped:Connect(function(dt)
				self._ringGradient.Rotation = (self._ringGradient.Rotation + dt * 140) % 360
			end)
		end
		if self._query ~= "" and not self._open then
			self:_onQuery(self._box.Text)
		end
	else
		self:_endTempFloatSoon()
	end
end

function Search:_endTempFloatSoon()
	task.delay(0.2, function()
		if not self._destroyed and not self._focused and not self._open then
			self:_endTempFloat()
		end
	end)
end

-- The count, the clear button and the key hint use what is typed.
function Search:_updateAccessories()
	local hasText = self._query ~= ""
	local compact = self._iconOnly
	self._clear.Visible = hasText and not compact
	self._hint.Visible = not hasText and not self._focused and not compact
	if hasText then
		self._count.Text = tostring(#self._results)
		Animation.To(self._count, "Fast", { TextTransparency = 0 })
	else
		Animation.To(self._count, "Fast", { TextTransparency = 1 })
	end
	self._box.Size = UDim2.new(1, -(BAR_HEIGHT - 2) - (hasText and 58 or 40), 1, 0)
	self._count.Position = UDim2.new(1, -30, 0.5, 0)
end

function Search:Focus()
	if self._destroyed or not self._enabled or not self.Window:IsVisible() then
		return
	end
	if self._iconOnly then
		self._tempFloat = true
		self:_applyMount(true)
		task.delay(0.25, function()
			self._box:CaptureFocus()
		end)
		return
	end
	self._box:CaptureFocus()
end

function Search:Blur()
	self._box:ReleaseFocus()
end

function Search:GetQuery()
	return self._query
end

function Search:SetQuery(text)
	text = tostring(text or "")
	self._box.Text = text
end

-- Empties the bar and closes the list.
function Search:Clear()
	self._settingText = true
	self._box.Text = ""
	self._settingText = false
	self._query = ""
	self._results = {}
	self._selected = 0
	self:_closeResults(true)
	self:_updateAccessories()
	self.Changed:Fire("", 0)
end

function Search:_onQuery(text)
	self._query = text
	local trimmed = string.match(text, "^%s*(.-)%s*$")
	if trimmed == "" then
		self._results = {}
		self._selected = 0
		self:_closeResults(true)
		self:_updateAccessories()
		self.Changed:Fire("", 0)
		return
	end
	self._results = self:_match(text)
	self._selected = #self._results > 0 and 1 or 0
	self:_renderResults()
	self:_updateAccessories()
	self.Changed:Fire(text, #self._results)
end

-- The list ---------------------------------------------------------------------------------------------------------------

local function newRow(self, index)
	local row = Instance.new("CanvasGroup")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Size = UDim2.new(1, -12, 0, ROW_HEIGHT)
	row.Visible = false
	row.Parent = self._scroll

	local hit = Instance.new("TextButton")
	hit.Name = "Hit"
	hit.AutoButtonColor = false
	hit.Text = ""
	hit.BorderSizePixel = 0
	hit.Position = UDim2.fromOffset(1, 1)
	hit.Size = UDim2.new(1, -2, 1, -2)
	hit.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = hit
	local glass = Glass.Interactive(hit, { Kind = "Raised", Accent = true })
	Depth.Apply(hit, "Button", 0.6)

	local mark = Instance.new("Frame") -- the bar at the left of the selected row
	mark.Name = "Mark"
	mark.BackgroundColor3 = Theme.Get("Accent")
	mark.BorderSizePixel = 0
	mark.AnchorPoint = Vector2.new(0, 0.5)
	mark.Position = UDim2.new(0, 3, 0.5, 0)
	mark.Size = UDim2.fromOffset(3, 0)
	mark.ZIndex = 3
	mark.Parent = hit
	local markCorner = Instance.new("UICorner")
	markCorner.CornerRadius = UDim.new(1, 0)
	markCorner.Parent = mark

	local icon = Icons.new(hit, {
		Icon = nil,
		Name = "?",
		Size = 16,
		Color = Theme.Get("TextMuted"),
		Fallback = "dot",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 14, 0.5, 0),
	})

	local name = Instance.new("TextLabel")
	name.Name = "Name"
	name.BackgroundTransparency = 1
	name.RichText = true
	name.Position = UDim2.fromOffset(40, 6)
	name.Size = UDim2.new(1, -40 - 92, 0, 18)
	name.FontFace = Theme.Get("Font")
	name.TextSize = Theme.Get("TextSize")
	name.TextColor3 = Theme.Get("Text")
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 2
	name.Parent = hit

	local path = Instance.new("TextLabel")
	path.Name = "Path"
	path.BackgroundTransparency = 1
	path.Position = UDim2.fromOffset(40, 24)
	path.Size = UDim2.new(1, -40 - 92, 0, 14)
	path.FontFace = Theme.Get("Font")
	path.TextSize = Theme.Get("TextSize") - 3
	path.TextColor3 = Theme.Get("TextMuted")
	path.TextXAlignment = Enum.TextXAlignment.Left
	path.TextTruncate = Enum.TextTruncate.AtEnd
	path.ZIndex = 2
	path.Parent = hit

	local kind = Instance.new("TextLabel")
	kind.Name = "Kind"
	kind.BackgroundTransparency = 1
	kind.AnchorPoint = Vector2.new(1, 0.5)
	kind.Position = UDim2.new(1, -12, 0.5, 0)
	kind.Size = UDim2.fromOffset(78, 16)
	kind.FontFace = Theme.Get("FontBold")
	kind.TextSize = Theme.Get("TextSize") - 4
	kind.TextColor3 = Theme.Get("TextMuted")
	kind.TextTransparency = 0.25
	kind.TextXAlignment = Enum.TextXAlignment.Right
	kind.ZIndex = 2
	kind.Parent = hit

	local record = {
		Frame = row,
		Hit = hit,
		Glass = glass,
		Mark = mark,
		Icon = icon,
		Name = name,
		Path = path,
		Kind = kind,
		Index = index,
		Janitor = Janitor.new(),
	}
	record.Janitor:Add(glass)
	record.Janitor:Add(hit.MouseEnter:Connect(function()
		if self._selected ~= record.Index then
			self:_select(record.Index, false)
		end
	end))
	record.Janitor:Add(hit.MouseButton1Click:Connect(function()
		self:_activate(record.Index)
	end))
	record.Janitor:Add(hit.MouseButton2Click:Connect(function()
		self:_activate(record.Index)
	end))
	record.Janitor:Add(function()
		icon:Destroy()
	end)
	return record
end

function Search:_fillRow(row, result)
	local entry = result.Entry
	local accent = Theme.Get("Accent")
	row.Result = result
	row.Name.Text = Fuzzy.Highlight(result.Name, result.Marks, accent:ToHex())

	local pathText
	if entry.Kind == "Tab" then
		pathText = "Open this tab"
	elseif entry.Kind == "SubTab" then
		pathText = entry.Tab.Name
	elseif entry.SubTab then
		pathText = entry.Tab.Name .. "  >  " .. entry.SubTab.Name
	else
		pathText = entry.Tab.Name
	end
	row.Path.Text = pathText
	row.Kind.Text = string.upper(KIND_LABELS[entry.Kind] or entry.Kind)

	local source = entry.Tab.Icon
	if row.IconSource ~= source or row.IconName ~= entry.Tab.Name then
		row.IconSource, row.IconName = source, entry.Tab.Name
		row.Icon:Set(source, entry.Tab.Name, entry.Tab.IconTint ~= false)
	end
end

function Search:_resultsHeight(count)
	if count == 0 then
		return EMPTY_HEIGHT
	end
	local rows = math.min(count, MAX_ROWS)
	return LIST_PADDING + rows * (ROW_HEIGHT + ROW_GAP) + FOOTER_HEIGHT
end

-- Places the list under the bar or over it when there is no room below, as wide as the bar or at least RESULTS_WIDTH.
function Search:_placeResults(animate)
	local frame = self._results_frame
	local gui = self.Gui
	local screen = gui.AbsoluteSize
	local origin = gui.AbsolutePosition
	local bar = self._bar
	local barPosition = bar.AbsolutePosition - origin
	local barSize = bar.AbsoluteSize

	local width = math.max(barSize.X, RESULTS_WIDTH)
	width = math.min(width, screen.X - 16)
	local wanted = self:_resultsHeight(#self._results)
	local below = screen.Y - (barPosition.Y + barSize.Y) - 12
	local above = barPosition.Y - 12
	local flip = below < math.min(wanted, 200) and above > below
	local height = math.min(wanted, math.max(flip and above or below, EMPTY_HEIGHT))

	local x = math.clamp(barPosition.X, 8, math.max(8, screen.X - width - 8))
	local y
	if flip then
		y = barPosition.Y - 6 - height
	else
		y = barPosition.Y + barSize.Y + 6
	end

	local goalSize = UDim2.fromOffset(width + BLEED * 2, height + BLEED * 2)
	local goalPosition = UDim2.fromOffset(x - BLEED, y - BLEED)
	if animate then
		Animation.To(frame, "Glide", { Size = goalSize, Position = goalPosition })
	else
		Animation.Snap(frame, { Size = goalSize, Position = goalPosition })
	end
	self._flip = flip
end

function Search:_openResults()
	if self._open then
		return
	end
	self._open = true
	self._resultsToken += 1
	self._holdToken += 1
	local frame = self._results_frame
	self._settleSize = true

	frame.Visible = true
	self:_placeResults(false)
	local goalPosition = frame.Position
	local slide = self._flip and 10 or -10
	frame.Position = UDim2.new(goalPosition.X.Scale, goalPosition.X.Offset, goalPosition.Y.Scale, goalPosition.Y.Offset + slide)
	Animation.To(frame, "Expand", { Position = goalPosition })
	Animation.To(frame, "Show", { GroupTransparency = 0 })

	Overlay.Set(self)
end

-- swallow: blocks elements from reacting to the click that closed the list.
function Search:_closeResults(animate, swallow)
	if not self._open then
		return
	end
	self._open = false
	self._resultsToken += 1
	local token = self._resultsToken
	local frame = self._results_frame

	if swallow then
		self._holdToken += 1
		local hold = self._holdToken
		task.delay(0.3, function()
			if hold == self._holdToken then
				Overlay.Clear(self)
			end
		end)
	else
		Overlay.Clear(self)
	end

	if animate == false then
		frame.GroupTransparency = 1
		frame.Visible = false
		return
	end
	Animation.To(frame, "Hide", { GroupTransparency = 1 }).Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and token == self._resultsToken then
			frame.Visible = false
		end
	end)
end

function Search:_closeMenu()
	self:_closeResults(true)
end

function Search:_renderResults()
	local results = self._results
	local fresh = not self._open
	self:_openResults()
	if not fresh then
		self:_placeResults(true) -- the list grows or shrinks with the matches
	end

	local count = #results
	local scroll = self._scroll
	self._total.Text = count == 1 and "1 result" or (count .. " results")

	-- nothing found
	if count == 0 then
		local shown = Fuzzy.Escape(string.sub(self._query, 1, 40))
		self._empty.Text = 'No results for <font color="#' .. Theme.Get("Accent"):ToHex() .. '"><b>' .. shown .. "</b></font>"
		Animation.To(self._empty, "Smooth", { TextTransparency = 0 })
	else
		Animation.To(self._empty, "Fast", { TextTransparency = 1 })
	end

	scroll.CanvasSize = UDim2.fromOffset(0, count * (ROW_HEIGHT + ROW_GAP))

	for index = 1, math.max(count, #self._rows) do
		local row = self._rows[index]
		local result = results[index]
		if result then
			if not row then
				row = newRow(self, index)
				self._rows[index] = row
			end
			local changed = row.Result == nil or row.Result.Entry ~= result.Entry or not row.Frame.Visible
			self:_fillRow(row, result)
			row.Frame.Position = UDim2.fromOffset(4, (index - 1) * (ROW_HEIGHT + ROW_GAP))
			row.Frame.Visible = true
			if fresh and index <= 8 then
				-- the rows come in one after the other
				row.Frame.GroupTransparency = 1
				row.Frame.Position = UDim2.fromOffset(4, (index - 1) * (ROW_HEIGHT + ROW_GAP) + 10)
				local token = self._resultsToken
				task.delay((index - 1) * 0.03, function()
					if token == self._resultsToken and row.Frame.Parent then
						Animation.To(row.Frame, "Expand", { Position = UDim2.fromOffset(4, (index - 1) * (ROW_HEIGHT + ROW_GAP)) })
						Animation.To(row.Frame, "Show", { GroupTransparency = 0 })
					end
				end)
			elseif changed then
				-- a row whose match changed flashes in
				row.Frame.GroupTransparency = 0.6
				Animation.To(row.Frame, "Fast", { GroupTransparency = 0 })
			else
				row.Frame.GroupTransparency = 0
			end
			row.Index = index
			local selected = index == self._selected
			row.Glass:SetActive(selected)
			Animation.To(row.Mark, "Fast", { Size = UDim2.fromOffset(3, selected and 18 or 0) })
		elseif row then
			row.Frame.Visible = false
			row.Result = nil
		end
	end
	scroll.CanvasPosition = Vector2.zero
end

function Search:_reveal(index, animate)
	local scroll = self._scroll
	local top = (index - 1) * (ROW_HEIGHT + ROW_GAP)
	local bottom = top + ROW_HEIGHT
	local view = scroll.AbsoluteWindowSize.Y
	local position = scroll.CanvasPosition.Y
	local goal = position
	if top < position then
		goal = top
	elseif bottom > position + view then
		goal = bottom - view
	end
	if goal ~= position then
		if animate == false then
			scroll.CanvasPosition = Vector2.new(0, goal)
		else
			Animation.To(scroll, "Fast", { CanvasPosition = Vector2.new(0, goal) })
		end
	end
end

function Search:_select(index, reveal)
	local previous = self._rows[self._selected]
	if previous then
		previous.Glass:SetActive(false)
		Animation.To(previous.Mark, "Fast", { Size = UDim2.fromOffset(3, 0) })
	end
	self._selected = index
	local row = self._rows[index]
	if row then
		row.Glass:SetActive(true)
		Animation.To(row.Mark, "Fast", { Size = UDim2.fromOffset(3, 18) })
	end
	if reveal then
		self:_reveal(index, true)
	end
end

function Search:_move(step)
	local count = #self._results
	if count == 0 then
		return
	end
	if not self._open then
		self:_renderResults()
		return
	end
	local index = self._selected + step
	if index < 1 then
		index = count
	elseif index > count then
		index = 1
	end
	self:_select(index, true)
end

-- When a result is clicked, the search is cleared and you jump to the option.
function Search:_activate(index)
	local result = self._results[index]
	if not result then
		return
	end
	local entry = result.Entry
	self:Clear()
	self._box:ReleaseFocus()
	self:_go(entry)
end

-- Jumping ---------------------------------------------------------------------------------------------------------------

-- Opens whatever has to be open for the entry to be seen.
function Search:_openTo(entry)
	local window = self.Window
	if not window:IsVisible() then
		window:SetVisible(true)
	end
	local tab = entry.Tab
	if not tab or tab._destroyed then
		return nil
	end
	local opened = false
	if entry.Kind == "Tab" then
		-- tabs are shown in the core window and opening it is what the click would do
		if not tab:IsOpen() then
			tab:Open()
			opened = true
		end
	else
		if not tab:IsOpen() then
			tab:Open()
			opened = true
		end
		window:Raise(tab.Panel.Root)
		if tab.Panel.Collapsed then
			tab.Panel:SetCollapsed(false)
			opened = true
		end
		if entry.SubTab and tab:GetSelectedSubTab() ~= entry.SubTab then
			tab:SelectSubTab(entry.SubTab)
			opened = true
		end
	end
	return opened
end

-- Slides the panel up/down when the option is off screen.
function Search:_keepOnScreen(entry)
	local panel = entry.Tab.Panel
	local anchor = entry.Anchor
	if entry.Kind == "Tab" or not anchor:IsDescendantOf(self.Gui) then
		return
	end
	local screen = self.Gui.AbsoluteSize
	local top = anchor.AbsolutePosition.Y - self.Gui.AbsolutePosition.Y
	local bottom = top + anchor.AbsoluteSize.Y
	local shift = 0
	if bottom > screen.Y - 16 then
		shift = (screen.Y - 16) - bottom
	elseif top < 16 then
		shift = 16 - top
	end
	if shift ~= 0 then
		local current = panel.Root.Position
		local y = math.max(8, current.Y.Offset + shift)
		Animation.To(panel.Root, "Glide", { Position = UDim2.new(current.X.Scale, current.X.Offset, 0, y) })
	end
end

local function shown(anchor, gui)
	local node = anchor
	local fade = 1
	while node and node ~= gui do
		if node:IsA("GuiObject") and not node.Visible then
			return 0
		end
		if node:IsA("CanvasGroup") then
			fade *= 1 - node.GroupTransparency
		end
		node = node.Parent
	end
	return node == gui and fade or 0
end

-- Opens the way to the entry and lights it up.
function Search:_go(entry)
	if self._spot then
		self._spot:Stop(true)
		self._spot = nil
	end
	local opened = self:_openTo(entry)
	if opened == nil then
		return
	end
	self._spotToken += 1
	local token = self._spotToken
	local gui = self.Gui

	task.spawn(function()
		-- wait until the option can be seen
		local waited = 0
		task.wait(opened and 0.12 or 0)
		while waited < 2 and shown(entry.Anchor, gui) < 0.6 do
			waited += task.wait()
			if token ~= self._spotToken or self._destroyed then
				return
			end
		end
		if token ~= self._spotToken or self._destroyed or shown(entry.Anchor, gui) <= 0 then
			return
		end
		self:_keepOnScreen(entry)
		local clip = entry.Tab.Panel.Root
		if entry.Kind == "Tab" then
			clip = self.Window.Root
		end
		self._spot = Spotlight.Play(gui, entry.Anchor, { Clip = clip, Duration = self._highlight })
	end)

	self.Jumped:Fire({
		Name = entry._name and entry._name.Text or "",
		Kind = entry.Kind,
		Element = entry.Element,
		Tab = entry.Tab,
		SubTab = entry.SubTab,
	})
end

-- Opens the tab of an element, a Tab/SubTab and lights the option up.
function Search:Jump(target)
	local entry = self._byElement[target] or self._structure[target]
	if not entry then
		-- a tab that hasn't been searched yet
		for _, tab in ipairs(self.Window.Tabs) do
			if tab == target then
				self:_collect()
				entry = self._structure[tab]
			else
				for _, subTab in ipairs(tab.SubTabs) do
					if subTab == target then
						self:_collect()
						entry = self._structure[subTab]
					end
				end
			end
		end
	end
	if not entry then
		return false
	end
	self:_go(entry)
	return true
end

-- Public settings -------------------------------------------------------------------------------------------------------

function Search:SetPosition(position, animate)
	self._position = parsePosition(position)
	self._dragged = nil
	self._tempFloat = false
	self:_applyMount(animate ~= false)
end

function Search:GetPosition()
	return self._position.Kind
end

function Search:SetEnabled(enabled)
	self._enabled = enabled and true or false
	if not self._enabled then
		self:Clear()
		self._box:ReleaseFocus()
	end
	self:_applyMount(true)
end

function Search:IsEnabled()
	return self._enabled
end

function Search:SetPlaceholder(text)
	self._placeholder = tostring(text or "")
	self._box.PlaceholderText = self._placeholder
end

function Search:SetWidth(width)
	self._width = math.max(160, tonumber(width) or FLOAT_WIDTH)
	if self._mount == "float" then
		self:_layoutFloat(true)
	end
end

function Search:SetMaxResults(count)
	self._max = math.max(1, math.floor(tonumber(count) or DEFAULT_MAX))
end

function Search:SetDraggable(enabled)
	self._draggable = enabled and true or false
	self._drag:SetEnabled(self._draggable and self._mount == "float")
end

function Search:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._spotToken += 1
	if self._spot then
		self._spot:Destroy()
		self._spot = nil
	end
	if self._spin then
		self._spin:Disconnect()
		self._spin = nil
	end
	Overlay.Clear(self)
	for _, row in ipairs(self._rows) do
		row.Janitor:Cleanup()
	end
	table.clear(self._rows)
	table.clear(self._entries)
	self.Jumped:Destroy()
	self.Changed:Destroy()
	self._janitor:Cleanup()
end

return Search
