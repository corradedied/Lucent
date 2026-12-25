-- Settings: a gear button on an element that opens a floating box with more elements.
--
--   local Toggle = Tab:AddToggle({ Name = "Aimbot", Default = false })
--   local Settings = Toggle:AddSettings({ Width = 220 })
--   Settings:AddSlider({ Name = "FOV", Default = 90, Min = 10, Max = 360 })
--
-- Settings are supported on Toggles (and Checkboxes), Labels, Buttons and SubButtons, Inputs and Dropdowns. An element can
-- have only one Settings. The gear sits in the same holder as the element's KeyPickers and Colorpickers (to their right).
--
-- Config:
--	Width    fixed width of the box in layout pixels                    default nil: the width of the element's row
--
-- Methods: Open(), Close(), Toggle(), IsOpen(), SetWidth(width), Destroy() - and the Add methods of a tab.
-- Signals: Opened, Closed. Open does nothing while the element is disabled; the box closes when the element is disabled, hidden, or destroyed.
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Overlay = import("Systems/Overlay")
local Tooltip = import("Systems/Tooltip")
local Builder = import("Core/Builder")
local Icons = import("Assets/Icons")
local KeyPicker = import("Systems/Lazy")(import, "Elements/KeyPicker")

local RunService = Services.RunService
local UserInputService = Services.UserInputService

local Settings = {}
Settings.__index = Settings
Builder.Mixin(Settings, function(self)
	return self.Content
end)

local GEAR_ICON = "lucent:settings" -- the Lucide icon (Icons.Builtin)
local SETTINGS_Z = 2147481000 -- over every panel and dialog; below dropdown lists (2147482000), which can open inside the box
local GEAR_SIZE = 20
local ICON_SIZE = 16
local GEAR_ORDER = 1000000000 -- the gear is the right-most thing in the holder
local BLEED = 3 -- the box's group is this much larger on every side so the glass rim is not clipped
local PAD = 8 -- inside the box
local ELEMENT_PAD = 2 -- room for the rims of the glass elements
local GAP = 6 -- between the gear and the box
local MARGIN = 6 -- to the edge of the screen
local MIN_WIDTH = 140
local FALLBACK_WIDTH = 220
local OPEN_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLIDE_IN = -8
local SLIDE_OUT = -6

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

-- Only one box is open at a time.
local openBox = nil

local function parseWidth(width)
	if width == nil then
		return nil
	end
	if type(width) ~= "number" or width ~= width or width <= 0 then
		warn("Lucent: Settings Width must be a positive number (or nil for the width of the row); the default was used")
		return nil
	end
	return math.floor(width)
end

-- Construction ----------------------------------------------------------------------------------------------------------

-- host: a Toggle, Label, Button, SubButton, Input or Dropdown (anything with a _keyHost method).
function Settings.new(host, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: Settings takes a configuration table, e.g. { Width = 220 }")
	assert(
		type(host) == "table" and type(host._keyHost) == "function",
		"Lucent: Settings can be added to Toggles, Checkboxes, Labels, Buttons, SubButtons, Inputs and Dropdowns"
	)
	assert(not host._destroyed, "Lucent: cannot add Settings to a destroyed element")
	if host._settings and not host._settings._destroyed then
		warn("Lucent: an element can only have one Settings; returning the existing one")
		return host._settings
	end

	local self = setmetatable({}, Settings)
	local info = host:_keyHost()
	self.Host = host
	self.Width = parseWidth(config.Width)
	self.Opened = Signal.new()
	self.Closed = Signal.new()
	self._janitor = Janitor.new()
	self._openJanitor = Janitor.new()
	self._destroyed = false
	self._isOpen = false
	self._hover = false
	self._slide = SLIDE_OUT
	self._closeToken = 0
	self._info = info

	-- the gear, in the holder the element's KeyPickers and Colorpickers share
	local holder = KeyPicker.HolderFor(host, info)
	local gear = Instance.new("CanvasGroup")
	gear.Name = "Settings"
	gear.Size = UDim2.fromOffset(GEAR_SIZE, GEAR_SIZE)
	gear.BackgroundTransparency = 1
	gear.BorderSizePixel = 0
	gear.LayoutOrder = GEAR_ORDER
	gear.ZIndex = 9
	gear.Active = true
	gear.Parent = holder
	self.Instance = gear
	self._gear = gear
	self._janitor:Add(gear)

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Theme.Get("Highlight")
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 10
	backdrop.Parent = gear
	local backdropCorner = Instance.new("UICorner")
	backdropCorner.CornerRadius = UDim.new(0, 6)
	backdropCorner.Parent = backdrop
	self._backdrop = backdrop

	-- it's own button: only a button sinks the press, so a Button this gear sits on doesn't click too
	local hit = Instance.new("TextButton")
	hit.Name = "Hit"
	hit.Size = UDim2.fromScale(1, 1)
	hit.BackgroundTransparency = 1
	hit.BorderSizePixel = 0
	hit.AutoButtonColor = false
	hit.Text = ""
	hit.ZIndex = 12
	hit.Parent = gear

	self._icon = self._janitor:Add(Icons.new(gear, {
		Icon = GEAR_ICON,
		Name = "Settings",
		Size = ICON_SIZE,
		Color = Theme.Get("TextMuted"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Fallback = "dot",
	}))
	self._icon.Root.ZIndex = 11

	-- The holder stays as long as something is in it
	host._keyPickers = host._keyPickers or {}
	table.insert(host._keyPickers, self)
	host._settings = self
	if host._keyReserve then
		task.defer(host._keyReserve)
	end

	local janitor = self._janitor
	janitor:Add(info.Parent.Destroying:Connect(function()
		self:Destroy(true)
	end))
	-- dims with the element when it's disabled
	if info.Dim then
		local function dim()
			if not self._destroyed then
				gear.GroupTransparency = info.Dim.GroupTransparency
			end
		end
		janitor:Add(info.Dim:GetPropertyChangedSignal("GroupTransparency"):Connect(dim))
		dim()
	end
	janitor:Add(hit.MouseEnter:Connect(function()
		self._hover = true
		self:_paint()
	end))
	janitor:Add(hit.MouseLeave:Connect(function()
		self._hover = false
		self:_paint()
	end))
	janitor:Add(hit.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if Overlay.IsOpen() then
				return -- a list is open (or this click closed it): leave it to the list
			end
			self:Toggle()
		end
	end))
	janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Accent" or key == "Text" or key == "TextMuted" or key == "Highlight" or key == "Surface" then
			self:_paint(true)
			if self._backing then
				self._backing.BackgroundColor3 = Theme.Get("Surface")
			end
		end
	end))

	self:_buildBox()
	self:_paint(true)
	return self
end

-- The box is built right away so elements can be added before it's ever opened. It's parented to the screen when it opens.
function Settings:_buildBox()
	local menu = Instance.new("CanvasGroup")
	menu.Name = "SettingsMenu"
	menu.BackgroundTransparency = 1
	menu.BorderSizePixel = 0
	menu.GroupTransparency = 1
	menu.Visible = false
	menu.Active = false
	menu.ZIndex = SETTINGS_Z
	menu.Size = UDim2.fromOffset(FALLBACK_WIDTH + BLEED * 2, 100) -- the height is based on the content (see _place)
	self._janitor:Add(menu)
	self._menu = menu

	local menuPadding = Instance.new("UIPadding")
	menuPadding.PaddingLeft, menuPadding.PaddingRight = UDim.new(0, BLEED), UDim.new(0, BLEED)
	menuPadding.PaddingTop, menuPadding.PaddingBottom = UDim.new(0, BLEED), UDim.new(0, BLEED)
	menuPadding.Parent = menu

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.Size = UDim2.fromScale(1, 1)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Active = true
	inner.Parent = menu
	self._inner = inner

	-- a solid-ish backing so the box stays readable over the game, with the glass on top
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
	Depth.Apply(body, "Surface")

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ZIndex = 3
	content.Parent = inner
	self.Content = content

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4) -- glass rows need some space between their rims
	layout.Parent = content
	self._layout = layout

	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, PAD), UDim.new(0, PAD)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, PAD + ELEMENT_PAD), UDim.new(0, PAD + ELEMENT_PAD)
	padding.Parent = content

	-- clicks outside the box are taken here and close it
	local blocker = Instance.new("TextButton")
	blocker.Name = "SettingsBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.BorderSizePixel = 0
	blocker.AutoButtonColor = false
	blocker.Text = ""
	blocker.Active = true
	blocker.Visible = false
	blocker.ZIndex = SETTINGS_Z - 1
	self._janitor:Add(blocker)
	self._blocker = blocker
	self._janitor:Add(blocker.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
			if self:_outsidePress(input) then
				self:Close()
			end
		end
	end))

	-- when it's already in a screen, the elements in it lay out immediately
	local gui = self._gear:FindFirstAncestorWhichIsA("ScreenGui")
	if gui then
		menu.Parent = gui
	end
end

function Settings:_paint(instant)
	if self._destroyed then
		return
	end
	local color = (self._isOpen and Theme.Get("Accent")) or (self._hover and Theme.Get("Text")) or Theme.Get("TextMuted")
	self._icon:SetColor(color, instant and "Instant" or "Fast")
	local transparency = self._isOpen and 0.82 or (self._hover and 0.9 or 1)
	if instant then
		Animation.Snap(self._backdrop, { BackgroundTransparency = transparency, BackgroundColor3 = Theme.Get("Highlight") })
	else
		Animation.To(self._backdrop, "Fast", { BackgroundTransparency = transparency })
	end
end

-- Placement -------------------------------------------------------------------------------------------------------------

-- The width of the element's row, which the box takes unless a Width is set.
function Settings:_rowObject()
	local host = self.Host
	return (host._row and host._row.Root) or host.Root or self._info.Parent
end

function Settings:_width(view)
	local width = self.Width
	if not width then
		local row = self:_rowObject()
		width = row and row.AbsoluteSize.X or 0
		if width < MIN_WIDTH then
			width = width < 1 and FALLBACK_WIDTH or MIN_WIDTH
		end
	end
	return math.max(60, math.min(width, view.X - MARGIN * 2))
end

function Settings:_place()
	local menu, gui = self._menu, self._gui
	if not (menu and gui and menu.Parent == gui) then
		return
	end
	local view = gui.AbsoluteSize
	local width = self:_width(view)
	-- the box is as tall as its elements (automatic sizing would loop with the scale-sized backing)
	local height = self._layout.AbsoluteContentSize.Y + PAD * 2
	local size = UDim2.fromOffset(width + BLEED * 2, height + BLEED * 2)
	if menu.Size ~= size then
		menu.Size = size
	end
	local origin = gui.AbsolutePosition
	local gear = self._gear
	local row = self:_rowObject()
	local rowPosition = row.AbsolutePosition - origin
	local rowRight = rowPosition.X + row.AbsoluteSize.X
	-- the right edges line up: the gear sits at the right of the row
	local x = math.max(MARGIN, math.min(rowRight - width, view.X - MARGIN - width))
	local gearPosition = gear.AbsolutePosition - origin
	local y = gearPosition.Y + gear.AbsoluteSize.Y + GAP
	if y + height > view.Y - MARGIN and gearPosition.Y - GAP - height >= MARGIN then
		y = gearPosition.Y - GAP - height
	end
	y = math.max(MARGIN, math.min(y, view.Y - MARGIN - height))
	local target = UDim2.fromOffset(x - BLEED, y + self._slide - BLEED)
	if menu.Position ~= target then
		menu.Position = target
	end
end

-- The pointer in the same space as AbsolutePosition.
function Settings:_mouse()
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

-- True for a press that landed outside the box. The blocker sees every click including the ones inside the box.
function Settings:_outsidePress(input)
	if os.clock() - (self._openedAt or 0) < 0.15 then
		return false
	end
	local inner = self._inner
	local function inside(point)
		local position, size = inner.AbsolutePosition, inner.AbsoluteSize
		return point.X >= position.X - 2
			and point.X <= position.X + size.X + 2
			and point.Y >= position.Y - 2
			and point.Y <= position.Y + size.Y + 2
	end
	return not (inside(Vector2.new(input.Position.X, input.Position.Y)) or inside(self:_mouse()))
end

function Settings:_animateSlide(to, duration)
	self._slideId = (self._slideId or 0) + 1
	local id = self._slideId
	local from = self._slide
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

-- Open and close --------------------------------------------------------------------------------------------------------

function Settings:IsOpen()
	return self._isOpen
end

function Settings:Open()
	local host = self.Host
	if self._destroyed or self._isOpen or host.Disabled or host._destroyed then
		return
	end
	local gui = self._gear:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui or not isShown(self._gear) then
		return
	end
	if openBox and openBox ~= self then
		openBox:Close()
	end
	openBox = self
	self._gui = gui
	self._isOpen = true
	self._openedAt = os.clock()
	self._closeToken += 1

	local menu = self._menu
	self._blocker.Parent = gui
	self._blocker.Visible = true
	menu.Parent = gui
	menu.Visible = true
	self._slide = SLIDE_IN
	self:_place()
	Animation.To(menu, OPEN_INFO, { GroupTransparency = 0 })
	self:_animateSlide(0, 0.22)
	Tooltip.Hide()
	Animation.To(self._icon.Root, "Smooth", { Rotation = 90 })
	self:_paint()

	local janitor = self._openJanitor
	janitor:Add(RunService.Heartbeat:Connect(function()
		self:_step()
	end))
	janitor:Add(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape and not Overlay.IsOpen() then
			self:Close()
		end
	end))
	self.Opened:Fire()
end

function Settings:_step()
	local host = self.Host
	if host._destroyed or host.Disabled or not isShown(self._info.Parent) or clippedOut(self._gear) then
		self:Close()
		return
	end
	self:_place()
end

function Settings:Close()
	if self._destroyed or not self._isOpen then
		return
	end
	self._isOpen = false
	if openBox == self then
		openBox = nil
	end
	self._openJanitor:Cleanup()
	self._blocker.Visible = false
	self._closeToken += 1
	local token = self._closeToken
	local menu = self._menu
	Animation.To(menu, CLOSE_INFO, { GroupTransparency = 1 }).Completed:Once(function()
		if token == self._closeToken and not self._isOpen and menu.Parent then
			menu.Visible = false
		end
	end)
	self:_animateSlide(SLIDE_OUT, 0.2)
	Animation.To(self._icon.Root, "Smooth", { Rotation = 0 })
	self:_paint()
	self.Closed:Fire()
end

-- Overlay.Close() and the window's hide uses this.
Settings._closeMenu = Settings.Close

function Settings:Toggle()
	if self._isOpen then
		self:Close()
	else
		self:Open()
	end
end

-- Sets the width of the box; nil uses the width of the element's row again.
function Settings:SetWidth(width)
	if self._destroyed then
		return
	end
	self.Width = parseWidth(width)
	if self._isOpen then
		self:_place()
	end
end

-- Removes the box with all it's elements and the gear.
function Settings:Destroy(released)
	if self._destroyed then
		return
	end
	self._destroyed = true
	if openBox == self then
		openBox = nil
	end
	self._closeToken += 1
	self._slideId = (self._slideId or 0) + 1
	self._openJanitor:Cleanup()
	self.Opened:Destroy()
	self.Closed:Destroy()

	local host = self.Host
	if host._settings == self then
		host._settings = nil
	end
	if host._keyPickers then
		local index = table.find(host._keyPickers, self)
		if index then
			table.remove(host._keyPickers, index)
		end
		if #host._keyPickers == 0 and not released then
			local holder = host._keyHolder
			host._keyHolder = nil
			host._keyReserve = nil
			if holder then
				holder:Destroy()
			end
			host:_keyHost().Reserve(0)
		end
	end
	self._janitor:Cleanup()
end

return Settings
