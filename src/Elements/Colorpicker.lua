-- Colorpicker: a small color swatch that chains onto a Toggle or Label (or has a label row of its own) and opens a
-- floating dialog where the user picks a color - and, optionally, a transparency. Click the swatch to open the
-- dialog, double click it to toggle rainbow.
--
--	local toggle = tab:AddToggle({ Name = "Chams" })
--	local picker = toggle:AddColorpicker({
--		Default = Color3.new(1, 0, 0),
--		Title = "Chams color",
--		Transparency = 0,
--		Callback = function(color, transparency) print(color, transparency) end,
--	})
--	picker:OnChanged(function(color, transparency) print("changed", picker.Value, picker.Transparency) end)
--	picker:SetValue(Color3.fromRGB(0, 255, 140))
--	-- also: label:AddColorpicker(), tab:AddColorpicker() (its own label row),
--	-- or from anywhere: Colorpicker.new(host, config)
--
-- Config:
--	Default       the starting color (Color3)                                                    default Color3.new(1, 1, 1)
--	Title         text shown at the top of the dialog                                            default nil (no title)
--	Transparency  the starting transparency, 0 to 1. Giving 1 is what adds the                   default nil (no transparency)
--	              transparency slider; true also works and starts at 0. Without it,
--	              picker.Transparency is nil.
--	Resizable     whether the dialog has a grip in its corner to resize the dialog               default true
--	Callback      called with (color, transparency) whenever the color changes                   default function() end
--	Name          the text of the row (tab:AddColorpicker) and of the tooltip (Text also works)  default "Colorpicker"
--
-- Methods: SetValue(value, transparency, options), SetValueRGB(color, transparency, options),
-- SetValueHSV(hsv, transparency, options), SetRainbow(enabled), OnChanged(callback), Destroy().
-- picker.Value is the color (Color3), picker.Transparency the transparency (nil when there no transparency slider),
-- picker.Rainbow whether rainbow is on and picker.Changed a signal that fires (color, transparency) on every change.
--
-- SetValue takes a Color3, or HSV components ({ h, s, v }, { H = h, S = s, V = v } or a Vector3, each 0-1); SetValueRGB only
-- takes a Color3 and SetValueHSV only the HSV form. They run the callbacks when the color really changes; pass
-- { Callback = false } as the last argument to change it silently. Setting a color disables rainbow.
--
-- Rainbow: every picker with rainbow on takes its hue from one shared clock, so any number of them stay in sync.
-- Their saturation and brightness stay independent. A color that has none (white, gray, black) is brightened first, since
-- the hue would not show otherwise. Dragging the hue bar or typing a hex value disables rainbow. Disabling rainbow leaves
-- the color where it stopped, unless CreateNavigation({ RainbowRestoreColor = true }).
local import = ...
local Theme = import("Systems/Theme")
local Depth = import("Systems/Effects/Depth")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Services = import("Systems/Services")
local Glass = import("Systems/Glass")
local Tooltip = import("Systems/Tooltip")
local Overlay = import("Systems/Overlay")
local Signal = import("Systems/Signal")
local Textures = import("Assets/Textures")
local KeyPicker = import("Systems/Lazy")(import, "Elements/KeyPicker") -- the swatch shares its badge holder

local UserInputService = Services.UserInputService
local RunService = Services.RunService
local GuiService = Services.GuiService

local Colorpicker = {}
Colorpicker.__index = Colorpicker

local SWATCH_W, SWATCH_H = 30, 20
local MENU_Z = 2147482000
local BLEED = 3 -- room around the dialog so strokes and the fade are not clipped
local PAD = 10
local GAP = 8
local HUE_W = 16
local BAR_H = 16 -- the transparency slider
local FOOTER_H = 24
local TITLE_H = 20
local GRIP = 14
local PREVIEW_W = 44
local BODY_DEFAULT, BODY_MIN = 116, 70 -- height of the color square
local WIDTH_DEFAULT, WIDTH_MIN, WIDTH_MAX, HEIGHT_MAX = 224, 176, 480, 520
local CHECKER_TILE = 10 -- pixels of one tile of the checkerboard image
local DOUBLE_CLICK = 0.35 -- seconds between the two clicks that toggle rainbow
local RAINBOW_PERIOD = 6 -- seconds for the hue to go all the way round
local OPEN_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local CLOSE_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local openPicker = nil -- the picker whose dialog is open

-- When true, a picker whose rainbow is disabled goes back to its Default color instead of
-- keeping the color the rainbow stopped on. Set by CreateNavigation({ RainbowRestoreColor = true }).
Colorpicker.ResetOnRainbowOff = false

-- Helpers ---------------------------------------------------------------------------------------------------------

local function clamp01(number)
	return math.clamp(number, 0, 1)
end

local function safe(callback, ...)
	if type(callback) ~= "function" then
		return
	end
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Lucent] Colorpicker callback error: " .. tostring(err))
	end
end

local function toHex(color)
	return ("#%02X%02X%02X"):format(math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255))
end

-- "#FF8800", "ff8800", "#f80" -> Color3, or nil when it's not a color.
local function parseHex(text)
	if type(text) ~= "string" then
		return nil
	end
	local hex = text:gsub("%s+", ""):gsub("^#", ""):gsub("^0[xX]", "")
	if #hex == 3 then
		hex = hex:gsub(".", "%0%0")
	end
	if not hex:match("^%x%x%x%x%x%x$") then
		return nil
	end
	return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end

-- "255, 136, 0", "255 136 0", "255/136/0", "rgb(255, 136, 0)", "Color3.fromRGB(255, 136, 0)" -> Color3, or nil when it's not
-- exactly three numbers. Each value is rounded and clamped to 0-255.
local function parseRGB(text)
	if type(text) ~= "string" then
		return nil
	end
	local body = text:lower():gsub("[%w%.]*%(", " "):gsub("%)", " ")
	local values = {}
	for token in body:gmatch("[^%s,;/]+") do
		if not token:match("^%d+%.?%d*$") then
			return nil
		end
		values[#values + 1] = math.clamp(math.round(tonumber(token) or 0), 0, 255)
	end
	if #values ~= 3 then
		return nil
	end
	return Color3.fromRGB(values[1], values[2], values[3])
end

-- Whatever the hex box accepts: R, G, B numbers or a hex code.
local function parseColorText(text)
	return parseRGB(text) or parseHex(text)
end

-- { h, s, v } / { H =, S =, V = } / Vector3 -> h, s, v (each clamped to 0-1), or nil.
local function parseHSV(value)
	local h, s, v
	if typeof(value) == "Vector3" then
		h, s, v = value.X, value.Y, value.Z
	elseif type(value) == "table" then
		h = value.H or value.h or value.Hue or value[1]
		s = value.S or value.s or value.Saturation or value[2]
		v = value.V or value.v or value.Value or value.Brightness or value[3]
	end
	if type(h) ~= "number" or type(s) ~= "number" or type(v) ~= "number" then
		return nil
	end
	return clamp01(h), clamp01(s), clamp01(v)
end

local function inside(object, point, margin)
	margin = margin or 0
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return point.X >= position.X - margin and point.X <= position.X + size.X + margin
		and point.Y >= position.Y - margin and point.Y <= position.Y + size.Y + margin
end

-- Where the pointer is, in the space of AbsolutePosition. A mouse press is calibrated against the object it
-- hit so a press on an object is inside it, which shows what space is the right one (see calibrate).
local spaceOffset = Vector2.new(0, 0)

local function basePointer(input, gui)
	local inset = GuiService:GetGuiInset()
	local point
	if input.UserInputType == Enum.UserInputType.Touch then
		point = Vector2.new(input.Position.X, input.Position.Y) + inset -- touch positions leave out the top bar
	else
		point = UserInputService:GetMouseLocation()
	end
	if gui and not gui.IgnoreGuiInset then
		point -= inset
	end
	return point
end

local function pointer(input, gui)
	local point = basePointer(input, gui)
	if input.UserInputType == Enum.UserInputType.Touch then
		return point
	end
	return point + spaceOffset
end

-- Called when a mouse press lands on object: keeps the pointer space that puts the press inside it. The space that worked
-- last time is tried first, then the plain mouse location, then input.Position with and without the inset.
local function calibrate(input, object, gui)
	if input.UserInputType == Enum.UserInputType.Touch then
		return
	end
	local inset = GuiService:GetGuiInset()
	local base = basePointer(input, gui)
	local raw = Vector2.new(input.Position.X, input.Position.Y)
	local candidates = { spaceOffset, Vector2.new(0, 0), raw - base, raw + inset - base }
	for _, offset in ipairs(candidates) do
		if inside(object, base + offset) then
			spaceOffset = offset
			return
		end
	end
end

local function isPress(input)
	local kind = input.UserInputType
	return kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
end

-- A rounded preview of a color: the checkerboard below it shows through whatever transparency the color has.
-- Returns the group and the colored fill.
local function newPreview(parent, name, radius)
	local group = Instance.new("CanvasGroup")
	group.Name = name
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = group

	local checker = Instance.new("ImageLabel")
	checker.Name = "Checkerboard"
	checker.Size = UDim2.fromScale(1, 1)
	checker.BackgroundColor3 = Color3.new(1, 1, 1) -- plain white until the image has loaded
	checker.BorderSizePixel = 0
	checker.ScaleType = Enum.ScaleType.Tile
	checker.TileSize = UDim2.fromOffset(CHECKER_TILE, CHECKER_TILE)
	checker.ZIndex = 1
	checker.Parent = group
	Textures.Apply(checker, "lucent_transparency.png") -- without the image the preview just sits on white

	local fill = Instance.new("Frame")
	fill.Name = "Color"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = group
	return group, fill
end

-- Rainbow ---------------------------------------------------------------------------------------------------------

-- One clock and one connection for every picker: they all read the same hue in the same frame, so they cannot drift apart.
local rainbows = {}
local rainbowConnection = nil

local function rainbowHue()
	return (os.clock() / RAINBOW_PERIOD) % 1
end

local function startRainbow()
	if rainbowConnection then
		return
	end
	rainbowConnection = RunService.Heartbeat:Connect(function()
		local hue = rainbowHue()
		for _, picker in ipairs(table.clone(rainbows)) do
			picker:_rainbowStep(hue)
		end
	end)
end

local function stopRainbow()
	if rainbowConnection and #rainbows == 0 then
		rainbowConnection:Disconnect()
		rainbowConnection = nil
	end
end

-- Color -----------------------------------------------------------------------------------------------------------

-- Takes the hue, saturation, brightness and transparency the picker holds and brings picker.Value, the swatch and the
-- dialog up to date. exact: use this Color3 as the value instead of one worked out from the HSV (no rounding drift).
function Colorpicker:_update(fire, exact)
	if self._destroyed then
		return
	end
	local value = exact or Color3.fromHSV(self._h, self._s, self._v)
	local changed = value ~= self.Value or self._t ~= self.Transparency
	self.Value = value
	self.Transparency = self._t
	self:_renderColor()
	if fire and changed then
		self.Changed:Fire(value, self._t)
		task.spawn(safe, self.Callback, value, self._t)
	end
end

function Colorpicker:_renderColor()
	local fill = self._swatchFill
	if fill then
		fill.BackgroundColor3 = self.Value
		fill.BackgroundTransparency = self._t or 0
	end
	if self._menuOpen then
		self:_renderMenu()
	end
end

-- A fully transparent color cannot be seen, so there is nothing to choose: while the transparency is 1 the color square and the
-- hue bar fade away and the dialog shrinks to what is left (the transparency bar, the preview and the hex box). Both come back as
-- soon as the transparency is less than 1.
function Colorpicker:_syncSelector(animate)
	local selector = self._selector
	if not selector then
		return
	end
	local shown = not (self._alpha and (self._t or 0) >= 1)
	if self._selectorShown == shown then
		return
	end
	self._selectorShown = shown
	self:_moveHeight(animate)
	self._selectorToken = (self._selectorToken or 0) + 1
	local token = self._selectorToken
	if shown then
		selector.Visible = true
		if animate then
			Animation.To(selector, "Fast", { GroupTransparency = 0 })
		else
			Animation.Snap(selector, { GroupTransparency = 0 })
		end
	elseif animate then
		Animation.To(selector, "Fast", { GroupTransparency = 1 }).Completed:Once(function()
			if token == self._selectorToken and not self._selectorShown and not self._destroyed then
				selector.Visible = false
			end
		end)
	else
		Animation.Snap(selector, { GroupTransparency = 1 })
		selector.Visible = false
	end
end

function Colorpicker:_renderMenu()
	if not self._sv then
		return
	end
	self:_syncSelector(true)
	local value, t = self.Value, self._t or 0
	self._sv.BackgroundColor3 = Color3.fromHSV(self._h, 1, 1)
	self._svCursor.Position = UDim2.fromScale(self._s, 1 - self._v)
	self._hueMarker.Position = UDim2.fromScale(0.5, self._h)
	if self._alphaOverlay then
		self._alphaOverlay.BackgroundColor3 = value
		self._alphaMarker.Position = UDim2.fromScale(t, 0.5)
	end
	self._previewFill.BackgroundColor3 = value
	self._previewFill.BackgroundTransparency = t
	if not self._hex:IsFocused() then
		self._hex.Text = toHex(value)
	end
end

-- Moves the swatch to the look of its current state.
function Colorpicker:_renderSwatch(animate)
	local swatch = self._swatch
	if not swatch or self._destroyed then
		return
	end
	local lit = self._menuOpen or self.Rainbow
	local goal = { GroupTransparency = self._hostDim or 0 }
	local strokeGoal = {
		Color = lit and Theme.Get("Accent") or Theme.Get("Highlight"),
		Transparency = lit and 0.3 or (self._hover and 0.45 or 0.75),
	}
	if animate == false then
		Animation.Snap(swatch, goal)
		Animation.Snap(self._stroke, strokeGoal)
	else
		Animation.To(swatch, "Fast", goal)
		Animation.To(self._stroke, "Fast", strokeGoal)
	end
end

-- Called every frame while rainbow is on: the shared hue replaces this picker's own.
function Colorpicker:_rainbowStep(hue)
	if self._destroyed then
		return
	end
	self._h = hue
	self:_update(true)
end

-- Puts the color back to the one the picker was created with.
function Colorpicker:_resetColor()
	local default = self._default
	self._h, self._s, self._v = default:ToHSV()
	self:_update(true, default)
end

-- mayReset: when rainbow goes off, give the color back its default if Colorpicker.ResetOnRainbowOff is set. Only a plain
-- "rainbow off" resets; choosing a color (hue bar, hex, SetValue) ends the rainbow without it, as that color is what you asked for.
function Colorpicker:_setRainbow(enabled, mayReset)
	enabled = enabled == true
	if self._destroyed or self.Rainbow == enabled then
		return
	end
	self.Rainbow = enabled
	if enabled then
		-- a hue needs something to color
		if self._s < 0.25 then
			self._s = 1
		end
		if self._v < 0.25 then
			self._v = 1
		end
		table.insert(rainbows, self)
		startRainbow()
		self:_rainbowStep(rainbowHue()) -- already in step before the next frame
	else
		local index = table.find(rainbows, self)
		if index then
			table.remove(rainbows, index)
		end
		stopRainbow()
		if mayReset and Colorpicker.ResetOnRainbowOff then
			self:_resetColor()
		end
	end
	self:_renderSwatch(true)
	Tooltip.Refresh(self._swatch)
end

-- Switches rainbow on or off. Also what a double click on the swatch does.
function Colorpicker:SetRainbow(enabled)
	self:_setRainbow(enabled, true)
end

-- Setting values ----------------------------------------------------------------------------------------------------

local function shouldFire(options)
	return not (type(options) == "table" and options.Callback == false)
end

-- (color, { Callback = false }) is accepted as well as (color, transparency, { Callback = false }).
local function splitOptions(transparency, options)
	if type(transparency) == "table" and options == nil then
		return nil, transparency
	end
	return transparency, options
end

-- Sets the color from a Color3. Rainbow is switched off: the color asked for is the color you get.
function Colorpicker:SetValueRGB(color, transparency, options)
	if self._destroyed then
		return
	end
	transparency, options = splitOptions(transparency, options)
	if typeof(color) ~= "Color3" then
		warn("Lucent: Colorpicker:SetValueRGB expects a Color3, got " .. typeof(color))
		return
	end
	self:_setRainbow(false, false)
	local h, s, v = color:ToHSV()
	-- gray and black have no hue (and black no saturation) of their own: keep what the picker had
	if v == 0 then
		h, s = self._h, self._s
	elseif s == 0 then
		h = self._h
	end
	self._h, self._s, self._v = h, s, v
	if transparency ~= nil and self._alpha then
		self._t = clamp01(tonumber(transparency) or 0)
	end
	self:_update(shouldFire(options), color)
end

-- Sets the color from HSV components: { h, s, v }, { H = h, S = s, V = v } or a Vector3, each 0-1.
function Colorpicker:SetValueHSV(hsv, transparency, options)
	if self._destroyed then
		return
	end
	transparency, options = splitOptions(transparency, options)
	local h, s, v = parseHSV(hsv)
	if not h then
		warn("Lucent: Colorpicker:SetValueHSV expects { h, s, v } (or { H =, S =, V = } or a Vector3) with numbers from 0 to 1")
		return
	end
	self:_setRainbow(false, false)
	self._h, self._s, self._v = h, s, v
	if transparency ~= nil and self._alpha then
		self._t = clamp01(tonumber(transparency) or 0)
	end
	self:_update(shouldFire(options))
end

-- Sets the color from a Color3 or from HSV components, whichever you hand it.
function Colorpicker:SetValue(value, transparency, options)
	if typeof(value) == "Color3" then
		self:SetValueRGB(value, transparency, options)
	else
		self:SetValueHSV(value, transparency, options)
	end
end

-- Sets the function that runs with (color, transparency) when the color changes. Unlike the Callback setting you can add
-- as many as you like. Returns a connection you can Disconnect.
function Colorpicker:OnChanged(callback)
	assert(type(callback) == "function", "Lucent: Colorpicker:OnChanged expects a function")
	return self.Changed:Connect(function(...)
		safe(callback, ...)
	end)
end

-- Dialog layout -----------------------------------------------------------------------------------------------------

function Colorpicker:_titleBlock()
	return self.Title and (TITLE_H + GAP) or 0
end

function Colorpicker:_alphaBlock()
	return self._alpha and (BAR_H + GAP) or 0
end

-- The height of a dialog whose color square is `body` pixels tall.
function Colorpicker:_heightFor(body)
	return PAD + self:_titleBlock() + body + self:_alphaBlock() + GAP + FOOTER_H + PAD
end

-- Puts every part of the dialog where it belongs for the current size. Runs on creation and while resizing.
function Colorpicker:_layout()
	local width, height = self._size.X, self._heightNow
	local contentW = width - PAD * 2
	local y = PAD

	if self._title then
		self._title.Position = UDim2.fromOffset(PAD, y)
		self._title.Size = UDim2.fromOffset(contentW, TITLE_H)
		y += TITLE_H + GAP
	end

	local footerY = height - PAD - FOOTER_H
	local bodyBottom = footerY - GAP
	if self._alpha then
		local barY = bodyBottom - BAR_H
		self._alphaBar.Position = UDim2.fromOffset(PAD, barY)
		self._alphaBar.Size = UDim2.fromOffset(contentW, BAR_H)
		bodyBottom = barY - GAP
	end

	local bodyH = math.max(bodyBottom - y, 1) -- (the dialog is never smaller than BODY_MIN unless the selector is going away)
	self._sv.Position = UDim2.fromOffset(PAD, y)
	self._sv.Size = UDim2.fromOffset(contentW - HUE_W - GAP, bodyH)
	self._hue.Position = UDim2.fromOffset(width - PAD - HUE_W, y)
	self._hue.Size = UDim2.fromOffset(HUE_W, bodyH)

	self._preview.Position = UDim2.fromOffset(PAD, footerY)
	self._preview.Size = UDim2.fromOffset(PREVIEW_W, FOOTER_H)
	local hexWidth = contentW - PREVIEW_W - GAP - (self.Resizable and GRIP - 2 or 0)
	self._hexBox.Position = UDim2.fromOffset(PAD + PREVIEW_W + GAP, footerY)
	self._hexBox.Size = UDim2.fromOffset(math.max(hexWidth, 30), FOOTER_H)

	if self._grip then
		self._grip.Position = UDim2.fromOffset(width - GRIP - 3, height - GRIP - 3)
	end
end

function Colorpicker:_applySize()
	local width, height = self._size.X, self._heightNow
	self._menu.Size = UDim2.fromOffset(width + BLEED * 2, height + BLEED * 2)
	self._inner.Size = UDim2.fromOffset(width, height)
	if self._anchorBottom and self._menuOpen then
		-- a dialog that opened above its swatch keeps its bottom edge next to it as the height changes
		self._menuY = self._menuBottom - height
		self._menuTarget = UDim2.fromOffset(self._menuX - BLEED, self._menuY - BLEED)
		Animation.Snap(self._menu, { Position = self._menuTarget })
	end
	self:_layout()
end

-- The height of the dialog without the color square and the hue bar: just the transparency bar, the preview and the hex box.
function Colorpicker:_collapsedHeight()
	return PAD + self:_titleBlock() + BAR_H + GAP + FOOTER_H + PAD
end

function Colorpicker:_snapHeight(height)
	Animation.Snap(self._heightValue, { Value = height })
	self._heightNow = height
	self:_applySize()
end

-- Brings the height of the dialog to what the selector needs: its full size, or the collapsed one while the selector is away.
function Colorpicker:_moveHeight(animate)
	local target = self._selectorShown == false and self:_collapsedHeight() or self._size.Y
	if animate then
		Animation.To(self._heightValue, "Smooth", { Value = target })
	else
		self:_snapHeight(target)
	end
end

-- Dragging ----------------------------------------------------------------------------------------------------------

function Colorpicker:_stopDrag()
	local connections = self._dragConnections
	if not connections then
		return
	end
	self._dragConnections = nil
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
end

-- Calls move(pointer) now and whenever the pointer moves, until the button or finger is released.
function Colorpicker:_drag(input, move)
	if self._dragConnections or self._destroyed then
		return
	end
	if self._hex:IsFocused() then
		self._hex:ReleaseFocus()
	end
	self._dragConnections = {
		UserInputService.InputChanged:Connect(function(changed)
			local kind = changed.UserInputType
			if kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Touch then
				move(pointer(changed, self._gui))
			end
		end),
		UserInputService.InputEnded:Connect(function(ended)
			if isPress(ended) then
				self:_stopDrag()
			end
		end),
	}
	move(pointer(input, self._gui))
end

function Colorpicker:_pickSV(point)
	local sv = self._sv
	local size = sv.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	self._s = clamp01((point.X - sv.AbsolutePosition.X) / size.X)
	self._v = 1 - clamp01((point.Y - sv.AbsolutePosition.Y) / size.Y)
	self:_update(true)
end

function Colorpicker:_pickHue(point)
	local hue = self._hue
	local size = hue.AbsoluteSize
	if size.Y <= 0 then
		return
	end
	if self.Rainbow then
		self:_setRainbow(false, false) -- choosing a hue by hand ends the rainbow
	end
	self._h = clamp01((point.Y - hue.AbsolutePosition.Y) / size.Y)
	self:_update(true)
end

function Colorpicker:_pickAlpha(point)
	local bar = self._alphaBar
	local size = bar.AbsoluteSize
	if size.X <= 0 then
		return
	end
	self._t = clamp01((point.X - bar.AbsolutePosition.X) / size.X)
	self:_update(true)
end

-- Resizing: the dialog keeps its top left corner and follows the pointer with its bottom right one.
function Colorpicker:_beginResize(input)
	if not self.Resizable or self._dragConnections then
		return
	end
	local startPointer = pointer(input, self._gui)
	local startSize = self._size
	local screen = self._gui.AbsoluteSize
	local origin = self._gui.AbsolutePosition
	local minHeight = self:_heightFor(BODY_MIN)
	local maxWidth = math.min(WIDTH_MAX, origin.X + screen.X - self._menuX - 4)
	local maxHeight = math.min(HEIGHT_MAX, origin.Y + screen.Y - self._menuY - 4)

	self:_drag(input, function(point)
		local delta = point - startPointer
		local collapsed = self._selectorShown == false -- then only the width can change
		self._size = Vector2.new(
			math.clamp(startSize.X + delta.X, WIDTH_MIN, math.max(maxWidth, WIDTH_MIN)),
			collapsed and startSize.Y or math.clamp(startSize.Y + delta.Y, minHeight, math.max(maxHeight, minHeight))
		)
		if collapsed then
			self:_applySize()
		else
			self:_snapHeight(self._size.Y)
		end
		self:_renderMenu()
	end)
end

-- Dialog ------------------------------------------------------------------------------------------------------------

function Colorpicker:_applyHex()
	local color = parseColorText(self._hex.Text)
	-- only a hex that really differs counts: leaving the box untouched must not end the rainbow or round the color
	if color and toHex(color) ~= toHex(self.Value) then
		self:SetValueRGB(color)
	end
	self._hex.Text = toHex(self.Value) -- shows the color that took, or puts the old one back
end

function Colorpicker:_ensureMenu()
	if self._menu then
		return
	end
	local janitor = self._janitor
	self._size = Vector2.new(WIDTH_DEFAULT, self:_heightFor(BODY_DEFAULT)) -- the size the user sees (and resizes) when the selector is there
	self._heightNow = self._size.Y -- the height at this moment: it glides when the selector goes away or comes back
	local heightValue = Instance.new("NumberValue")
	heightValue.Value = self._heightNow
	janitor:Add(heightValue)
	janitor:Add(heightValue.Changed:Connect(function(value)
		self._heightNow = value
		self:_applySize()
	end))
	self._heightValue = heightValue

	local menu = Instance.new("CanvasGroup")
	menu.Name = "ColorpickerMenu"
	menu.BackgroundTransparency = 1
	menu.BorderSizePixel = 0
	menu.GroupTransparency = 1
	menu.Visible = false
	menu.ZIndex = MENU_Z
	menu.Active = false
	janitor:Add(menu) -- self._menu is only set once the dialog is complete, so a failed build is retried next time

	local inner = Instance.new("Frame")
	inner.Name = "Inner"
	inner.Position = UDim2.fromOffset(BLEED, BLEED)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Active = true
	inner.Parent = menu
	self._inner = inner

	-- a press anywhere else closes the dialog and goes no further
	local blocker = Instance.new("TextButton")
	blocker.Name = "ColorpickerBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.BorderSizePixel = 0
	blocker.AutoButtonColor = false
	blocker.Text = ""
	blocker.Active = true
	blocker.Visible = false
	blocker.ZIndex = MENU_Z - 1
	janitor:Add(blocker)
	self._blocker = blocker
	janitor:Add(blocker.InputBegan:Connect(function(input)
		self:_blockerPress(input)
	end))

	local backing = Instance.new("Frame")
	backing.Name = "Backing"
	backing.Size = UDim2.fromScale(1, 1)
	backing.BackgroundColor3 = Theme.Get("Surface")
	backing.BackgroundTransparency = 0.08
	backing.BorderSizePixel = 0
	backing.ZIndex = 1
	backing.Parent = inner
	self._backing = backing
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
	janitor:Add(Glass.Apply(body, { Kind = "Raised" }))
	Depth.Apply(body, "Surface")

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ZIndex = 3
	content.Parent = inner

	-- title
	if self.Title then
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.FontFace = Theme.Get("FontBold")
		title.Text = self.Title
		title.TextSize = Theme.Get("TextSize") - 1
		title.TextColor3 = Theme.Get("Text")
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.ZIndex = 4
		title.Parent = content
		self._title = title
	end

	-- the color square and the hue bar share a container, so they can be faded away together (see _syncSelector)
	local selector = Instance.new("CanvasGroup")
	selector.Name = "Selector"
	selector.Size = UDim2.fromScale(1, 1)
	selector.BackgroundTransparency = 1
	selector.BorderSizePixel = 0
	selector.Active = false
	selector.ZIndex = 4
	selector.Parent = content
	self._selector = selector

	-- saturation (left to right) and brightness (bottom to top): the hue color with two gradient layers over it, white fading out
	-- to the right and black fading in toward the bottom. Gradients, not an image, so the square never depends on a download.
	local sv = Instance.new("Frame")
	sv.Name = "Saturation"
	sv.BackgroundColor3 = Color3.new(1, 0, 0)
	sv.BorderSizePixel = 0
	sv.Active = true
	sv.ZIndex = 4
	sv.Parent = selector
	self._sv = sv
	local function layer(name, color, rotation, from, to)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.ZIndex = 4
		frame.Parent = sv
		local frameCorner = Instance.new("UICorner")
		frameCorner.CornerRadius = UDim.new(0, 6)
		frameCorner.Parent = frame
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = rotation
		gradient.Transparency = NumberSequence.new(from, to)
		gradient.Parent = frame
	end
	layer("White", Color3.new(1, 1, 1), 0, 0, 1) -- saturation: white on the left, fading out to the right
	layer("Black", Color3.new(0, 0, 0), 90, 1, 0) -- brightness: clear on top, black at the bottom
	local svCorner = Instance.new("UICorner")
	svCorner.CornerRadius = UDim.new(0, 6)
	svCorner.Parent = sv
	local svStroke = Instance.new("UIStroke")
	svStroke.Thickness = 1
	svStroke.Color = Theme.Get("Highlight")
	svStroke.Transparency = 0.8
	svStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	svStroke.Parent = sv

	local svCursor = Instance.new("Frame")
	svCursor.Name = "Cursor"
	svCursor.AnchorPoint = Vector2.new(0.5, 0.5)
	svCursor.Size = UDim2.fromOffset(14, 14)
	svCursor.BackgroundTransparency = 1
	svCursor.BorderSizePixel = 0
	svCursor.Active = false
	svCursor.ZIndex = 5
	svCursor.Parent = sv
	local cursorOuter = Instance.new("UICorner")
	cursorOuter.CornerRadius = UDim.new(1, 0)
	cursorOuter.Parent = svCursor
	local cursorShadow = Instance.new("UIStroke")
	cursorShadow.Thickness = 1
	cursorShadow.Color = Color3.new(0, 0, 0)
	cursorShadow.Transparency = 0.5
	cursorShadow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	cursorShadow.Parent = svCursor
	local cursorRing = Instance.new("Frame")
	cursorRing.Name = "Ring"
	cursorRing.AnchorPoint = Vector2.new(0.5, 0.5)
	cursorRing.Position = UDim2.fromScale(0.5, 0.5)
	cursorRing.Size = UDim2.fromOffset(10, 10)
	cursorRing.BackgroundTransparency = 1
	cursorRing.BorderSizePixel = 0
	cursorRing.Active = false
	cursorRing.ZIndex = 6
	cursorRing.Parent = svCursor
	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = cursorRing
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Thickness = 2
	ringStroke.Color = Color3.new(1, 1, 1)
	ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ringStroke.Parent = cursorRing
	self._svCursor = svCursor

	-- hue
	local hue = Instance.new("Frame")
	hue.Name = "Hue"
	hue.BackgroundColor3 = Color3.new(1, 1, 1)
	hue.BorderSizePixel = 0
	hue.Active = true
	hue.ZIndex = 4
	hue.Parent = selector
	self._hue = hue
	local hueCorner = Instance.new("UICorner")
	hueCorner.CornerRadius = UDim.new(0, 6)
	hueCorner.Parent = hue
	local stops = {}
	for step = 0, 6 do
		table.insert(stops, ColorSequenceKeypoint.new(step / 6, Color3.fromHSV(step / 6, 1, 1)))
	end
	local hueGradient = Instance.new("UIGradient")
	hueGradient.Rotation = 90 -- from the top down
	hueGradient.Color = ColorSequence.new(stops)
	hueGradient.Parent = hue
	local hueMarker = Instance.new("Frame")
	hueMarker.Name = "Marker"
	hueMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	hueMarker.Size = UDim2.new(1, 4, 0, 4)
	hueMarker.BackgroundColor3 = Color3.new(1, 1, 1)
	hueMarker.BorderSizePixel = 0
	hueMarker.Active = false
	hueMarker.ZIndex = 5
	hueMarker.Parent = hue
	local hueMarkerCorner = Instance.new("UICorner")
	hueMarkerCorner.CornerRadius = UDim.new(0, 2)
	hueMarkerCorner.Parent = hueMarker
	local hueMarkerStroke = Instance.new("UIStroke")
	hueMarkerStroke.Thickness = 1
	hueMarkerStroke.Color = Color3.new(0, 0, 0)
	hueMarkerStroke.Transparency = 0.5
	hueMarkerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hueMarkerStroke.Parent = hueMarker
	self._hueMarker = hueMarker

	-- transparency: solid on the left, invisible on the right, over the checkerboard
	if self._alpha then
		local bar = Instance.new("Frame")
		bar.Name = "Transparency"
		bar.BackgroundTransparency = 1
		bar.BorderSizePixel = 0
		bar.Active = true
		bar.ZIndex = 4
		bar.Parent = content
		self._alphaBar = bar

		local group, overlay = newPreview(bar, "Track", 6)
		group.Size = UDim2.fromScale(1, 1)
		group.Active = false
		overlay.BackgroundTransparency = 0
		local alphaGradient = Instance.new("UIGradient")
		alphaGradient.Transparency = NumberSequence.new(0, 1)
		alphaGradient.Parent = overlay
		self._alphaOverlay = overlay

		local marker = Instance.new("Frame")
		marker.Name = "Marker"
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Position = UDim2.fromScale(0, 0.5)
		marker.Size = UDim2.new(0, 4, 1, 4)
		marker.BackgroundColor3 = Color3.new(1, 1, 1)
		marker.BorderSizePixel = 0
		marker.Active = false
		marker.ZIndex = 5
		marker.Parent = bar
		local markerCorner = Instance.new("UICorner")
		markerCorner.CornerRadius = UDim.new(0, 2)
		markerCorner.Parent = marker
		local markerStroke = Instance.new("UIStroke")
		markerStroke.Thickness = 1
		markerStroke.Color = Color3.new(0, 0, 0)
		markerStroke.Transparency = 0.5
		markerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		markerStroke.Parent = marker
		self._alphaMarker = marker

		janitor:Add(bar.InputBegan:Connect(function(input)
			if isPress(input) then
				calibrate(input, bar, self._gui)
				self:_drag(input, function(point)
					self:_pickAlpha(point)
				end)
			end
		end))
	end

	-- the chosen color, and a box to type it
	local preview, previewFill = newPreview(content, "Preview", 6)
	preview.ZIndex = 4
	self._preview, self._previewFill = preview, previewFill
	local previewStroke = Instance.new("UIStroke")
	previewStroke.Thickness = 1
	previewStroke.Color = Theme.Get("Highlight")
	previewStroke.Transparency = 0.75
	previewStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	previewStroke.Parent = preview

	local hexBox = Instance.new("Frame")
	hexBox.Name = "HexBox"
	hexBox.BorderSizePixel = 0
	hexBox.ZIndex = 4
	hexBox.Parent = content
	self._hexBox = hexBox
	local hexCorner = Instance.new("UICorner")
	hexCorner.CornerRadius = UDim.new(0, 6)
	hexCorner.Parent = hexBox
	janitor:Add(Glass.Apply(hexBox, { Kind = "Inset" }))
	local hex = Instance.new("TextBox")
	hex.Name = "Hex"
	hex.Size = UDim2.fromScale(1, 1)
	hex.BackgroundTransparency = 1
	hex.BorderSizePixel = 0
	hex.ClearTextOnFocus = false
	hex.FontFace = Theme.Get("Font")
	hex.TextSize = Theme.Get("TextSize") - 1
	hex.TextColor3 = Theme.Get("Text")
	hex.PlaceholderText = "#HEX or R, G, B"
	hex.PlaceholderColor3 = Theme.Get("TextMuted")
	hex.TextXAlignment = Enum.TextXAlignment.Center
	hex.Text = toHex(self.Value)
	hex.ZIndex = 6
	hex.Parent = hexBox
	self._hex = hex
	janitor:Add(hex.FocusLost:Connect(function()
		self:_applyHex()
	end))

	-- the grip in the corner
	if self.Resizable then
		local grip = Instance.new("Frame")
		grip.Name = "ResizeGrip"
		grip.Size = UDim2.fromOffset(GRIP, GRIP)
		grip.BackgroundTransparency = 1
		grip.BorderSizePixel = 0
		grip.Active = true
		grip.ZIndex = 8
		grip.Parent = content
		self._grip = grip
		for _, dot in ipairs({ { 10, 2 }, { 6, 6 }, { 10, 6 }, { 2, 10 }, { 6, 10 }, { 10, 10 } }) do
			local mark = Instance.new("Frame")
			mark.Name = "Dot"
			mark.Position = UDim2.fromOffset(dot[1], dot[2])
			mark.Size = UDim2.fromOffset(2, 2)
			mark.BackgroundColor3 = Theme.Get("TextMuted")
			mark.BackgroundTransparency = 0.35
			mark.BorderSizePixel = 0
			mark.Active = false
			mark.ZIndex = 9
			mark.Parent = grip
			local markCorner = Instance.new("UICorner")
			markCorner.CornerRadius = UDim.new(1, 0)
			markCorner.Parent = mark
		end
		janitor:Add(grip.InputBegan:Connect(function(input)
			if isPress(input) then
				calibrate(input, grip, self._gui)
				self:_beginResize(input)
			end
		end))
	end

	janitor:Add(sv.InputBegan:Connect(function(input)
		if isPress(input) then
			calibrate(input, sv, self._gui)
			self:_drag(input, function(point)
				self:_pickSV(point)
			end)
		end
	end))
	janitor:Add(hue.InputBegan:Connect(function(input)
		if isPress(input) then
			calibrate(input, hue, self._gui)
			self:_drag(input, function(point)
				self:_pickHue(point)
			end)
		end
	end))

	self._menu = menu
	self:_applySize()
end

-- Opening and closing -------------------------------------------------------------------------------------------------

function Colorpicker:_placeMenu()
	local gui, swatch = self._gui, self._swatch
	local screen, origin = gui.AbsoluteSize, gui.AbsolutePosition
	local size = Vector2.new(math.min(self._size.X, screen.X - 8), math.min(self._size.Y, screen.Y - 8))
	if size ~= self._size then
		self._size = size
		self:_moveHeight(false)
	end
	local height = self._heightNow
	local x = swatch.AbsolutePosition.X + swatch.AbsoluteSize.X - size.X
	local y = swatch.AbsolutePosition.Y + swatch.AbsoluteSize.Y + 4
	self._anchorBottom = false
	if y + height > origin.Y + screen.Y - 4 then
		y = swatch.AbsolutePosition.Y - height - 4
		self._anchorBottom = true
	end
	x = math.clamp(x, origin.X + 4, math.max(origin.X + screen.X - size.X - 4, origin.X + 4))
	y = math.max(y, origin.Y + 4)
	self._menuX, self._menuY = x - origin.X, y - origin.Y -- where the dialog is, in the space of the gui
	self._menuBottom = self._menuY + height
	self._menuTarget = UDim2.fromOffset(self._menuX - BLEED, self._menuY - BLEED)
end

function Colorpicker:_openMenu()
	if self._destroyed or self._menuOpen then
		return
	end
	local gui = self._swatch:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui then
		return
	end
	if openPicker and openPicker ~= self then
		openPicker:_closeMenu()
	end
	self._gui = gui
	self:_ensureMenu()
	self:_syncSelector(false) -- the dialog opens at the height it needs
	self:_placeMenu()

	openPicker = self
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
	self:_renderMenu()
	local target = self._menuTarget
	Animation.Snap(menu, { Position = UDim2.new(target.X.Scale, target.X.Offset, target.Y.Scale, target.Y.Offset - 6), GroupTransparency = 1 })
	Animation.To(menu, OPEN_INFO, { Position = target, GroupTransparency = 0 })
	self:_renderSwatch(true)

	self._openJanitor:Add(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then
			self:_closeMenu()
		end
	end))
end

function Colorpicker:_closeMenu()
	if not self._menuOpen then
		return
	end
	self._menuOpen = false
	if openPicker == self then
		openPicker = nil
	end
	self:_stopDrag()
	-- cleared a moment later so the press that closed the dialog cannot also reach whatever is underneath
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
	if self._hex and self._hex:IsFocused() then
		self._hex:ReleaseFocus()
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
	if not self._destroyed then
		self:_renderSwatch(true)
	end
end

-- A press on the swatch. One press opens or closes the dialog; two in quick succession switch rainbow instead.
function Colorpicker:_swatchPress()
	if self._destroyed or self.Host.Disabled == true then
		return
	end
	if Overlay.IsOpen() and Overlay.Owner ~= self then
		return
	end
	local now = os.clock()
	if now - self._lastPress <= DOUBLE_CLICK then
		self._lastPress = 0
		self:SetRainbow(not self.Rainbow)
		self:_closeMenu() -- the first press of the double click opened it
		return
	end
	self._lastPress = now
	if self._menuOpen then
		self:_closeMenu()
	else
		self:_openMenu()
	end
end

-- Clicks that land on the blocker while the dialog is open. The blocker is placed above the swatch too, so a second
-- click of a double click is taken here.
function Colorpicker:_blockerPress(input)
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.MouseButton2 and kind ~= Enum.UserInputType.Touch then
		return
	end
	if inside(self._swatch, pointer(input, self._gui)) then
		if kind ~= Enum.UserInputType.MouseButton2 then
			self:_swatchPress()
		end
		return
	end
	-- the blocker also takes clicks that have landed on the dialog itself.
	local inner = self._inner
	if inner then
		local raw = Vector2.new(input.Position.X, input.Position.Y)
		if inside(inner, pointer(input, self._gui), 2) or inside(inner, raw, 2) or inside(inner, raw + GuiService:GetGuiInset(), 2) then
			return
		end
	end
	if os.clock() - (self._openedAt or 0) < 0.15 then
		return
	end
	self:_closeMenu()
end

-- Host and construction ---------------------------------------------------------------------------------------------

-- host: a Toggle or Label (anything with a _keyHost method).
function Colorpicker.new(host, config)
	config = config or {}
	assert(type(config) == "table", "Lucent: a Colorpicker takes a configuration table, e.g. { Default = Color3.new(1, 0, 0) }")
	assert(type(host) == "table" and type(host._keyHost) == "function", "Lucent: Colorpicker.new expects a Toggle or Label to attach to")

	local self = setmetatable({}, Colorpicker)
	local info = host:_keyHost()

	local name = config.Name
	if name == nil then
		name = config.Text
	end
	self.Host = host
	self.Name = name ~= nil and tostring(name) or "Colorpicker"
	self.Title = config.Title ~= nil and tostring(config.Title) or nil
	self.Resizable = config.Resizable ~= false
	self.Callback = config.Callback
	self.Rainbow = false
	self.Changed = Signal.new()
	self._janitor = Janitor.new()
	self._openJanitor = Janitor.new()
	self._closeToken = 0
	self._destroyed = false
	self._hover = false
	self._hostDim = 0
	self._lastPress = 0
	self._menuOpen = false

	local default = config.Default
	if default ~= nil and typeof(default) ~= "Color3" then
		warn(("Lucent: Colorpicker ignored the Default %s (it has to be a Color3)"):format(typeof(default)))
		default = nil
	end
	default = default or Color3.new(1, 1, 1)
	self._default = default
	self._h, self._s, self._v = default:ToHSV()

	local transparency = config.Transparency
	if transparency == true then
		transparency = 0
	end
	if transparency ~= nil and transparency ~= false and type(transparency) ~= "number" then
		warn("Lucent: Colorpicker Transparency must be a number from 0 to 1 (or true); transparency was left off")
		transparency = nil
	end
	self._alpha = type(transparency) == "number"
	self._t = self._alpha and clamp01(transparency) or nil
	self.Value = default
	self.Transparency = self._t

	-- the swatch
	local holder = KeyPicker.HolderFor(host, info)
	local swatch = Instance.new("CanvasGroup")
	swatch.Name = "Colorpicker"
	swatch.Size = UDim2.fromOffset(SWATCH_W, SWATCH_H)
	swatch.BackgroundTransparency = 1
	swatch.BorderSizePixel = 0
	swatch.LayoutOrder = KeyPicker.NextOrder()
	swatch.ZIndex = 9
	swatch.Active = true
	swatch.Parent = holder
	self._swatch = swatch
	self.Instance = swatch

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = swatch

	local checker = Instance.new("ImageLabel")
	checker.Name = "Checkerboard"
	checker.Size = UDim2.fromScale(1, 1)
	checker.BackgroundColor3 = Color3.new(1, 1, 1)
	checker.BorderSizePixel = 0
	checker.ScaleType = Enum.ScaleType.Tile
	checker.TileSize = UDim2.fromOffset(CHECKER_TILE, CHECKER_TILE)
	checker.ZIndex = 10
	checker.Parent = swatch
	Textures.Apply(checker, "lucent_transparency.png")

	local fill = Instance.new("Frame")
	fill.Name = "Color"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = default
	fill.BackgroundTransparency = self._t or 0
	fill.BorderSizePixel = 0
	fill.ZIndex = 11
	fill.Parent = swatch
	self._swatchFill = fill

	self._stroke = Instance.new("UIStroke")
	self._stroke.Thickness = 1
	self._stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	self._stroke.Color = Theme.Get("Highlight")
	self._stroke.Transparency = 0.75
	self._stroke.Parent = swatch

	local janitor = self._janitor
	janitor:Add(swatch)
	janitor:Add(swatch.MouseEnter:Connect(function()
		self._hover = true
		self:_renderSwatch(true)
	end))
	janitor:Add(swatch.MouseLeave:Connect(function()
		self._hover = false
		self:_renderSwatch(true)
	end))
	janitor:Add(swatch.InputBegan:Connect(function(input)
		if isPress(input) then
			calibrate(input, swatch, swatch:FindFirstAncestorWhichIsA("ScreenGui"))
			self:_swatchPress()
		end
	end))
	janitor:Add(Tooltip.Attach(swatch, function()
		return ("%s (double click: rainbow %s)"):format(self.Name, self.Rainbow and "off" or "on")
	end))

	-- follow the host's dimming and destruction
	local dimObject = info.Dim
	if dimObject then
		self._hostDim = dimObject.GroupTransparency
		janitor:Add(dimObject:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
			self._hostDim = dimObject.GroupTransparency
			self:_renderSwatch(false)
		end))
	end
	janitor:Add(info.Parent.Destroying:Connect(function()
		self:Destroy(true)
	end))
	janitor:Add(Theme.Changed:Connect(function(key, value)
		if self._menu then
			if key == "Surface" then
				self._backing.BackgroundColor3 = value
			elseif key == "Font" then
				self._hex.FontFace = value
			elseif key == "FontBold" and self._title then
				self._title.FontFace = value
			elseif key == "TextSize" then
				self._hex.TextSize = value - 1
				if self._title then
					self._title.TextSize = value - 1
				end
			elseif key == "Text" then
				self._hex.TextColor3 = value
				if self._title then
					self._title.TextColor3 = value
				end
			end
		end
		self:_renderSwatch(true)
	end))

	host._keyPickers = host._keyPickers or {}
	table.insert(host._keyPickers, self)

	self:_renderSwatch(false)
	return self
end

-- Methods ---------------------------------------------------------------------------------------------------------

-- Destroys the picker and removes it from the UI.
function Colorpicker:Destroy(released)
	if self._destroyed then
		return
	end
	self._destroyed = true
	local rainbowIndex = table.find(rainbows, self)
	if rainbowIndex then
		table.remove(rainbows, rainbowIndex)
		stopRainbow()
	end
	self:_stopDrag()
	self.Changed:Destroy()
	if self._menuOpen then
		self._menuOpen = false
		Overlay.Clear(self)
	end
	if openPicker == self then
		openPicker = nil
	end
	self._closeToken += 1
	self._openJanitor:Cleanup()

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

-- Standalone: it gets it's own label row with the swatch on the right.
function Colorpicker.Standalone(label, config)
	local picker = Colorpicker.new(label, config)
	picker._ownsHost = true
	picker.Label = label
	return picker
end

return Colorpicker
