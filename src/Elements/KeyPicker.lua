-- KeyPicker: a small key badge that chains onto a Toggle, Button or Label and turns a key (or a mouse button) into a
-- quick action. Click the badge, then press a key to bind it (Escape to cancel). Right click it to change modes:
-- Hold / Always / Toggle / Press (customizable) and "Remove" at the bottom, which unbinds the key.
--
--	local toggle = tab:AddToggle({ Name = "Enable Auto Farm" })
--	local keybind = toggle:AddKeyPicker({
--		Name = "Auto Farm Key",
--		Default = "F",
--		Mode = "Toggle",
--	})
--	keybind:OnClick(function() print("clicked", keybind:GetState()) end)
--	keybind:OnChanged(function(key, mode) print("now", key, mode) end)
--	-- also: button:AddKeyPicker(), label:AddKeyPicker(), tab:AddKeyPicker() (a label row of its own),
--
-- Config:
--	Name             text shown in the Keybind Menu and in the tooltip (Text also works)    default "KeyPicker"
--	Default          the starting key: "F", "LeftShift", "MB2", Enum.KeyCode.F or "None"   default "None"
--	Mode             "Toggle", "Hold", "Always" or "Press"                                  default "Toggle"
--	SyncState        Toggle host: the toggle follows the keybind and the keybind follows the toggle.
--	                 Button host: pressing the key clicks the button.                       default false
--	WaitForCallback  Press mode only: presses are ignored while the callback is still running   default false
--	Modes            the modes the context menu has available						         default { "Always", "Toggle", "Hold" }
--	Disabled         the keybind cannot be changed or used                                  default false
--	NoUI             keep it out of the Keybind Menu                                        default false
--	Blacklist        keys that cannot be bound ({ "W", "MB1" })                             default {}
--	Callback         called with the state whenever it changes (Press mode: true on each press)
--	ChangedCallback  called with (key, mode) whenever the binding changes
--	Clicked          called when the badge is clicked
--
-- Methods: SetValue(key, mode), GetState(), SetName(name), SetNoUI(noUI), SetDisabled(disabled), OnClick(fn),
-- OnChanged(fn), SetCallback(fn), Destroy(). keybind.Value is the key ("F", "MB2", "None"), keybind.Mode the mode.
--
-- Modes: Toggle flips the state on every press, Hold is active while the key is down, Always is always active (the
-- key is ignored) and Press fires the callback once per press. Keys typed into a TextBox or pressed over the Lucent
-- window are ignored.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")
local KeybindMenu = import("Systems/KeybindMenu")
local Signal = import("Systems/Signal")
local Icons = import("Assets/Icons")

local UserInputService = Services.UserInputService
local TextService = Services.TextService

local KeyPicker = {}
KeyPicker.__index = KeyPicker
KeyPicker._dependencyKind = "KeyPicker" -- can be the source of a DependencyBox condition

local PILL_H = 20
local MIN_W = 30
local ADD_ICON = "lucent:square-plus" -- the Lucide icon an unbound KeyPicker shows (click to bind a key)
local ADD_SIZE = 14
local WIPE_SOFT = 0.2 -- how soft the edge of the wipe is
local GAP = 4
local DIM = 0.55
local MENU_Z = 2147482000
local MENU_W = 118
local ROW_H = 24
local PAD = 4
local BLEED = 3
local OPEN_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local MODES = { "Always", "Toggle", "Hold", "Press" }
local DEFAULT_MODES = { "Always", "Toggle", "Hold" }

local order = 0
local listening = nil -- the picker waiting for a key
local openMenu = nil -- the picker whose context menu is open
local connections = {}

-- Keys ------------------------------------------------------------------------------------------------------------

local UNKNOWN = (Enum.KeyCode :: any).Unknown -- the type definitions of some tools that lack it
local MOUSE_NAMES = {
	[Enum.UserInputType.MouseButton1] = "MB1",
	[Enum.UserInputType.MouseButton2] = "MB2",
	[Enum.UserInputType.MouseButton3] = "MB3",
}
local SHORT = {
	LeftShift = "LShift", RightShift = "RShift", LeftControl = "LCtrl", RightControl = "RCtrl",
	LeftAlt = "LAlt", RightAlt = "RAlt", Return = "Enter", Backspace = "Bksp", Escape = "Esc", Delete = "Del",
	Insert = "Ins", PageUp = "PgUp", PageDown = "PgDn", CapsLock = "Caps", Zero = "0", One = "1", Two = "2",
	Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Backquote = "`",
	Minus = "-", Equals = "=", LeftBracket = "[", RightBracket = "]", Semicolon = ";", Quote = "'", Comma = ",",
	Period = ".", Slash = "/", BackSlash = "\\",
}
local DIGITS = { ["0"] = "Zero", ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine" }

local keyLookup -- [lowercase name] = name, built on first use
local function lookup()
	if not keyLookup then
		keyLookup = {}
		for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
			if item ~= UNKNOWN then
				keyLookup[item.Name:lower()] = item.Name
			end
		end
	end
	return keyLookup
end

-- Anything the developer may pass as a key -> the canonical name ("F", "MB2", "None"), or nil when it's not a key.
local function parseKey(value)
	if value == nil then
		return "None"
	end
	local kind = typeof(value)
	if kind == "EnumItem" then
		if value.EnumType == Enum.KeyCode then
			return value == UNKNOWN and "None" or value.Name
		elseif value.EnumType == Enum.UserInputType then
			return MOUSE_NAMES[value]
		end
		return nil
	end
	if kind ~= "string" then
		return nil
	end
	local text = value:gsub("^%s+", ""):gsub("%s+$", "")
	local lower = text:lower()
	if lower == "" or lower == "none" then
		return "None"
	end
	local number = lower:match("^mb(%d)$") or lower:match("^mouse(%d)$") or lower:match("^mousebutton(%d)$")
	if number then
		return MOUSE_NAMES[Enum.UserInputType["MouseButton" .. number]] -- nil for 4+
	end
	if DIGITS[lower] then
		return DIGITS[lower]
	end
	return lookup()[lower]
end

local function parseMode(value)
	if type(value) ~= "string" then
		return nil
	end
	for _, mode in ipairs(MODES) do
		if mode:lower() == value:lower() then
			return mode
		end
	end
	return nil
end

local function keyText(key)
	return SHORT[key] or key
end

-- Keyboard keys by name, the first three mouse buttons as MB1-MB3.
local function inputKey(input)
	local kind = input.UserInputType
	if kind == Enum.UserInputType.Keyboard then
		return input.KeyCode ~= UNKNOWN and input.KeyCode.Name or nil
	end
	return MOUSE_NAMES[kind]
end

local function blend(base, dim)
	return 1 - (1 - base) * (1 - dim)
end

-- Input -----------------------------------------------------------------------------------------------------------

local function onBegan(input, processed)
	if listening then
		listening:_listen(input)
		return
	end
	if processed then
		return
	end
	local key = inputKey(input)
	if not key then
		return
	end
	for _, picker in ipairs(table.clone(KeybindMenu.Pickers)) do
		picker:_press(key)
	end
end

local function onEnded(input)
	local key = inputKey(input)
	if not key then
		return
	end
	for _, picker in ipairs(table.clone(KeybindMenu.Pickers)) do
		picker:_release(key)
	end
end

local function connectInput()
	if #connections > 0 then
		return
	end
	table.insert(connections, UserInputService.InputBegan:Connect(onBegan))
	table.insert(connections, UserInputService.InputEnded:Connect(onEnded))
end

local function disconnectInput()
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Pill -------------------------------------------------------------------------------------------------------------

function KeyPicker:GetKeyText()
	return keyText(self.Value)
end

function KeyPicker:_dim()
	return math.max(self._hostDim or 0, self.Disabled and DIM or 0)
end

-- Moves the pill to the look of its current state.
function KeyPicker:_render(animate)
	local pill = self._pill
	if not pill or self._destroyed then
		return
	end
	local dim = self:_dim()
	local accent = Theme.Get("Accent")
	local active = self:GetState()
	local waiting = listening == self
	local lit = waiting or active

	local goal = {
		BackgroundColor3 = Theme.Get("GlassInsetColor"),
		BackgroundTransparency = blend(Theme.Get("GlassInsetTransparency"), dim),
	}
	local textGoal = {
		TextColor3 = lit and accent or Theme.Get("TextMuted"),
		TextTransparency = dim,
	}
	local strokeGoal = {
		Color = lit and accent or Theme.Get("Highlight"),
		Transparency = blend(waiting and 0.2 or (active and 0.45 or (self._hover and not self.Disabled and 0.45 or 0.75)), dim),
	}
	if self._flashing then
		strokeGoal.Color = Theme.Get("Danger")
		strokeGoal.Transparency = 0.1
	end

	local unbound = not waiting and (self.Value == nil or self.Value == "None")
	local text = waiting and "..." or (unbound and "" or self:GetKeyText())
	self:_setText(text, animate ~= false)
	if self._addIcon then
		self._addIcon:SetColor(lit and accent or Theme.Get("TextMuted"), animate == false and "Instant" or "Fast")
		self._addIcon:SetTransparency(unbound and dim or 1, animate == false and "Instant" or "Fast")
	end
	if animate == false then
		Animation.Snap(pill, goal)
		Animation.Snap(self._text, textGoal)
		Animation.Snap(self._stroke, strokeGoal)
	else
		Animation.To(pill, "Fast", goal)
		Animation.To(self._text, "Fast", textGoal)
		Animation.To(self._stroke, "Fast", strokeGoal)
	end
end

-- The badge is as wide as its text (at least MIN_W); the width glides when the text changes.
function KeyPicker:_fitWidth(text, animate)
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, Theme.Get("TextSize") - 2, Theme.Get("Font"), Vector2.new(1000, 100))
	end)
	local width = math.max(MIN_W, (ok and bounds.X or 10) + 16)
	local goal = { Size = UDim2.fromOffset(width, PILL_H) }
	if animate then
		Animation.To(self._pill, "Smooth", goal)
	else
		Animation.Snap(self._pill, goal)
	end
end

-- Shows the wipe at progress p: 0 hides the text, 1 shows all of it, in between it is uncovered from the left.
function KeyPicker:_applyWipe(p)
	local gradient = self._wipe
	if p >= 1 then
		gradient.Enabled = false
		return
	end
	gradient.Enabled = true
	local front = p * (1 + WIPE_SOFT) - WIPE_SOFT
	local a, b = math.clamp(front, 0, 1), math.clamp(front + WIPE_SOFT, 0, 1)
	if b <= 0 then
		gradient.Transparency = NumberSequence.new(1)
	elseif a >= 1 then
		gradient.Transparency = NumberSequence.new(0)
	else
		local points = {}
		if a > 0 then
			table.insert(points, NumberSequenceKeypoint.new(0, 0))
			table.insert(points, NumberSequenceKeypoint.new(a, 0))
		else
			table.insert(points, NumberSequenceKeypoint.new(0, 0))
		end
		table.insert(points, NumberSequenceKeypoint.new(b, 1))
		if b < 1 then
			table.insert(points, NumberSequenceKeypoint.new(1, 1))
		end
		gradient.Transparency = NumberSequence.new(points)
	end
end

-- Changes the badge text: the old text is wiped away from the right, the new one is written in from the left.
function KeyPicker:_setText(text, animate)
	if self._shownText == text then
		return
	end
	self._shownText = text
	self._wipeToken += 1
	local token = self._wipeToken
	local label = self._text
	self:_fitWidth(text, animate and self._built == true)
	if not animate or not self._built then
		label.Text = text
		self._wipeValue.Value = 1
		return
	end
	Animation.To(self._wipeValue, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 0 }).Completed:Once(function(state)
		if token ~= self._wipeToken or self._destroyed or state ~= Enum.PlaybackState.Completed then
			return
		end
		label.Text = text
		Animation.To(self._wipeValue, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 1 })
	end)
end

function KeyPicker:_flash()
	self._flashing = true
	self:_render(false)
	task.delay(0.25, function()
		if not self._destroyed then
			self._flashing = false
			self:_render(true)
		end
	end)
end

-- State -----------------------------------------------------------------------------------------------------------

function KeyPicker:GetState()
	if self.Disabled or self._destroyed then
		return false
	end
	if self.Mode == "Always" then
		return true
	end
	return self.State
end

local function safe(callback, ...)
	if type(callback) ~= "function" then
		return
	end
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Lucent] KeyPicker callback error: " .. tostring(err))
	end
end

function KeyPicker:_isToggleHost()
	return self.SyncState and type(self.Host.SetState) == "function" and self.Host.Value ~= nil
end

-- Sets the state; fromHost: the toggle changed first, so it must not be written back.
function KeyPicker:_setState(state, fromHost)
	state = state == true
	if self._destroyed or self.State == state then
		return
	end
	self.State = state
	self.Changed:Fire(self.Value, self.Mode, self:GetState())
	if not fromHost and self:_isToggleHost() and not self.Host.Disabled then
		self.Host:SetState(state)
	end
	self:_render(true)
	KeybindMenu.Update()
	task.spawn(safe, self.Callback, state)
end

-- Press mode: one callback per press. The state is true while the callback runs.
function KeyPicker:_firePress()
	if self.WaitForCallback and self._locked then
		return
	end
	if self:_isToggleHost() and not self.Host.Disabled then
		self.Host:SetState(not self.Host.Value)
	end
	self._flashUntil = os.clock() + 0.3
	task.delay(0.32, KeybindMenu.Update)
	local callback = self.Callback
	if type(callback) ~= "function" then
		KeybindMenu.Update()
		return
	end
	if self.WaitForCallback then
		self._locked = true
	end
	self.State = true
	self:_render(true)
	KeybindMenu.Update()
	task.spawn(function()
		safe(callback, true)
		self._locked = false
		self.State = false
		if not self._destroyed then
			self:_render(true)
			KeybindMenu.Update()
		end
	end)
end

function KeyPicker:_press(key)
	if self._destroyed or self.Disabled or self.Value == "None" or self.Value ~= key or self.Mode == "Always" then
		return
	end
	local mode = self.Mode
	-- a Button host runs its action on every press of the key
	if self.SyncState and type(self.Host._click) == "function" and self.Host.SetState == nil and not self.Host.Disabled then
		task.spawn(function()
			self.Host:_click()
		end)
	end
	if mode == "Toggle" then
		self:_setState(not self.State)
	elseif mode == "Hold" then
		self._held = true
		self:_setState(true)
	elseif mode == "Press" then
		self:_firePress()
	end
end

function KeyPicker:_release(key)
	if self._held and self.Value == key then
		self._held = false
		self:_setState(false)
	end
end

-- Binding ---------------------------------------------------------------------------------------------------------

function KeyPicker:_changed()
	self.Changed:Fire(self.Value, self.Mode, self:GetState())
	KeybindMenu.Update()
	self:_render(true)
	task.spawn(safe, self.ChangedCallback, self.Value, self.Mode)
end

function KeyPicker:_applyMode(mode)
	self._held = false
	self.Mode = mode
	if mode == "Always" then
		self:_setState(true)
	elseif mode == "Toggle" and self:_isToggleHost() then
		self:_setState(self.Host.Value == true, true)
	else
		self:_setState(false)
	end
end

-- Sets the key and the mode. SetValue("F", "Hold"), SetValue({ "F", "Hold" }) or SetValue({ Key = "F", Mode = "Hold" }).
-- Pass nil for the part that should stay as it is.
function KeyPicker:SetValue(key, mode)
	if self._destroyed then
		return
	end
	if type(key) == "table" then
		local source = key
		key, mode = source.Key or source[1], source.Mode or source[2]
	end
	local changed = false
	if key ~= nil then
		local parsed = parseKey(key)
		if not parsed then
			warn(("Lucent: KeyPicker:SetValue ignored the unknown key %q"):format(tostring(key)))
		elseif parsed ~= self.Value then
			self._held = false
			self.Value = parsed
			changed = true
		end
	end
	if mode ~= nil then
		local parsed = parseMode(mode)
		if not parsed then
			warn(("Lucent: KeyPicker:SetValue ignored the unknown mode %q"):format(tostring(mode)))
		elseif parsed ~= self.Mode then
			self:_applyMode(parsed)
			changed = true
		end
	end
	if changed then
		self:_changed()
	end
end

-- While a keypicker is awaited input, a hidden TextBox holds the keyboard focus. This uses a focused textbox to the key not reach the game.
local catcher = nil

local function releaseKeys()
	local box = catcher
	catcher = nil
	if box then
		box:Destroy()
	end
end

local function catchKeys(parent)
	releaseKeys()
	local box = Instance.new("TextBox")
	box.Name = "KeyCatcher"
	box.Size = UDim2.fromOffset(1, 1)
	box.BackgroundTransparency = 1
	box.TextTransparency = 1
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Active = false
	box.Parent = parent
	box:GetPropertyChangedSignal("Text"):Connect(function()
		box.Text = "" -- whatever was typed is not wanted
	end)
	box.FocusLost:Connect(function()
		-- Escape, Enter or a click elsewhere ends the focus: take back focus while still waiting for a key
		-- (the press itself is handled by _listen, which ends the wait and releases the box for good)
		task.defer(function()
			if catcher == box and listening and box.Parent then
				box:CaptureFocus()
			end
		end)
	end)
	catcher = box
	box:CaptureFocus()
end

function KeyPicker:_startListening()
	if listening and listening ~= self then
		listening:_stopListening()
	end
	listening = self
	self._listenStart = os.clock()
	catchKeys(self._pill)
	self:_render(true)
end

function KeyPicker:_stopListening()
	if listening == self then
		listening = nil
		releaseKeys()
	end
	self:_render(true)
end

-- A press while waiting for a key.
function KeyPicker:_listen(input)
	local kind = input.UserInputType
	if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
		if os.clock() - self._listenStart > 0.12 then
			self._cancelledAt = os.clock() -- the click that follows must not start listening again
			self:_stopListening()
		end
		return
	end
	if kind == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
		self:_stopListening()
		return
	end
	local key = inputKey(input)
	if not key then
		return
	end
	if self._blacklist[key] then
		self:_flash()
		return
	end
	self:_stopListening()
	if key ~= self.Value then
		self._held = false
		self.Value = key
		self:_changed()
	end
end

-- Context menu ----------------------------------------------------------------------------------------------------

local function inside(object, point, margin)
	margin = margin or 0
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return point.X >= position.X - margin and point.X <= position.X + size.X + margin
		and point.Y >= position.Y - margin and point.Y <= position.Y + size.Y + margin
end

function KeyPicker:_mouse()
	local location = UserInputService:GetMouseLocation()
	local gui = self._gui
	return gui and (location + gui.AbsolutePosition) or location
end

function KeyPicker:_refreshMenuRows()
	for _, row in ipairs(self._menuRows) do
		local current = row.Mode == self.Mode
		row.Label.TextColor3 = current and Theme.Get("Accent") or Theme.Get("Text")
		row.Dot.BackgroundTransparency = current and 0 or 1
	end
end

function KeyPicker:_ensureMenu()
	if self._menu then
		return
	end
	local modes = self.Modes
	local height = PAD * 2 + #modes * ROW_H + 9 + ROW_H

	local menu = Instance.new("CanvasGroup")
	menu.Name = "KeyPickerMenu"
	menu.Size = UDim2.fromOffset(MENU_W + BLEED * 2, height + BLEED * 2)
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
	inner.Size = UDim2.fromOffset(MENU_W, height)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Active = true
	inner.Parent = menu
	self._inner = inner

	local blocker = Instance.new("TextButton")
	blocker.Name = "KeyPickerBlocker"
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
			if self:_outsidePress() then
				self:_closeMenu()
			end
		end
	end))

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

	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.Size = UDim2.fromScale(1, 1)
	rows.BackgroundTransparency = 1
	rows.BorderSizePixel = 0
	rows.ZIndex = 3
	rows.Parent = inner
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 0)
	layout.Parent = rows
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, PAD)
	padding.PaddingBottom = UDim.new(0, PAD)
	padding.PaddingLeft = UDim.new(0, PAD)
	padding.PaddingRight = UDim.new(0, PAD)
	padding.Parent = rows

	local function makeRow(text, layoutOrder)
		local row = Instance.new("TextButton")
		row.Name = text
		row.Size = UDim2.new(1, 0, 0, ROW_H)
		row.BackgroundColor3 = Color3.new(1, 1, 1)
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.LayoutOrder = layoutOrder
		row.ZIndex = 4
		row.Parent = rows
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = row

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Position = UDim2.fromOffset(10, 0)
		label.Size = UDim2.new(1, -28, 1, 0)
		label.BackgroundTransparency = 1
		label.Font = Theme.Get("Font")
		label.Text = text
		label.TextSize = Theme.Get("TextSize") - 1
		label.TextColor3 = Theme.Get("Text")
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 5
		label.Parent = row

		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.AnchorPoint = Vector2.new(1, 0.5)
		dot.Position = UDim2.new(1, -10, 0.5, 0)
		dot.Size = UDim2.fromOffset(6, 6)
		dot.BackgroundColor3 = Theme.Get("Accent")
		dot.BackgroundTransparency = 1
		dot.BorderSizePixel = 0
		dot.ZIndex = 5
		dot.Parent = row
		local dotCorner = Instance.new("UICorner")
		dotCorner.CornerRadius = UDim.new(1, 0)
		dotCorner.Parent = dot

		self._janitor:Add(row.MouseEnter:Connect(function()
			Animation.To(row, "Fast", { BackgroundTransparency = Theme.Get("HoverTransparency") })
		end))
		self._janitor:Add(row.MouseLeave:Connect(function()
			Animation.To(row, "Fast", { BackgroundTransparency = 1 })
		end))
		return row, label, dot
	end

	self._menuRows = {}
	for index, mode in ipairs(modes) do
		local row, label, dot = makeRow(mode, index)
		table.insert(self._menuRows, { Mode = mode, Label = label, Dot = dot })
		self._janitor:Add(row.MouseButton1Click:Connect(function()
			self:_closeMenu()
			self:SetValue(nil, mode)
		end))
	end

	-- a hairline with a 4px gap above and below it
	local holder = Instance.new("Frame")
	holder.Name = "Separator"
	holder.Size = UDim2.new(1, 0, 0, 9)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.LayoutOrder = 1000
	holder.ZIndex = 4
	holder.Parent = rows
	local separator = Instance.new("Frame")
	separator.Name = "Line"
	separator.AnchorPoint = Vector2.new(0.5, 0.5)
	separator.Position = UDim2.fromScale(0.5, 0.5)
	separator.Size = UDim2.new(1, -12, 0, 1)
	separator.BackgroundColor3 = Theme.Get("StrokeColor")
	separator.BackgroundTransparency = Theme.Get("DividerTransparency")
	separator.BorderSizePixel = 0
	separator.ZIndex = 4
	separator.Parent = holder

	local remove, removeLabel = makeRow("Remove", 1001)
	self._removeLabel = removeLabel
	self._janitor:Add(remove.MouseEnter:Connect(function()
		Animation.To(removeLabel, "Fast", { TextColor3 = Theme.Get("Danger") })
	end))
	self._janitor:Add(remove.MouseLeave:Connect(function()
		Animation.To(removeLabel, "Fast", { TextColor3 = Theme.Get("Text") })
	end))
	self._janitor:Add(remove.MouseButton1Click:Connect(function()
		self:_closeMenu()
		self:SetValue("None")
	end))
end

function KeyPicker:_outsidePress()
	if os.clock() - (self._openedAt or 0) < 0.15 or not self._inner then
		return false
	end
	return not inside(self._inner, self:_mouse(), 2)
end

function KeyPicker:_placeMenu()
	local gui, pill, menu = self._gui, self._pill, self._menu
	local screen = gui.AbsoluteSize
	local origin = gui.AbsolutePosition
	local width, height = MENU_W, menu.Size.Y.Offset - BLEED * 2
	local x = pill.AbsolutePosition.X + pill.AbsoluteSize.X - width
	local y = pill.AbsolutePosition.Y + pill.AbsoluteSize.Y + 4
	if y + height > origin.Y + screen.Y - 4 then
		y = pill.AbsolutePosition.Y - height - 4
	end
	x = math.clamp(x, origin.X + 4, math.max(origin.X + screen.X - width - 4, origin.X + 4))
	self._menuTarget = UDim2.fromOffset(x - origin.X - BLEED, y - origin.Y - BLEED)
end

function KeyPicker:_openContext()
	if self.Disabled or self._destroyed or openMenu == self then
		return
	end
	if Overlay.IsOpen() then
		return
	end
	local gui = self._pill:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui then
		return
	end
	if listening then
		listening:_stopListening()
	end
	self._gui = gui
	self:_ensureMenu()
	self:_refreshMenuRows()
	self:_placeMenu()

	openMenu = self
	self._menuOpen = true
	self._openedAt = os.clock()
	self._closeToken += 1
	Overlay.Set(self)
	Tooltip.Hide()

	local menu = self._menu
	self._blocker.Parent = gui
	self._blocker.Visible = true
	menu.Parent = gui
	menu.Visible = true
	local target = self._menuTarget
	Animation.Snap(menu, { Position = UDim2.new(target.X.Scale, target.X.Offset, target.Y.Scale, target.Y.Offset - 6), GroupTransparency = 1 })
	Animation.To(menu, OPEN_INFO, { Position = target, GroupTransparency = 0 })

	self._openJanitor:Add(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			self:_closeMenu()
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.MouseButton2 or kind == Enum.UserInputType.Touch then
			if self:_outsidePress() then
				self:_closeMenu()
			end
		end
	end))
end

function KeyPicker:_closeMenu()
	if not self._menuOpen then
		return
	end
	self._menuOpen = false
	if openMenu == self then
		openMenu = nil
	end
	-- cleared a moment later so the press that closed the menu cannot also reach whatever is underneath
	task.delay(0.1, function()
		Overlay.Clear(self)
	end)
	self._openJanitor:Cleanup()
	self._closeToken += 1
	local token = self._closeToken
	local menu = self._menu
	if self._blocker then
		self._blocker.Visible = false
	end
	if menu then
		local target = self._menuTarget
		Animation.To(menu, CLOSE_INFO, {
			GroupTransparency = 1,
			Position = UDim2.new(target.X.Scale, target.X.Offset, target.Y.Scale, target.Y.Offset - 4),
		}).Completed:Once(function()
			if token == self._closeToken and not self._menuOpen and menu.Parent then
				menu.Visible = false
			end
		end)
	end
end

-- Host and construction -------------------------------------------------------------------------------------------

-- The shared holder that surrounds the badges of one host up from the right.
local function holderFor(host, info)
	if host._keyHolder then
		return host._keyHolder
	end
	local holder = Instance.new("Frame")
	holder.Name = "KeyPickers"
	holder.AutomaticSize = Enum.AutomaticSize.X
	holder.Size = UDim2.fromOffset(0, PILL_H)
	holder.AnchorPoint = info.Top and Vector2.new(1, 0) or Vector2.new(1, 0.5)
	holder.Position = info.Top and UDim2.new(1, -info.Right, 0, info.TopOffset or 0) or UDim2.new(1, -info.Right, 0.5, 0)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.ZIndex = 8
	holder.Parent = info.Parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, GAP)
	layout.Parent = holder

	local function reserve()
		local width = layout.AbsoluteContentSize.X
		info.Reserve(width > 0 and width + 8 or 0)
	end
	holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(reserve)
	host._keyHolder = holder
	host._keyReserve = reserve
	return holder
end

-- host: a Toggle, Button or Label (anything with a _keyHost method).
-- _keyHost returns { Parent, Right, Top, TopOffset, Dim, Reserve }. Top puts the holder on the first line and TopOffset moves it down.
function KeyPicker.new(host, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a KeyPicker takes a configuration table, e.g. { Name = \"...\", Default = \"F\" }")
	assert(type(host) == "table" and type(host._keyHost) == "function", "Lucent: KeyPicker.new expects a Toggle, Button or Label to attach to")

	local self = setmetatable({}, KeyPicker)
	local info = host:_keyHost()
	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Host = host
	self.Name = name ~= nil and tostring(name) or "KeyPicker"
	self.SyncState = config.SyncState == true
	self.WaitForCallback = config.WaitForCallback == true
	self.Disabled = config.Disabled == true
	self.NoUI = config.NoUI == true
	self.Callback = config.Callback
	self.ChangedCallback = config.ChangedCallback
	self.Clicked = config.Clicked
	self.State = false
	self._janitor = Janitor.new()
	self._openJanitor = Janitor.new()
	self._closeToken = 0
	self.Changed = Signal.new() -- (key, mode, state), on every change of the key, the mode or the state
	self._destroyed = false
	self._hover = false
	self._held = false
	self._locked = false
	self._hostDim = 0

	-- the modes the menu contains
	local modes = {}
	local source = config.Modes
	if source ~= nil and type(source) ~= "table" then
		warn("Lucent: KeyPicker Modes must be a list such as { \"Always\", \"Toggle\", \"Hold\", \"Press\" }")
		source = nil
	end
	for _, entry in ipairs(source or DEFAULT_MODES) do
		local mode = parseMode(entry)
		if not mode then
			warn(("Lucent: KeyPicker ignored the unknown mode %q (use Toggle, Hold, Always or Press)"):format(tostring(entry)))
		elseif not table.find(modes, mode) then
			table.insert(modes, mode)
		end
	end
	if #modes == 0 then
		modes = table.clone(DEFAULT_MODES)
	end
	self.Modes = modes

	local mode = parseMode(config.Mode)
	if config.Mode ~= nil and not mode then
		warn(("Lucent: KeyPicker ignored the unknown Mode %q"):format(tostring(config.Mode)))
	end
	if mode and not table.find(modes, mode) then
		table.insert(modes, mode) -- a Mode you set is always listed, even when Modes doesn't list it
	end
	if not mode then
		mode = table.find(modes, "Toggle") and "Toggle" or modes[1]
	end
	self.Mode = mode

	local key = parseKey(config.Default)
	if not key then
		warn(("Lucent: KeyPicker ignored the unknown Default key %q"):format(tostring(config.Default)))
		key = "None"
	end
	self.Value = key

	self._blacklist = {}
	if type(config.Blacklist) == "table" then
		for _, entry in ipairs(config.Blacklist) do
			local parsed = parseKey(entry)
			if parsed and parsed ~= "None" then
				self._blacklist[parsed] = true
			end
		end
	end
	if self._blacklist[self.Value] then
		warn(("Lucent: KeyPicker Default %q is blacklisted; starting unbound"):format(self.Value))
		self.Value = "None"
	end

	-- the badge
	order += 1
	local holder = holderFor(host, info)
	local pill = Instance.new("TextButton")
	pill.Name = "KeyPicker"
	pill.Size = UDim2.fromOffset(MIN_W, PILL_H)
	pill.BackgroundColor3 = Theme.Get("GlassInsetColor")
	pill.BackgroundTransparency = Theme.Get("GlassInsetTransparency")
	pill.BorderSizePixel = 0
	pill.AutoButtonColor = false
	pill.Text = ""
	pill.LayoutOrder = order
	pill.ZIndex = 9
	pill.Active = true
	pill.Parent = holder
	self._pill = pill
	self.Instance = pill

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = pill
	-- the text lives in its own label so a gradient can wipe it without touching the badge
	local text = Instance.new("TextLabel")
	text.Name = "Key"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Theme.Get("Font")
	text.TextSize = Theme.Get("TextSize") - 2
	text.TextColor3 = Theme.Get("TextMuted")
	text.Text = ""
	text.ZIndex = 10
	text.Parent = pill
	self._text = text
	-- the unbound badge shows this instead of text (see _render)
	self._addIcon = self._janitor:Add(Icons.new(pill, {
		Icon = ADD_ICON,
		Name = "+",
		Size = ADD_SIZE,
		Color = Theme.Get("TextMuted"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Fallback = "none",
	}))
	self._addIcon.Root.ZIndex = 10
	self._addIcon:SetTransparency(1, "Instant")
	self._wipe = Instance.new("UIGradient")
	self._wipe.Enabled = false
	self._wipe.Parent = text
	self._wipeValue = Instance.new("NumberValue")
	self._wipeValue.Value = 1
	self._wipeToken = 0
	self._janitor:Add(self._wipeValue)
	self._janitor:Add(self._wipeValue.Changed:Connect(function(value)
		self:_applyWipe(value)
	end))
	self._stroke = Instance.new("UIStroke")
	self._stroke.Thickness = 1
	self._stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	self._stroke.Color = Theme.Get("Highlight")
	self._stroke.Transparency = 0.75
	self._stroke.Parent = pill

	local janitor = self._janitor
	janitor:Add(pill)
	janitor:Add(pill.MouseEnter:Connect(function()
		self._hover = true
		self:_render(true)
	end))
	janitor:Add(pill.MouseLeave:Connect(function()
		self._hover = false
		self:_render(true)
	end))
	janitor:Add(pill.MouseButton1Click:Connect(function()
		if self.Disabled or Overlay.IsOpen() then
			return
		end
		if os.clock() - (self._cancelledAt or 0) < 0.3 then
			return -- that click only ended the binding
		end
		task.spawn(safe, self.Clicked)
		if listening == self then
			self:_stopListening()
		else
			self:_startListening()
		end
	end))
	janitor:Add(pill.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_openContext()
		end
	end))
	janitor:Add(Tooltip.Attach(pill, function()
		if self.Disabled then
			return nil
		end
		return ("%s (%s)"):format(self.Name, self.Mode)
	end))

	-- follow the host: its dimming, its toggle state, its destruction
	local dimObject = info.Dim
	if dimObject then
		self._hostDim = dimObject.GroupTransparency
		janitor:Add(dimObject:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
			self._hostDim = dimObject.GroupTransparency
			self:_render(false)
		end))
	end
	if type(host.Changed) == "table" and type(host.SetState) == "function" then
		janitor:Add(host.Changed:Connect(function(state)
			if self.SyncState and self.Mode == "Toggle" and not self._destroyed then
				self:_setState(state == true, true)
			end
		end))
	end
	janitor:Add(info.Parent.Destroying:Connect(function()
		self:Destroy(true)
	end))
	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Font" then
			text.Font = value
			self:_fitWidth(self._shownText or "", false)
		elseif key == "TextSize" then
			text.TextSize = value - 2
			self:_fitWidth(self._shownText or "", false)
		else
			self:_render(true)
		end
	end))

	host._keyPickers = host._keyPickers or {}
	table.insert(host._keyPickers, self)

	-- the initial state
	if self.Mode == "Always" then
		self.State = true
	elseif self.Mode == "Toggle" and self:_isToggleHost() then
		self.State = host.Value == true
	end

	connectInput()
	KeybindMenu.Register(self)
	self:_render(false)
	self._built = true
	return self
end

-- Methods ---------------------------------------------------------------------------------------------------------

function KeyPicker:SetName(name)
	if self._destroyed then
		return
	end
	self.Name = name ~= nil and tostring(name) or "KeyPicker"
	KeybindMenu.Update()
	Tooltip.Refresh(self._pill)
end

-- Shows or hides the keybind in the Keybind Menu.
function KeyPicker:SetNoUI(noUI)
	if self._destroyed then
		return
	end
	self.NoUI = noUI == true
	KeybindMenu.Update()
end

function KeyPicker:SetDisabled(disabled)
	disabled = disabled == true
	if self._destroyed or self.Disabled == disabled then
		return
	end
	self.Disabled = disabled
	if disabled then
		self._held = false
		if listening == self then
			self:_stopListening()
		end
		self:_closeMenu()
	end
	self:_render(true)
	KeybindMenu.Update()
end

-- Sets the function that runs when the badge is clicked.
function KeyPicker:OnClick(callback)
	assert(callback == nil or type(callback) == "function", "Lucent: KeyPicker:OnClick expects a function")
	self.Clicked = callback
end

-- Sets the function that runs with (key, mode) when the binding changes. Returns a connection.
function KeyPicker:OnChanged(callback)
	assert(callback == nil or type(callback) == "function", "Lucent: KeyPicker:OnChanged expects a function")
	self.ChangedCallback = callback
end

-- Sets the function that runs with the state when it changes (Press mode: on every press).
function KeyPicker:SetCallback(callback)
	assert(callback == nil or type(callback) == "function", "Lucent: KeyPicker:SetCallback expects a function")
	self.Callback = callback
end

-- Destroys the keybind and removes it from the UI. (released: the host is already being destroyed.)
function KeyPicker:Destroy(released)
	if self._destroyed then
		return
	end
	self._destroyed = true
	self.Changed:Destroy()
	if listening == self then
		listening = nil
		releaseKeys()
	end
	if self._menuOpen then
		self._menuOpen = false
		if openMenu == self then
			openMenu = nil
		end
		Overlay.Clear(self)
	end
	self._closeToken += 1
	self._openJanitor:Cleanup()
	if self._menu then
		self._menu:Destroy()
	end
	KeybindMenu.Unregister(self)
	if #KeybindMenu.Pickers == 0 then
		disconnectInput()
	end

	local host = self.Host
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
	if self._ownsHost and not released then
		host:Destroy()
	end
end

-- Shared with Colorpicker: it's in the same holder, so a swatch and key badges share one row.
-- Anything in a holder is counted in host._keyPickers, which decides when the holder is removed.
KeyPicker.HolderFor = holderFor

function KeyPicker.NextOrder()
	order += 1
	return order
end

-- Standalone: a label row of its own with the keybind on its right.
KeyPicker.ParseKey = parseKey

function KeyPicker.Standalone(label, config)
	local picker = KeyPicker.new(label, config)
	picker._ownsHost = true
	picker.Label = label
	return picker
end

return KeyPicker
