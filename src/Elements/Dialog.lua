-- Dialog: a modal overlay that demands the user's attention. A darkened layer covers the whole screen and takes every
-- click, so nothing underneath can be used until the dialog is dismissed. Typically asks a yes/no question or offers a few
-- options.
--
-- Built by window:AddDialog(config). A dialog has a header, a body that takes the same Add methods as a tab, and a footer of buttons.
--
-- Config:
--	Title              default "Untitled"
--	TitleColor         default: the theme's Text color
--	Description        default "No Description" (false or "" hides it)
--	DescriptionColor   default: the theme's Text color, 20% transparent (a color you set is drawn solid)
--	AutoDismiss        a footer button closes the dialog after its Callback ran (default true)
--	BackgroundDismiss  clicking the darkened background closes the dialog (default false)
--	FooterButtons      { [name] = { Title, Variant, Order, WaitTime, Disabled, Callback } } (default {})
--	Icon               any icon source (see Assets/Icons; default nil)
--	Width              card width in pixels (default 420; resizes to fit the footer buttons)
--
-- A footer button:
--	Title      the text (default: its name)
--	Variant    "Primary" | "Secondary" (default) | "Destructive" | "Ghost"
--	Order      buttons are laid out from the left to the right in ascending order (default: creation order)
--	WaitTime   seconds; an animated bar fills the button and it can't be pressed until the time is up
--	Disabled   the button can't be pressed (default false)
--	Callback   function(dialog, name) run when the button is pressed
--
-- Methods: SetTitle, SetDescription, AddFooterButton, RemoveFooterButton, SetButtonDisabled, SetButtonOrder, Dismiss,
-- IsOpen, GetContainer, Destroy - and the Add methods of a tab. dialog.Closed fires (reason, name) once: reason is
-- "Button", "Background", "Dismiss" or "Destroyed".
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Glass = import("Systems/Glass")
local Blur = import("Systems/Effects/Blur")
local Particles = import("Systems/Effects/Particles")
local Janitor = import("Systems/Janitor")
local Signal = import("Systems/Signal")
local Overlay = import("Systems/Overlay")
local Builder = import("Core/Builder")
local Icons = import("Assets/Icons")

local Measure = import("Systems/Measure")

local Dialog = {}
Dialog.__index = Dialog
Builder.Mixin(Dialog, function(self)
	return self.Content
end)

local DIALOG_Z = 2147470000 -- over every panel; below dropdown lists (2147482000) and tooltips so those still work inside a dialog
local DEFAULT_WIDTH = 420
local MIN_WIDTH = 280
local SCREEN_MARGIN = 24
local PAD = 18 -- header and footer padding
local BODY_PAD = 14 -- left/right padding of the body (elements contain their own rims)
local BUTTON_HEIGHT = 32
local BUTTON_MIN_WIDTH = 76
local BUTTON_GAP = 8
local FOOTER_PAD_Y = 12
local LIFT = 14 -- how many pixels the card rises while it fades in
local OUT_LIFT = 8
local ICON_SIZE = 24
local DESCRIPTION_TRANSPARENCY = 0.2

local VARIANTS = { Primary = true, Secondary = true, Destructive = true, Ghost = true }

local WHITE = Color3.new(1, 1, 1)

-- Button looks: Each returns fill color, fill transparency, rim color, rim transparency and sheen
-- transparency for the state (level 1 rest, 2 hover, 3 pressed). A disabled button keeps its look at half strength.
local function dimmed(fillColor, fill, rimColor, rim, sheen)
	return fillColor, 1 - (1 - fill) * 0.5, rimColor, 1 - (1 - rim) * 0.5, 1 - (1 - sheen) * 0.5
end

local function look(build)
	return function(state, level)
		if state.Disabled then
			return dimmed(build(1))
		end
		return build(level)
	end
end

local LOOKS = {
	Primary = look(function(level)
		return Theme.Get("Accent"), ({ 0.25, 0.15, 0.05 })[level], Theme.Get("Highlight"), ({ 0.5, 0.4, 0.3 })[level], ({ 0.62, 0.52, 0.42 })[level]
	end),
	Secondary = look(function(level)
		return Theme.Get("Highlight"), ({ 0.88, 0.8, 0.72 })[level], Theme.Get("Highlight"), ({ 0.5, 0.38, 0.28 })[level], ({ 0.82, 0.74, 0.66 })[level]
	end),
	Destructive = look(function(level)
		return Theme.Get("Danger"), ({ 0.42, 0.32, 0.22 })[level], Theme.Get("Danger"), ({ 0.35, 0.25, 0.15 })[level], ({ 0.7, 0.62, 0.54 })[level]
	end),
	Ghost = look(function(level)
		return Theme.Get("Highlight"), ({ 1, 0.93, 0.88 })[level], Theme.Get("Highlight"), ({ 1, 0.8, 0.7 })[level], ({ 1, 0.96, 0.94 })[level]
	end),
}

local function luminance(color)
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
end

-- Text color on a button: dark on a light accent, light everywhere else.
local function labelColor(variant)
	if variant == "Primary" and luminance(Theme.Get("Accent")) > 0.6 then
		return Theme.Get("Surface")
	end
	return Theme.Get("Text")
end

local function report(context, err)
	warn(("[Lucent] Dialog %s error: %s"):format(context, tostring(err)))
end

local function textWidth(text, font, size)
	return Measure.Width(text, font, size)
end

-- Footer buttons -------------------------------------------------------------------------------------------------------

-- Builds one button. entry: { Name, Title, Variant, Order, Seq, WaitTime, Disabled, Callback }
function Dialog:_makeButton(entry, animate)
	local button = Instance.new("TextButton")
	button.Name = "Button_" .. entry.Name
	button.Text = ""
	button.AutoButtonColor = false
	button.AnchorPoint = Vector2.new(1, 0)
	button.Size = UDim2.fromOffset(BUTTON_MIN_WIDTH, BUTTON_HEIGHT)
	button.BackgroundColor3 = WHITE
	button.BorderSizePixel = 0
	button.Parent = self._footer

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = button

	local progress = Instance.new("Frame")
	progress.Name = "Progress"
	progress.Size = UDim2.fromScale(0, 1)
	progress.BackgroundColor3 = WHITE
	progress.BackgroundTransparency = 0.72
	progress.BorderSizePixel = 0
	progress.Visible = false
	progress.ZIndex = 1
	progress.Parent = button

	local progressCorner = Instance.new("UICorner")
	progressCorner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	progressCorner.Parent = progress

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Get("Font")
	label.Text = entry.Title
	label.TextSize = Theme.Get("TextSize")
	label.TextColor3 = labelColor(entry.Variant)
	label.TextTransparency = animate and 1 or 0
	label.ZIndex = 2
	label.Parent = button

	local glass = Glass.Interactive(button, { Look = LOOKS[entry.Variant], Corner = Theme.Layout.RowCorner })
	if entry.Variant ~= "Ghost" then -- a ghost button has no surface to shade
		Depth.Apply(button, "Button")
	end
	entry.Button = button
	entry.Label = label
	entry.Progress = progress
	entry.Glass = glass
	entry.WaitToken = 0
	entry.Waiting = false

	if animate then
		-- fade in: the glass starts invisible and eases to its look
		button.BackgroundTransparency = 1
		glass.Rim.Transparency = 1
		glass.Sheen.BackgroundTransparency = 1
		glass:Refresh()
		Animation.To(label, "Smooth", { TextTransparency = 0 })
	end

	button.Activated:Connect(function()
		self:_pressed(entry)
	end)
	return entry
end

-- The glass look and the label change depending on if the button can be pressed.
function Dialog:_syncButton(entry)
	local blocked = entry.Disabled or entry.Waiting
	entry.Glass:SetDisabled(blocked)
	Animation.To(entry.Label, "Fast", { TextTransparency = blocked and 0.5 or 0 })
end

-- Fills the button's bar over WaitTime seconds.
function Dialog:_startWait(entry)
	local seconds = entry.WaitTime
	if type(seconds) ~= "number" or seconds <= 0 then
		return
	end
	entry.WaitToken += 1
	local token = entry.WaitToken
	entry.Waiting = true
	entry.Progress.Size = UDim2.fromScale(0, 1)
	entry.Progress.BackgroundTransparency = 0.72
	entry.Progress.Visible = true
	self:_syncButton(entry)
	Animation.To(entry.Progress, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })

	task.delay(seconds, function()
		if token ~= entry.WaitToken or self._closed then
			return
		end
		entry.Waiting = false
		self:_syncButton(entry)
		-- the bar dissolves and the button flashes ready
		local fade = Animation.To(entry.Progress, "Smooth", { BackgroundTransparency = 1 })
		fade.Completed:Once(function()
			if token == entry.WaitToken then
				entry.Progress.Visible = false
			end
		end)
		entry.Glass:SetPressed(true)
		task.delay(0.12, function()
			if not self._closed and token == entry.WaitToken then
				entry.Glass:SetPressed(false)
			end
		end)
	end)
end

function Dialog:_pressed(entry)
	if self._closed or entry.Disabled or entry.Waiting or self._buttons[entry.Name] ~= entry then
		return
	end
	local callback = entry.Callback
	if callback then
		local ok, err = pcall(callback, self, entry.Name)
		if not ok then
			report("button callback", err)
		end
	end
	if self.AutoDismiss and not self._closed then
		self:_close("Button", entry.Name)
	end
end

-- Buttons sorted by Order, then by creation.
function Dialog:_sorted()
	local list = {}
	for _, entry in pairs(self._buttons) do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		if a.Order ~= b.Order then
			return a.Order < b.Order
		end
		return a.Seq < b.Seq
	end)
	return list
end

-- Positions the buttons from the right edge, widens the card when they don't fit, and toggles the footer.
function Dialog:_layoutFooter(animate)
	local list = self:_sorted()
	local count = #list
	self._footer.Visible = count > 0
	self._footerDivider.Visible = count > 0
	if count == 0 then
		return
	end

	local font, size = Theme.Get("Font"), Theme.Get("TextSize")
	local total = PAD * 2 + BUTTON_GAP * (count - 1)
	for _, entry in ipairs(list) do
		entry.Width = math.max(BUTTON_MIN_WIDTH, math.ceil(textWidth(entry.Title, font, size)) + 32)
		total += entry.Width
	end
	self._neededWidth = total
	self:_fitWidth(animate)

	local offset = PAD
	for index = count, 1, -1 do
		local entry = list[index]
		local goal = UDim2.new(1, -offset, 0, FOOTER_PAD_Y)
		local size2 = UDim2.fromOffset(entry.Width, BUTTON_HEIGHT)
		entry.Button.Size = size2
		if animate and entry.Placed then
			Animation.To(entry.Button, "Glide", { Position = goal })
		else
			Animation.Snap(entry.Button, { Position = goal })
		end
		entry.Placed = true
		offset += entry.Width + BUTTON_GAP
	end
end

function Dialog:_fitWidth(animate)
	local screen = self._window.Gui.AbsoluteSize.X
	local width = math.max(self._width, self._neededWidth or 0, MIN_WIDTH)
	if screen > 0 then
		width = math.min(width, math.max(MIN_WIDTH, screen - SCREEN_MARGIN * 2))
	end
	local goal = { Size = UDim2.fromOffset(width, 0) }
	if animate then
		Animation.To(self.Root, "Glide", goal)
	else
		Animation.Snap(self.Root, goal)
	end
end

-- Public: footer buttons ------------------------------------------------------------------------------------------------

local function normalize(name, config)
	assert(type(name) == "string" and name ~= "", "Lucent: a footer button needs a name")
	if type(config) == "function" then
		config = { Callback = config }
	end
	config = config or {}
	assert(type(config) == "table", "Lucent: footer button " .. name .. " expects a table")

	local variant = config.Variant
	if variant == nil then
		variant = "Secondary"
	elseif not VARIANTS[variant] then
		warn(("[Lucent] Dialog: unknown button Variant %q on %q (use Primary, Secondary, Destructive or Ghost); using Secondary"):format(tostring(variant), name))
		variant = "Secondary"
	end
	return {
		Name = name,
		Title = config.Title ~= nil and tostring(config.Title) or name,
		Variant = variant,
		Order = type(config.Order) == "number" and config.Order or nil,
		WaitTime = config.WaitTime,
		Disabled = config.Disabled == true,
		Callback = config.Callback,
	}
end

-- Adds a footer button (or replaces the existing one).
function Dialog:AddFooterButton(name, config)
	if self._closed then
		return
	end
	local entry = normalize(name, config)
	if self._buttons[name] then
		self:RemoveFooterButton(name, true)
	end
	self._seq += 1
	entry.Seq = self._seq
	entry.Order = entry.Order or self._seq
	self._buttons[name] = entry
	self:_makeButton(entry, self._shown)
	self:_syncButton(entry)
	self:_layoutFooter(self._shown)
	self:_startWait(entry)
	return entry.Button
end

function Dialog:RemoveFooterButton(name, instant)
	local entry = self._buttons[name]
	if not entry then
		return
	end
	self._buttons[name] = nil
	entry.WaitToken += 1
	entry.Glass:Destroy()
	local button = entry.Button
	button.Active = false
	if instant or self._closed then
		button:Destroy()
	else
		Animation.To(button, "Fast", { BackgroundTransparency = 1 })
		Animation.To(entry.Label, "Fast", { TextTransparency = 1 })
		Animation.To(entry.Progress, "Fast", { BackgroundTransparency = 1 })
		task.delay(0.2, function()
			button:Destroy()
		end)
	end
	self:_layoutFooter(not instant)
end

function Dialog:SetButtonDisabled(name, disabled)
	local entry = self._buttons[name]
	if not entry then
		warn(("[Lucent] Dialog:SetButtonDisabled: there is no footer button named %q"):format(tostring(name)))
		return
	end
	entry.Disabled = disabled == true
	self:_syncButton(entry)
end

function Dialog:IsButtonDisabled(name)
	local entry = self._buttons[name]
	return entry ~= nil and entry.Disabled
end

-- Moves a button: buttons are laid out from the left to the right in ascending Order.
function Dialog:SetButtonOrder(name, order)
	local entry = self._buttons[name]
	if not entry then
		warn(("[Lucent] Dialog:SetButtonOrder: there is no footer button named %q"):format(tostring(name)))
		return
	end
	assert(type(order) == "number", "Lucent: SetButtonOrder expects a number")
	entry.Order = order
	self:_layoutFooter(self._shown)
end

-- Header --------------------------------------------------------------------------------------------------------------

function Dialog:_descriptionColor()
	if self._descriptionTint then
		return self._descriptionTint, 0
	end
	return Theme.Get("Text"), DESCRIPTION_TRANSPARENCY
end

function Dialog:SetTitle(text, color)
	if color ~= nil then
		self._titleColor = color or nil
		Animation.To(self._titleLabel, "Smooth", { TextColor3 = self._titleColor or Theme.Get("Text") })
	end
	self.Title = text ~= nil and tostring(text) or "Untitled"
	Animation.SetText(self._titleLabel, self.Title)
end

function Dialog:SetDescription(text, color)
	if color ~= nil then
		self._descriptionTint = color or nil
		local base, transparency = self:_descriptionColor()
		self._descriptionTransparency = transparency
		Animation.To(self._descriptionLabel, "Smooth", { TextColor3 = base })
	end
	if text == nil then
		text = "No Description"
	end
	self.Description = text
	local shown = text ~= false and tostring(text) ~= ""
	self._descriptionLabel.Visible = shown
	if shown then
		self:_swapDescription(tostring(text))
	end
end

-- Fades the old description out, swaps the text and fades the new one in to the description's own transparency.
function Dialog:_swapDescription(text)
	local label = self._descriptionLabel
	self._descriptionToken += 1
	local token = self._descriptionToken
	if self._closed or not self._shown or label.Text == "" then
		label.Text = text
		Animation.To(label, "Smooth", { TextTransparency = self._descriptionTransparency })
		return
	end
	local fade = Animation.To(label, "PageOut", { TextTransparency = 1 })
	fade.Completed:Once(function()
		if token ~= self._descriptionToken or self._closed then
			return
		end
		label.Text = text
		Animation.To(label, "Smooth", { TextTransparency = self._descriptionTransparency })
	end)
end

-- Open / close ----------------------------------------------------------------------------------------------------------

function Dialog:GetContainer()
	return self.Content
end

function Dialog:IsOpen()
	return not self._closed
end

function Dialog:_center()
	local gui = self._window.Gui
	local screen = gui.AbsoluteSize
	local size = self.Root.AbsoluteSize
	self.Root.Position = UDim2.fromOffset(
		math.floor((screen.X - size.X) / 2),
		math.floor((screen.Y - size.Y) / 2 + self._lift.Value)
	)
end

function Dialog:_present()
	self._shown = true
	Animation.To(self._backdrop, "Show", { BackgroundTransparency = Theme.Get("DialogBackdropTransparency") })
	Animation.To(self.Root, "Show", { GroupTransparency = 0 })
	Animation.To(self._lift, "Expand", { Value = 0 })
end

-- reason: "Button", "Background", "Dismiss" or "Destroyed". instant: no animation.
function Dialog:_close(reason, name, instant)
	if self._closed then
		return
	end
	self._closed = true
	self._shown = false
	for _, entry in pairs(self._buttons) do
		entry.WaitToken += 1
	end
	Overlay.Close() -- a dropdown list opened from this dialog goes with it
	self._window:_dialogClosed(self)

	local function finish()
		if self.Root then
			Animation.CancelIn(self.Root)
		end
		if self._backdrop then
			Animation.Cancel(self._backdrop)
		end
		self._janitor:Cleanup()
		self.Closed:Fire(reason, name)
		self.Closed:Destroy()
	end

	if instant then
		finish()
		return
	end

	self._backdrop.Active = true
	self._backdrop.Modal = false
	Animation.To(self._backdrop, "Hide", { BackgroundTransparency = 1 })
	self._backdropDust:SetEnabled(false)
	if self._backdropDust.Instance then
		self._backdropDust.Instance:Clear() -- they're not in a group that fades, so they'd stay for a moment
	end
	Animation.To(self.Root, "Hide", { GroupTransparency = 1 })
	Animation.To(self._lift, "Hide", { Value = OUT_LIFT })
	task.delay(0.28, finish)
end

-- Closes the dialog and destroys it, and everything in it. instant: skip the animation.
function Dialog:Dismiss(instant)
	self:_close("Dismiss", nil, instant == true)
end

function Dialog:Destroy()
	self:_close("Destroyed", nil, true)
end

-- Construction ----------------------------------------------------------------------------------------------------------

local counter = 0

-- window: the Lucent window the dialog belongs to.
function Dialog.new(window, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: AddDialog expects a table, e.g. window:AddDialog({ Title = \"Sure?\" })")
	local self = setmetatable({}, Dialog)
	counter += 1

	self._window = window
	self._janitor = Janitor.new()
	self._buttons = {}
	self._seq = 0
	self._descriptionToken = 0
	self._closed = false
	self._shown = false
	self._width = type(config.Width) == "number" and config.Width or DEFAULT_WIDTH
	self._titleColor = config.TitleColor
	self._descriptionTint = config.DescriptionColor
	self.Closed = Signal.new()
	self.AutoDismiss = config.AutoDismiss ~= false
	self.BackgroundDismiss = config.BackgroundDismiss == true
	self.Title = config.Title ~= nil and tostring(config.Title) or "Untitled"
	self.Description = config.Description
	if self.Description == nil then
		self.Description = "No Description"
	end

	local gui = window.Gui

	-- Full-screen layer: the darkened backdrop (a button, so it takes every click) and the card -----------------
	local layer = Instance.new("Frame")
	layer.Name = "Dialog" .. counter
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0
	layer.ZIndex = DIALOG_Z
	layer.Parent = gui
	self._janitor:Add(layer)
	self.Layer = layer

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Theme.Get("BackdropColor")
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Active = true
	backdrop.Modal = true
	backdrop.ZIndex = 1
	backdrop.Parent = layer
	self._backdrop = backdrop

	-- One UIBlur over the whole screen takes everything behind the dialog out of focus, the other panels included. It goes before
	-- theirs (Priority), which can't be seen through it anyway. The card needs none because whatever's behind it is blurred already.
	self._blur = self._janitor:Add(Blur.Attach(backdrop, { Priority = 10, Level = 0 }))
	self._janitor:Add(backdrop:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
		-- the blur eases in and out together with the tint
		local full = 1 - math.min(Theme.Get("DialogBackdropTransparency"), 0.99)
		self._blur:SetLevel(math.clamp((1 - backdrop.BackgroundTransparency) / full, 0, 1))
	end))
	self._backdropDust = self._janitor:Add(Particles.Ambient(backdrop, { Rate = 7, Size = 6, Lifetime = 6 }))

	backdrop.Activated:Connect(function()
		if self.BackgroundDismiss and not self._closed then
			self:_close("Background")
		end
	end)

	local panel = Acrylic.CreatePanel(layer, { Name = "Card", Width = self._width })
	self._janitor:Add(panel)
	self.Root = panel.Root
	self.Root.ZIndex = 3 -- it's shadow sits one layer below
	self.Root.Active = true

	Depth.Inside(self.Root, "Surface")

	-- This invisible one covers the whole card, below everything else, and takes the clicks that land on no element.
	local sink = Instance.new("TextButton")
	sink.Name = "Sink"
	sink.Size = UDim2.fromScale(1, 1)
	sink.BackgroundTransparency = 1
	sink.BorderSizePixel = 0
	sink.Text = ""
	sink.AutoButtonColor = false
	sink.Active = true
	sink.ZIndex = 0
	sink.Parent = self.Root

	self._lift = Instance.new("NumberValue")
	self._lift.Value = LIFT
	self._janitor:Add(self._lift)
	self._janitor:Add(self._lift.Changed:Connect(function()
		self:_center()
	end))
	self._janitor:Add(self.Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_center()
	end))
	self._janitor:Add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_center()
		self:_fitWidth(false)
	end))

	-- Header ------------------------------------------------------------------------------------------------------
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 0)
	header.AutomaticSize = Enum.AutomaticSize.Y
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel.Stack

	local headerPadding = Instance.new("UIPadding")
	headerPadding.PaddingTop = UDim.new(0, PAD)
	headerPadding.PaddingBottom = UDim.new(0, PAD - 4)
	headerPadding.PaddingLeft = UDim.new(0, PAD)
	headerPadding.PaddingRight = UDim.new(0, PAD)
	headerPadding.Parent = header

	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.Padding = UDim.new(0, 12)
	headerLayout.Parent = header

	local hasIcon = config.Icon ~= nil and config.Icon ~= false
	if hasIcon then
		self.Icon = Icons.new(header, {
			Icon = config.Icon,
			Name = self.Title,
			Size = ICON_SIZE,
			Color = Theme.Get("Accent"),
		})
		self.Icon.Root.LayoutOrder = 1
		self._janitor:Add(Theme.Changed:Connect(function(key)
			if key == "Accent" and self.Icon then
				self.Icon:SetColor(Theme.Get("Accent"), "Smooth")
			end
		end))
	end

	local column = Instance.new("Frame")
	column.Name = "Text"
	column.Size = UDim2.new(1, hasIcon and -(ICON_SIZE + 12) or 0, 0, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.BackgroundTransparency = 1
	column.BorderSizePixel = 0
	column.LayoutOrder = 2
	column.Parent = header

	local columnLayout = Instance.new("UIListLayout")
	columnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	columnLayout.Padding = UDim.new(0, 5)
	columnLayout.Parent = column

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 0)
	title.AutomaticSize = Enum.AutomaticSize.Y
	title.BackgroundTransparency = 1
	title.FontFace = Theme.Get("FontBold")
	title.Text = self.Title
	title.TextSize = Theme.Get("TextSize") + 4
	title.TextColor3 = self._titleColor or Theme.Get("Text")
	title.TextWrapped = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Top
	title.LayoutOrder = 1
	title.Parent = column
	self._titleLabel = title

	local description = Instance.new("TextLabel")
	description.Name = "Description"
	description.Size = UDim2.new(1, 0, 0, 0)
	description.AutomaticSize = Enum.AutomaticSize.Y
	description.BackgroundTransparency = 1
	description.FontFace = Theme.Get("Font")
	description.TextSize = Theme.Get("TextSize")
	description.TextWrapped = true
	description.TextXAlignment = Enum.TextXAlignment.Left
	description.TextYAlignment = Enum.TextYAlignment.Top
	description.LayoutOrder = 2
	description.Parent = column
	self._descriptionLabel = description

	local descColor, descTransparency = self:_descriptionColor()
	self._descriptionTransparency = descTransparency
	description.TextColor3 = descColor
	description.TextTransparency = descTransparency
	local showDescription = self.Description ~= false and tostring(self.Description) ~= ""
	description.Text = showDescription and tostring(self.Description) or ""
	description.Visible = showDescription

	-- Body: the elements added to the dialog ----------------------------------------------------------------------
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, 0, 0, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.LayoutOrder = 2
	content.Visible = false -- until the first element is added
	content.Parent = panel.Stack
	self.Content = content

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 4) -- glass rows need some space between their rims
	contentLayout.Parent = content

	local contentPadding = Instance.new("UIPadding")
	contentPadding.PaddingTop = UDim.new(0, 4)
	contentPadding.PaddingBottom = UDim.new(0, PAD - 4)
	contentPadding.PaddingLeft = UDim.new(0, BODY_PAD)
	contentPadding.PaddingRight = UDim.new(0, BODY_PAD)
	contentPadding.Parent = content

	local function syncContent()
		local any = false
		for _, child in ipairs(content:GetChildren()) do
			if child:IsA("GuiObject") then
				any = true
				break
			end
		end
		content.Visible = any
	end
	self._janitor:Add(content.ChildAdded:Connect(syncContent))
	self._janitor:Add(content.ChildRemoved:Connect(syncContent))

	-- Footer ----------------------------------------------------------------------------------------------------
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = Theme.Get("StrokeColor")
	divider.BackgroundTransparency = Theme.Get("DividerTransparency")
	divider.BorderSizePixel = 0
	divider.LayoutOrder = 3
	divider.Visible = false
	divider.Parent = panel.Stack
	Glass.FadeDivider(divider)
	self._footerDivider = divider

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT + FOOTER_PAD_Y * 2)
	footer.BackgroundTransparency = 1
	footer.BorderSizePixel = 0
	footer.LayoutOrder = 4
	footer.Visible = false
	footer.Parent = panel.Stack
	self._footer = footer

	-- Theme --------------------------------------------------------------------------------------------------------
	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "Text" then
			if not self._titleColor then
				Animation.To(title, "Smooth", { TextColor3 = Theme.Get("Text") })
			end
			if not self._descriptionTint then
				Animation.To(description, "Smooth", { TextColor3 = Theme.Get("Text") })
			end
		elseif key == "Font" then
			description.FontFace = Theme.Get("Font")
		elseif key == "FontBold" then
			title.FontFace = Theme.Get("FontBold")
		elseif key == "TextSize" then
			title.TextSize = Theme.Get("TextSize") + 4
			description.TextSize = Theme.Get("TextSize")
		elseif key == "BackdropColor" then
			Animation.To(backdrop, "Smooth", { BackgroundColor3 = Theme.Get("BackdropColor") })
		elseif key == "DialogBackdropTransparency" and self._shown then
			Animation.To(backdrop, "Smooth", { BackgroundTransparency = Theme.Get("DialogBackdropTransparency") })
		elseif key == "StrokeColor" then
			divider.BackgroundColor3 = Theme.Get("StrokeColor")
		elseif key == "DividerTransparency" then
			divider.BackgroundTransparency = Theme.Get("DividerTransparency")
		end

		if key == "Text" or key == "Surface" or key == "Accent" or key == "Danger" or key == "Font" or key == "TextSize" then
			for _, entry in pairs(self._buttons) do
				entry.Glass:Refresh()
				Animation.To(entry.Label, "Smooth", { TextColor3 = labelColor(entry.Variant) })
				if key == "Font" or key == "TextSize" then
					entry.Label.FontFace = Theme.Get("Font")
					entry.Label.TextSize = Theme.Get("TextSize")
				end
			end
			if key == "Font" or key == "TextSize" then
				self:_layoutFooter(true)
			end
		end
	end))

	-- Buttons, then show ----------------------------------------------------------------------------------------
	local given = config.FooterButtons
	if given ~= nil then
		if type(given) ~= "table" then
			warn("[Lucent] Dialog: FooterButtons must be a table of { [name] = { Title, Variant, Order, WaitTime, Callback } }")
		else
			-- creation order for buttons without an Order: by their Order, else alphabetical (dictionaries have no order)
			local names = {}
			for name in pairs(given) do
				table.insert(names, tostring(name))
			end
			table.sort(names, function(a, b)
				local orderA = type(given[a]) == "table" and given[a].Order or math.huge
				local orderB = type(given[b]) == "table" and given[b].Order or math.huge
				if orderA ~= orderB then
					return orderA < orderB
				end
				return a < b
			end)
			for _, name in ipairs(names) do
				self:AddFooterButton(name, given[name])
			end
		end
	end

	window:_dialogOpened(self)
	self:_center()
	self:_present()
	return self
end

return Dialog
