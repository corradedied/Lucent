-- Label: a piece of text for a tab or panel. RichText is enabled by default, so markup such as
-- <b>bold</b> or <font color="rgb(73, 230, 133)">colored</font> works in every label:
--
--	local label = Label.new(tab:GetContainer(), { Text = "[<font color=\"rgb(73, 230, 133)\">Lucent</font>] <b>Rich Text</b>!" })
--	-- or, from a tab / sub-tab: tab:AddLabel({ Text = "...", Wrap = false, Size = 12 })
--
-- Label.new(parent, config)   config keys: Text, Wrap, Size, Visible
--	parent    Instance the label is parented to
--	Text      the text (default nil = empty)
--	Wrap      wrap long text onto more lines (default true); false keeps one line and cuts it off with "..."
--	Size      text size in pixels (default 14)
--	Visible   whether the label is shown (default true)
--
-- Methods: SetText, SetSize, SetWrap, SetVisible, Destroy. SetText, SetSize, SetWrap and SetVisible animate by
-- default; pass false as the last argument to snap instead.
--
-- SetWrap(wrap, animate) types the text out: turning wrapping off retracts the characters that no longer fit, then
-- cuts the line off with "..."; enabling it again types those characters back in while the label grows.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")
local Services = import("Systems/Services")
local Lazy = import("Systems/Lazy")
local KeyPicker = Lazy(import, "Elements/KeyPicker")
local Colorpicker = Lazy(import, "Elements/Colorpicker")

local TextService = Services.TextService
local RunService = Services.RunService

local Label = {}
Label.__index = Label

local DEFAULT_SIZE = 14
local MIN_SIZE = 1
local MAX_SIZE = 100 -- Roblox's TextSize limit

-- Typing speed of the SetWrap animation: seconds per character, clamped so short texts are not instant and long ones dont take forever.
local TYPE_SECONDS_PER_CHAR = 0.009
local TYPE_MIN_SECONDS = 0.22
local TYPE_MAX_SECONDS = 0.9
local ELLIPSIS = "..."
local UNBOUNDED = 100000 -- a width no text reaches, to measure a line without wrapping

local function toText(text)
	if text == nil then
		return ""
	end
	return tostring(text)
end

local function toSize(size)
	if size == nil then
		return DEFAULT_SIZE
	end
	assert(type(size) == "number", "Lucent: a Label size must be a number")
	return math.clamp(math.floor(size + 0.5), MIN_SIZE, MAX_SIZE)
end

local function applyWrap(root, wrap)
	root.TextWrapped = wrap
	root.TextTruncate = wrap and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
end

-- Size of text laid out like root with the given width.
local function measure(root, text, width)
	local params = Instance.new("GetTextBoundsParams")
	params.Text = text
	params.FontFace = root.FontFace
	params.Size = root.TextSize
	params.Width = width
	return TextService:GetTextBoundsAsync(params)
end

-- The largest n in [low, high] for which fits(n) is true. fits must be true up to some n and false after it.
local function largest(low, high, fits)
	while low < high do
		local middle = math.ceil((low + high) / 2)
		if fits(middle) then
			low = middle
		else
			high = middle - 1
		end
	end
	return low
end

function Label.new(parent, config)
	assert(typeof(parent) == "Instance", "Lucent: Label.new expects the Instance to parent the label to")
	if config == nil then
		config = {}
	end
	assert(type(config) == "table", "Lucent: Label.new expects a settings table, like { Text = \"...\", Wrap = false, Size = 12 }")
	local text, wrap, size, visible = config.Text, config.Wrap, config.Size, config.Visible

	local self = setmetatable({}, Label)

	self.Text = toText(text)
	self.Wrapped = wrap ~= false
	self.Size = toSize(size)
	self.Visible = visible ~= false
	self._janitor = Janitor.new()
	self._destroyed = false
	self._visibleToken = 0 -- invalidates a hide that is still fading when the label is shown again
	self._wrapToken = 0 -- invalidates any in-progress SetWrap typing animations

	local root = Instance.new("TextLabel")
	root.Name = "Label"
	-- Full width; the height follows the text, so wrapped text pushes the elements below it down.
	root.Size = UDim2.new(1, 0, 0, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.RichText = true
	root.FontFace = Theme.Get("Font")
	root.Text = self.Text
	root.TextSize = self.Size
	root.TextColor3 = Theme.Get("Text")
	root.TextXAlignment = Enum.TextXAlignment.Left
	root.TextYAlignment = Enum.TextYAlignment.Top
	applyWrap(root, self.Wrapped)
	-- Hidden labels start invisible, so showing them later fades in.
	root.TextTransparency = self.Visible and 0 or 1
	root.Visible = self.Visible
	root.Parent = parent
	self.Root = root

	-- If it's destroyed externally (the tab was removed, the window was destroyed...), release the connections.
	-- The instance is already being destroyed and its Parent is locked, so it must not be destroyed again here.
	self._janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" then
			Animation.To(root, "Smooth", { TextColor3 = value })
		elseif key == "Font" then
			root.FontFace = value
		end
	end))

	return self
end

-- Changes the text. The old text fades out, the new one fades in.
function Label:SetText(text, animate)
	if self._destroyed then
		return
	end

	self:_settleWrap()
	text = toText(text)
	self.Text = text

	if self.Visible then
		Animation.SetText(self.Root, text, animate == false)
	else
		-- Nothing to fade while hidden: swap the text and stay faded out for the next SetVisible(true) call.
		Animation.SetText(self.Root, text, true)
		Animation.Snap(self.Root, { TextTransparency = 1 })
	end
end

-- Changes the text size in pixels (1-100).
function Label:SetSize(size, animate)
	if self._destroyed then
		return
	end

	self:_settleWrap()
	size = toSize(size)
	self.Size = size

	if animate == false then
		Animation.Snap(self.Root, { TextSize = size })
	else
		Animation.To(self.Root, "Smooth", { TextSize = size })
	end
end

-- Stops a running SetWrap animation and puts the label into its finalized layout right away.
function Label:_settleWrap()
	self._wrapToken = self._wrapToken + 1
	local root = self.Root
	applyWrap(root, self.Wrapped)
	root.MaxVisibleGraphemes = -1
	root.AutomaticSize = Enum.AutomaticSize.Y
	Animation.Snap(root, { Size = UDim2.new(1, 0, 0, 0) })
end

-- Calculates where the text breaks so the typing animation can follow it. Returns nil when there is nothing to
-- animate: the text fits on one line either way, or it could not be measured.
--   total      number of characters (graphemes) in the text, markup excluded
--   firstLine  how many of them fit on the first line when wrapped
--   fit        how many fit on one line followed by "..." when wrapping is off
--   lineEnds   [line] = last character of said wrapped line
--   lineHeight height of one line in pixels
function Label:_measureWrap()
	local root = self.Root
	local width = root.AbsoluteSize.X
	local plain = root.ContentText
	if width < 1 or plain == "" then
		return nil
	end

	local ends = {}
	for _, last in utf8.graphemes(plain) do
		ends[#ends + 1] = last
	end
	local total = #ends
	if total == 0 then
		return nil
	end

	local function prefix(count)
		return plain:sub(1, ends[count])
	end

	local lineHeight = measure(root, "A", UNBOUNDED).Y
	local lines = math.floor(measure(root, plain, width).Y / lineHeight + 0.5)
	if lines < 2 then
		return nil
	end

	local lineEnds = {}
	for line = 1, lines - 1 do
		local low = line == 1 and 1 or lineEnds[line - 1]
		lineEnds[line] = largest(low, total, function(count)
			return measure(root, prefix(count), width).Y < lineHeight * (line + 0.5)
		end)
	end
	lineEnds[lines] = total

	local fit = largest(0, total, function(count)
		return measure(root, prefix(count) .. ELLIPSIS, UNBOUNDED).X <= width
	end)

	return {
		total = total,
		firstLine = lineEnds[1],
		fit = fit,
		lineEnds = lineEnds,
		lineHeight = lineHeight,
	}
end

-- Plays the typing animation towards wrap (self.Wrapped is already set to it). any later
-- SetWrap / SetText / SetSize / Destroy bumps the token and the thread stops right away.
function Label:_playWrap(wrap)
	local root = self.Root
	local token = self._wrapToken

	local function alive()
		return token == self._wrapToken and not self._destroyed
	end

	local ok, info = pcall(self._measureWrap, self)
	if not alive() then
		return
	end
	if not ok or not info then
		self:_settleWrap()
		return
	end

	local lineHeight = info.lineHeight
	local lineEnds = info.lineEnds
	local lastHeight

	-- The label's height follows the characters on show, so it grows and shrinks line-by-line. AutomaticSize
	-- cannot be used for this: it measures the full text, whatever MaxVisibleGraphemes shows.
	local function show(count, follow)
		root.MaxVisibleGraphemes = count
		local lines = 1
		if follow then
			while lines < #lineEnds and count > lineEnds[lines] do
				lines = lines + 1
			end
		end
		local height = lines * lineHeight
		if height ~= lastHeight then
			lastHeight = height
			Animation.To(root, "Fast", { Size = UDim2.new(1, 0, 0, height) })
		end
	end

	-- Types (or deletes) from one character count to another. Returns false if it was interrupted.
	local function run(from, to, follow)
		show(from, follow)
		local distance = math.abs(to - from)
		if distance == 0 then
			return alive()
		end
		local duration = math.clamp(distance * TYPE_SECONDS_PER_CHAR, TYPE_MIN_SECONDS, TYPE_MAX_SECONDS)
		local started = os.clock()
		repeat
			RunService.Heartbeat:Wait()
			if not alive() then
				return false
			end
			local alpha = math.min((os.clock() - started) / duration, 1)
			show(math.floor(from + (to - from) * alpha + 0.5), follow)
		until alpha >= 1
		return true
	end

	-- The animation goes through whichever cut-off point is shorter and finishes by typing the difference on a single line.
	local anchor = math.min(info.firstLine, info.fit)

	-- Read the height before AutomaticSize is disabled: without it the label would collapse to its Size.
	local startHeight = root.AbsoluteSize.Y
	root.AutomaticSize = Enum.AutomaticSize.None
	Animation.Snap(root, { Size = UDim2.new(1, 0, 0, startHeight) })

	if not wrap then
		-- Wrapping off: delete backwards through the wrapped lines, then cut the line off with "...".
		applyWrap(root, true)
		if not run(info.total, anchor, true) then
			return
		end
		applyWrap(root, false)
		if anchor < info.fit and not run(anchor, info.fit, false) then
			return
		end
	else
		-- Wrapping on: remove the "...", shrink to the first line, then type the rest in across the new lines.
		root.MaxVisibleGraphemes = info.fit
		if info.fit > anchor and not run(info.fit, anchor, false) then
			return
		end
		applyWrap(root, true)
		if not run(anchor, info.total, true) then
			return
		end
	end

	self:_settleWrap()
end

-- Turns wrapping on or off (nil = on, like the constructor). With wrapping off the text stays on one line and is
-- cut off with "..."; the label's height follows, so the elements below it move with it.
-- Animated by default: the characters that do not fit are deleted backwards (off) or typed back in (on) while the
-- label shrinks or grows. Pass false as the second argument to snap instead.
function Label:SetWrap(wrap, animate)
	if self._destroyed then
		return
	end

	wrap = wrap ~= false
	if self.Wrapped == wrap then
		return
	end

	-- Land an animation that is still running, so the new one starts from a resting layout.
	self:_settleWrap()
	self.Wrapped = wrap

	if animate == false or not self.Visible then
		applyWrap(self.Root, wrap)
		return
	end

	-- The old layout stays on screen until the measuring is done (a few milliseconds).
	local token = self._wrapToken
	task.spawn(function()
		if token == self._wrapToken then
			self:_playWrap(wrap)
		end
	end)
end

-- Shows or hides the label. Hiding fades the text out and then releases its space in the layout.
function Label:SetVisible(visible, animate)
	if self._destroyed then
		return
	end

	visible = visible and true or false
	if self.Visible == visible then
		return
	end
	self.Visible = visible

	self._visibleToken = self._visibleToken + 1
	local token = self._visibleToken
	local root = self.Root
	local instant = animate == false

	if visible then
		root.Visible = true
		if instant then
			Animation.Snap(root, { TextTransparency = 0 })
		else
			Animation.To(root, "Smooth", { TextTransparency = 0 })
		end
		return
	end

	if instant then
		Animation.Snap(root, { TextTransparency = 1 })
		root.Visible = false
		return
	end

	local fade = Animation.To(root, "Fast", { TextTransparency = 1 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and token == self._visibleToken and not self._destroyed then
			root.Visible = false
		end
	end)
end

-- KeyPickers fill the top right of the first line. Reserve prevents the text from colliding with it.
function Label:_keyHost()
	return {
		Parent = self.Root,
		Right = 0,
		Top = true,
		Reserve = function(width)
			if self._destroyed then
				return
			end
			local root = self.Root
			local padding = root:FindFirstChildOfClass("UIPadding")
			local limit = root:FindFirstChildOfClass("UISizeConstraint")
			if width <= 0 then
				if padding then
					padding:Destroy()
				end
				if limit then
					limit:Destroy()
				end
				return
			end
			if not padding then
				padding = Instance.new("UIPadding")
				padding.Parent = root
			end
			if not limit then
				limit = Instance.new("UISizeConstraint")
				limit.Parent = root
			end
			padding.PaddingRight = UDim.new(0, width)
			limit.MinSize = Vector2.new(0, 22) -- tall enough for the badge
			-- the padding also insets the badges' holder, so move it back out to the label's right edge
			local holder = self._keyHolder
			if holder then
				holder.Position = UDim2.new(1, width, 0, 0)
			end
		end,
	}
end

-- Chains a KeyPicker onto this label (see Elements/KeyPicker).
function Label:AddKeyPicker(config)
	assert(not self._destroyed, "Lucent: cannot add a KeyPicker to a destroyed Label")
	return KeyPicker.new(self, config)
end

-- Chains a Colorpicker onto this label (see Elements/Colorpicker).
function Label:AddColorpicker(config)
	assert(not self._destroyed, "Lucent: cannot add a Colorpicker to a destroyed Label")
	return Colorpicker.new(self, config)
end

-- Adds a gear that opens a box of more elements (see Elements/Settings).
function Label:AddSettings(config)
	assert(not self._destroyed, "Lucent: cannot add Settings to a destroyed Label")
	return import("Elements/Settings").new(self, config)
end

-- Stops the label: later method calls do nothing, pending fades are dropped, connections are dropped.
function Label:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._visibleToken = self._visibleToken + 1
	self._wrapToken = self._wrapToken + 1
	self._janitor:Cleanup()
end

function Label:Destroy()
	if self._destroyed then
		return
	end
	self:_release()
	self.Root:Destroy()
end

return Label
