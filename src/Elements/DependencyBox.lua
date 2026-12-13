-- DependencyBox: an invisible container that shows or hides the elements inside it depending on the state of other elements.
--
-- The box has no look of its own. When its conditions are met, its elements fade in and the space they take grows; when they
-- are not, they fade out and the space shrinks. Elements inside keep working while hidden. (An element you
-- hid yourself with SetVisible(false) stays hidden when the box shows its content.)
--
-- Where boxes come from: tab:AddDependencyBox(), subTab:AddDependencyBox(), box:AddDependencyBox(), or DependencyBox.new().
-- Every element config of a tab/sub-tab or box also accepts DependsOn = <dependency or list of dependencies> (and Require),
-- which wraps just that element in a box of its own.
--
-- Config:
--	Dependencies   the conditions, see below. Without any, the box is always shown.
--	Require        "All" (default): every condition must be met | "Any": one is enough
--
-- A dependency is { element, condition }, or { Element = element, Condition = condition }, plus these fields:
--	Match          how the condition is compared (Dropdown: "Any" / "All" / "Exact", Input: "Exact" / "IgnoreCase" / "Contains" /
--	               "Pattern")
--	Invert         true: the dependency holds when the condition doesn't
-- The condition may always be a function(value, element) that returns a boolean. Otherwise it depends on the element:
--	Toggle         true / false (default true): the toggle is on / off
--	Dropdown       a value or a list of values. Single-select: one of them is selected ("Any"). Multi: all of them are selected
--	               ("All"); Match = "Any" asks for one, "Exact" for exactly those. false: nothing is selected
--	Input          a string or a list of strings: the text equals one of them (see Match)
--	Slider         a number, { Min = 10, Max = 50 } or a list of numbers
--	KeyPicker      "Hold" (a mode), "F" (a key), true / false (active), a list of modes and keys (any of them), or a table
--	               { Key = "F" or { "F", "G" }, Mode = "Hold" or { "Hold", "Toggle" }, State = true }
-- Buttons, Dividers and Labels have no state and cannot be dependencies.
--
-- Methods: SetupDependencies(), AddDependency(), ClearDependencies(), SetRequire(), Refresh(), IsRevealed(), OnRevealed(), GetContainer(), Destroy() - and the Add methods of a tab.
-- box.Revealed is whether the conditions are currently met, box.Visible is whether the content is shown. The conditions are checked 20/sec, so changes made with
-- { Callback = false } are recognized too.
local import = ...
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Builder = import("Core/Builder")
local KeyPicker = import("Systems/Lazy")(import, "Elements/KeyPicker")

local RunService = Services.RunService

local DependencyBox = {}
DependencyBox.__index = DependencyBox
Builder.Mixin(DependencyBox, function(self)
	return self.Content
end)

local POLL = 0.05
local SPACING = 4 -- between the elements of a box, like a page

-- The boxes that are active are checked together by one connection that exists only while a box exists.
local boxes = {}
local polling = nil
local function startPolling()
	if polling then
		return
	end
	local elapsed = 0
	polling = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < POLL then
			return
		end
		elapsed = 0
		for _, box in ipairs(table.clone(boxes)) do
			box:_poll()
		end
	end)
end

local function stopPolling()
	if polling and #boxes == 0 then
		polling:Disconnect()
		polling = nil
	end
end

-- Conditions -------------------------------------------------------------------------------------------------------------

local MODE_NAMES = { Toggle = true, Hold = true, Always = true, Press = true }

local function kindOf(source)
	return type(source) == "table" and source._dependencyKind or nil
end

-- A value or a list of values (or a { value = true } set) -> a list.
local function toList(value)
	if type(value) ~= "table" then
		return { value }
	end
	if #value > 0 then
		return value
	end
	local list = {}
	for key, on in pairs(value) do
		if on then
			table.insert(list, key)
		end
	end
	return list
end

-- Each builder returns test(source) -> boolean for the condition.
local builders = {}

function builders.Toggle(condition)
	if condition == nil then
		condition = true
	end
	return function(source)
		return source.Value == (condition == true)
	end
end

function builders.Slider(condition)
	if type(condition) == "number" then
		return function(source)
			return math.abs(source.Value - condition) < 1e-6
		end
	end
	if type(condition) ~= "table" then
		error("Lucent: a Slider dependency takes a number, { Min = a, Max = b } or a list of numbers", 0)
	end
	if condition.Min ~= nil or condition.Max ~= nil then
		return function(source)
			local value = source.Value
			return (condition.Min == nil or value >= condition.Min) and (condition.Max == nil or value <= condition.Max)
		end
	end
	return function(source)
		for _, number in ipairs(condition) do
			if type(number) == "number" and math.abs(source.Value - number) < 1e-6 then
				return true
			end
		end
		return false
	end
end

function builders.Input(condition, entry)
	local wanted = {}
	for _, item in ipairs(toList(condition)) do
		table.insert(wanted, tostring(item))
	end
	local match = entry.Match or "Exact"
	return function(source)
		local text = tostring(source.Value == nil and "" or source.Value)
		for _, item in ipairs(wanted) do
			if match == "IgnoreCase" then
				if text:lower() == item:lower() then
					return true
				end
			elseif match == "Contains" then
				if text:find(item, 1, true) then
					return true
				end
			elseif match == "Pattern" then
				local ok, found = pcall(string.find, text, item)
				if ok and found then
					return true
				end
			elseif text == item then
				return true
			end
		end
		return false
	end
end

function builders.Dropdown(condition, entry)
	return function(source)
		local selected = source._selected or {}
		if condition == false then
			return next(selected) == nil
		end
		local ids, count = {}, 0
		for _, item in ipairs(toList(condition)) do
			local id = source:_resolveId(item)
			if id ~= nil and not ids[id] then
				ids[id] = true
				count += 1
			end
		end
		if count == 0 then
			return false
		end
		local match = entry.Match or (source.Multi and "All" or "Any")
		if match == "Exact" then
			for id in pairs(ids) do
				if not selected[id] then
					return false
				end
			end
			for id in pairs(selected) do
				if not ids[id] then
					return false
				end
			end
			return true
		elseif match == "All" then
			for id in pairs(ids) do
				if not selected[id] then
					return false
				end
			end
			return true
		end
		for id in pairs(ids) do
			if selected[id] then
				return true
			end
		end
		return false
	end
end

local function anyKey(source, keys)
	for _, key in ipairs(toList(keys)) do
		local parsed = KeyPicker.ParseKey(key)
		if parsed ~= nil and parsed == source.Value then
			return true
		end
	end
	return false
end

local function anyMode(source, modes)
	for _, mode in ipairs(toList(modes)) do
		if mode == source.Mode then
			return true
		end
	end
	return false
end

function builders.KeyPicker(condition)
	if type(condition) == "boolean" then
		condition = { State = condition }
	elseif type(condition) == "string" then
		condition = { condition }
	end
	if type(condition) ~= "table" then
		error("Lucent: a KeyPicker dependency takes a mode, a key, true / false, a list or { Key, Mode, State }", 0)
	end
	if condition.Key == nil and condition.Mode == nil and condition.State == nil then
		-- a list of modes and keys: any of them
		return function(source)
			for _, item in ipairs(condition) do
				if (MODE_NAMES[item] and source.Mode == item) or (not MODE_NAMES[item] and anyKey(source, item)) then
					return true
				end
			end
			return false
		end
	end
	return function(source)
		if condition.Key ~= nil and not anyKey(source, condition.Key) then
			return false
		end
		if condition.Mode ~= nil and not anyMode(source, condition.Mode) then
			return false
		end
		if condition.State ~= nil and source:GetState() ~= (condition.State == true) then
			return false
		end
		return true
	end
end

-- Turns { element, condition } (or named) into a dependency.
local function normalize(raw, index)
	if type(raw) ~= "table" then
		error(("Lucent: dependency #%d must be { element, condition }"):format(index), 0)
	end
	local source, condition = raw[1], raw[2]
	if raw.Element ~= nil or raw.Source ~= nil then
		source = raw.Element ~= nil and raw.Element or raw.Source
		condition = raw.Condition
	end
	local kind = kindOf(source)
	if not kind then
		error(
			("Lucent: dependency #%d is not an element with a state. Toggle, Dropdown, Input, KeyPicker and Slider can be dependencies; Buttons, Dividers and Labels have no state."):format(index),
			0
		)
	end
	local entry = { Source = source, Kind = kind, Match = raw.Match, Invert = raw.Invert == true or raw.Not == true }
	if type(condition) == "function" then
		entry.Test = function(element)
			return condition(element.Value, element) == true
		end
	else
		entry.Test = builders[kind](condition, entry)
	end
	return entry
end

-- DependsOn / Dependencies can be one dependency, a list of them, or either with a Require field.
local function normalizeList(raw)
	if raw == nil then
		return {}, nil
	end
	if type(raw) ~= "table" then
		error("Lucent: dependencies must be a table such as { { toggle, true }, { dropdown, \"Hard\" } }", 0)
	end
	local list = {}
	if raw.Element ~= nil or raw.Source ~= nil or kindOf(raw[1]) or (type(raw[1]) == "table" and raw[1].Root ~= nil and raw[1].Changed == nil and raw[1][1] == nil) then
		list = { raw } -- a single dependency
	else
		for _, entry in ipairs(raw) do
			table.insert(list, entry)
		end
	end
	local result = {}
	for index, entry in ipairs(list) do
		table.insert(result, normalize(entry, index))
	end
	return result, raw.Require
end

-- Construction -----------------------------------------------------------------------------------------------------------

-- config: Dependencies, Require, and Own.
function DependencyBox.new(parent, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a DependencyBox takes a configuration table, e.g. { Dependencies = { { toggle, true } } }")
	assert(typeof(parent) == "Instance", "Lucent: DependencyBox.new expects the Instance to parent the box to")

	local self = setmetatable({}, DependencyBox)
	self.Require = config.Require == "Any" and "Any" or "All"
	self.Revealed = true -- whether the conditions are met
	self.Visible = true -- whether the box is shown: the conditions hold and no box around it is hidden
	self.RevealedChanged = Signal.new()
	self._deps = {}
	self._items = {} -- the elements and boxes it contains
	self._hid = {} -- the ones this box hid (so only those are shown again)
	self._parentHidden = false
	self._janitor = Janitor.new()
	self._destroyed = false
	self._token = 0
	self._building = true

	-- Not CanvasGroup: Elements are CanvasGroups themselves and nesting them one level deeper renders their glass solid white.
	local root = Instance.new("Frame")
	root.Name = "DependencyBox"
	root.Size = UDim2.new(1, 0, 0, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = parent
	self.Root = root
	self.Content = root

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, SPACING)
	layout.Parent = root

	if config.Own then
		-- the box made for DependsOn goes away with its element
		self._janitor:Add(root.ChildRemoved:Connect(function()
			task.defer(function()
				if self._destroyed then
					return
				end
				for _, child in ipairs(root:GetChildren()) do
					if child:IsA("GuiObject") then
						return
					end
				end
				self:Destroy()
			end)
		end))
	end

	self._janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	table.insert(boxes, self)
	startPolling()

	self:SetupDependencies(config.Dependencies, config.Require)
	self.Revealed = self:_evaluate()
	self.Visible = self.Revealed
	self._building = false
	if not self.Visible then
		root.Visible = false
	end
	return self
end

-- Evaluation -------------------------------------------------------------------------------------------------------------

local function holds(entry)
	local source = entry.Source
	if source._destroyed then
		return false
	end
	local ok, result = pcall(entry.Test, source)
	if not ok then
		warn("[Lucent] DependencyBox condition error: " .. tostring(result))
		return false
	end
	return (result == true) ~= entry.Invert
end

function DependencyBox:_evaluate()
	local deps = self._deps
	if #deps == 0 then
		return true
	end
	if self.Require == "Any" then
		for _, entry in ipairs(deps) do
			if holds(entry) then
				return true
			end
		end
		return false
	end
	for _, entry in ipairs(deps) do
		if not holds(entry) then
			return false
		end
	end
	return true
end

function DependencyBox:_poll()
	if self._destroyed then
		return
	end
	local revealed = self:_evaluate()
	if revealed ~= self.Revealed then
		self:_apply(revealed, true)
	end
end

-- Shows or hides the elements inside, each with its own fade and collapse.
local function itemVisible(item)
	if item.Visible ~= nil then
		return item.Visible ~= false
	end
	return item.Root.Visible
end

local function setItemVisible(item, visible, animate)
	if type(item.SetVisible) == "function" then
		item:SetVisible(visible, animate)
	elseif item.Root then
		item.Root.Visible = visible -- a Divider has no fade
	end
end

function DependencyBox:_pose(animate)
	local visible = self.Revealed and not self._parentHidden
	if visible == self.Visible then
		return
	end
	self.Visible = visible
	self._token += 1
	local token = self._token
	local root = self.Root

	if visible then
		root.Visible = true
	end
	for _, item in ipairs(table.clone(self._items)) do
		if item._destroyed then
			self._hid[item] = nil
		elseif visible then
			if self._hid[item] then
				self._hid[item] = nil
				setItemVisible(item, true, animate)
			end
		elseif itemVisible(item) then
			self._hid[item] = true
			setItemVisible(item, false, animate)
		end
	end
	if not visible then
		if animate then
			self._janitor:Delay(0.25, function()
				if token == self._token and not self._destroyed then
					root.Visible = false
				end
			end)
		else
			root.Visible = false
		end
	end
end

-- Called by the Builder with every element made in the box.
function DependencyBox:_track(item)
	if type(item) ~= "table" then
		return
	end
	if item.SetVisible == nil and item.Host and item.Host.SetVisible then
		item = item.Host -- if a KeyPicker is on its own row, the row is what is hidden
	end
	table.insert(self._items, item)
	if not self.Visible then
		self._hid[item] = true
		setItemVisible(item, false, false)
	end
end

-- Used by a box around this one: shows it again only when its own conditions are met.
function DependencyBox:SetVisible(visible, animate)
	if self._destroyed then
		return
	end
	self._parentHidden = not visible
	self:_pose(animate ~= false)
end

function DependencyBox:_apply(revealed, animate)
	self.Revealed = revealed
	self:_pose(animate)
	if animate then
		self.RevealedChanged:Fire(revealed)
	end
end

-- Methods ----------------------------------------------------------------------------------------------------------------

-- Updates the conditions. dependencies: { { element, condition }, ... } or one { element, condition }.
function DependencyBox:SetupDependencies(dependencies, require)
	if self._destroyed then
		return
	end
	local list, listRequire = normalizeList(dependencies)
	self._deps = list
	local want = require or listRequire
	if want ~= nil then
		self.Require = want == "Any" and "Any" or "All"
	end
	if self.Content.Parent then
		self:Refresh()
	end
end

-- Adds one condition: box:AddDependency(toggle, true) & box:AddDependency(dropdown, "Hard", { Invert = true }).
function DependencyBox:AddDependency(element, condition, options)
	if self._destroyed then
		return
	end
	local raw = { element, condition }
	if type(options) == "table" then
		raw.Match, raw.Invert = options.Match, options.Invert
	end
	table.insert(self._deps, normalize(raw, #self._deps + 1))
	self:Refresh()
end

function DependencyBox:ClearDependencies()
	self._deps = {}
	self:Refresh()
end

-- "All": every condition must be met. "Any": one is enough.
function DependencyBox:SetRequire(require)
	self.Require = require == "Any" and "Any" or "All"
	self:Refresh()
end

-- Checks the conditions right now instead of at the next poll.
function DependencyBox:Refresh()
	if self._destroyed or self._building then
		return
	end
	local revealed = self:_evaluate()
	if revealed ~= self.Revealed then
		self:_apply(revealed, true)
	end
end

function DependencyBox:IsRevealed()
	return self.Revealed and not self._parentHidden
end

-- Calls callback(revealed) whenever the content is shown or hidden. Returns a connection.
function DependencyBox:OnRevealed(callback)
	assert(type(callback) == "function", "Lucent: DependencyBox:OnRevealed expects a function")
	return self.RevealedChanged:Connect(function(revealed)
		local ok, err = pcall(callback, revealed)
		if not ok then
			warn("[Lucent] DependencyBox callback error: " .. tostring(err))
		end
	end)
end

function DependencyBox:GetContainer()
	return self.Content
end

function DependencyBox:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._token += 1
	local index = table.find(boxes, self)
	if index then
		table.remove(boxes, index)
	end
	stopPolling()
	self._janitor:Cleanup()
	self.RevealedChanged:Destroy()
end

-- Destroys the box and every element in it.
function DependencyBox:Destroy()
	if self._destroyed then
		return
	end
	local root = self.Root
	self:_release()
	root:Destroy()
end

return DependencyBox
