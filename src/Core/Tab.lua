-- Tab: links a core-window row (TabButton) to its floating panel (TabPanel) and exposes the
-- public API developers use to open/close it and to fill it with elements.
local import = ...
local Signal = import("Systems/Signal")
local TabButton = import("Core/TabButton")
local TabPanel = import("Core/TabPanel")
local SubTab = import("Core/SubTab")
local Label = import("Elements/Label")
local Divider = import("Elements/Divider")
local Button = import("Elements/Button")
local Toggle = import("Elements/Toggle")
local Input = import("Elements/Input")

local Tab = {}
Tab.__index = Tab

-- config: Name (required), Icon (any icon source, see Assets/Icons; optional),
--         IconTint (default true: the icon takes the text/accent color), Open (open immediately)
function Tab.new(window, config, order)
	local self = setmetatable({}, Tab)

	self.Window = window
	self.Name = config.Name
	self.Icon = config.Icon
	self.IconTint = config.IconTint ~= false
	self.Order = order -- creation order, used later to sort panels automatically
	self.Opened = Signal.new()
	self.Closed = Signal.new()
	self.SubTabs = {}
	self.SubTabChanged = Signal.new()
	self._subTab = nil
	self._open = false
	self._destroyed = false

	self.Button = TabButton.new(self, window:GetList())
	self.Panel = TabPanel.new(self, window)

	self.Button.Clicked:Connect(function()
		self:Toggle()
	end)

	if config.Open then
		self:Open()
	end

	return self
end

-- The Frame elements (buttons, toggles, sliders...) should be parented to.
function Tab:GetContainer()
	return self.Panel.Content
end

-- Adds a Label to a tab's container.
-- config: Text (default nil), Wrap (default true), Size (default 14), Visible (default true).
function Tab:AddLabel(text, wrap, size, visible)
	return Label.new(self:GetContainer(), text, wrap, size, visible)
end

-- Adds a Divider to a tab's container.
-- config: Text (default nil), Margin (default 0), MarginTop and MarginBottom (default Margin).
function Tab:AddDivider(text, margin, marginTop, marginBottom)
	return Divider.new(self:GetContainer(), text, margin, marginTop, marginBottom)
end

-- Adds a Button. config: Text, Func, Icon, Safety, Tooltip, DisabledTooltip, Dangerous, Disabled, Visible.
function Tab:AddButton(config)
	return Button.new(self:GetContainer(), config)
end

-- Adds a Toggle. config: Name, Default, Tooltip, DisabledTooltip, Checkbox, Callback, Dangerous, Disabled, Visible.
function Tab:AddToggle(config)
	return Toggle.new(self:GetContainer(), config)
end

-- Adds an Input. config: Name, Default, InputMode, ClearOnFocus, Placeholder, AllowEmpty, MaxLength, Tooltip, DisabledTooltip,
-- Callback, CallbackOnEnter, Disabled, Visible, and for InputMode = "Numeric" also Minimum, Maximum and Stepper.
function Tab:AddInput(config)
	return Input.new(self:GetContainer(), config)
end

function Tab:IsOpen()
	return self._open
end

function Tab:Open()
	if self._open or self._destroyed then
		return
	end
	self._open = true

	if not self.Panel.Placed then
		self.Window:PlaceTab(self)
	end
	self.Window:Raise(self.Panel.Root)

	self.Panel:Show()
	self.Button:SetOpen(true)
	self.Opened:Fire()
end

function Tab:Close()
	if not self._open or self._destroyed then
		return
	end
	self._open = false

	self.Panel:Hide()
	self.Button:SetOpen(false)
	self.Closed:Fire()
end

function Tab:Toggle()
	if self._open then
		self:Close()
	else
		self:Open()
	end
end

-- Animates the panel (and tab row) width.
function Tab:SetWidth(width, animate)
	self.Panel:SetWidth(width, animate)
end

-- Animates between tinted and untinted icons.
function Tab:SetIconTint(tint)
	self.IconTint = tint and true or false
	self.Button.Icon:SetTint(self.IconTint)
	self.Panel.Icon:SetTint(self.IconTint)
end

function Tab:SetName(name)
	self.Name = name
	self.Button:SetName(name)
	self.Panel:SetName(name)
end

function Tab:SetIcon(icon, tint)
	self.Icon = icon
	if tint ~= nil then
		self.IconTint = tint
	end
	self.Button:SetIcon(icon, tint)
	self.Panel:SetIcon(icon, tint)
end

-- Sub-tabs ---------------------------------------------------------------------------------
-- A strip under the panel header switches between pages. Elements added to Tab:GetContainer()
-- stay visible on every page (they sit between the strip and the page); put page-specific
-- elements in SubTab:GetContainer().

-- config: Name (required), Icon, IconTint, Select (select it immediately; the first one always is)
function Tab:AddSubTab(config)
	assert(type(config) == "table" and type(config.Name) == "string", "Lucent: AddSubTab expects { Name = string, Icon = ... }")
	local subTab = SubTab.new(self, config, #self.SubTabs + 1)
	table.insert(self.SubTabs, subTab)
	self.Panel:SetStripVisible(true)

	if not self._subTab or config.Select then
		self:SelectSubTab(subTab)
	end
	return subTab
end

function Tab:GetSubTabs()
	return self.SubTabs
end

function Tab:GetSubTab(name)
	for _, subTab in ipairs(self.SubTabs) do
		if subTab.Name == name then
			return subTab
		end
	end
	return nil
end

function Tab:GetSelectedSubTab()
	return self._subTab
end

-- Accepts a SubTab or its name.
function Tab:SelectSubTab(target)
	if type(target) == "string" then
		target = self:GetSubTab(target)
	end
	if not target or target.Tab ~= self or target == self._subTab then
		return
	end

	local previous = self._subTab
	self._subTab = target
	for _, subTab in ipairs(self.SubTabs) do
		subTab:_setSelected(subTab == target, previous ~= nil)
	end
	target.Selected:Fire()
	self.SubTabChanged:Fire(target)
end

function Tab:RemoveSubTab(target)
	if type(target) == "string" then
		target = self:GetSubTab(target)
	end
	local index = target and table.find(self.SubTabs, target)
	if not index then
		return
	end

	table.remove(self.SubTabs, index)
	local wasSelected = self._subTab == target
	target:Destroy()

	if wasSelected then
		self._subTab = nil
		local neighbour = self.SubTabs[math.min(index, #self.SubTabs)]
		if neighbour then
			self:SelectSubTab(neighbour)
		end
	end
	if #self.SubTabs == 0 then
		self.Panel:SetStripVisible(false)
	end
end

function Tab:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._open = false
	for _, subTab in ipairs(table.clone(self.SubTabs)) do
		subTab:Destroy()
	end
	table.clear(self.SubTabs)
	self.SubTabChanged:Destroy()
	self.Button:Destroy()
	self.Panel:Destroy()
	self.Opened:Destroy()
	self.Closed:Destroy()
end

return Tab
