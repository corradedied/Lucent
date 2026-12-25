-- Notification: a toast for quick, non-blocking feedback. Timed ones go away automatically, persistent ones stay until they're
-- closed. they're shown by the notifier (Systems/Notifier), which owns the queue, the cap, the screen corner and the
-- priorities, and which has it's own ScreenGui.
--
--	local note = Lucent:Notify({ Title = "New Message", Subtitle = "You received a message.", Duration = 10, Priority = "Low" })
--	note:SetSubtitle("Never mind.")
--	note:Close()
--
-- Config:
--	Title           the title (default "Untitled")
--	TitleColor      Color3 of the title (default nil = the theme's text color)
--	Subtitle        the description (default "No Content")
--	SubtitleColor   Color3 of the description (default nil = the theme's muted text color)
--	Duration        seconds the notification stays (default 5). The time only runs while it's on screen, and pauses while the
--	                mouse is over it
--	Persist         true: no duration, it stays until it's closed (default false)
--	Priority        a name or number of the priorities of CreateNavigation({ Notifications = { Priority } }) (default: the least important one).
--	                It decides the color of the notification and which one leaves the queue first
--	SoundId         a sound to play when it's shown: an asset id, a link or a getcustomasset path (default nil)
--	Volume          volume of the sound (default 3)
--	Icon            an icon or image shown in front of the title, any source Lucent.Icons understands (default nil)
--	IconColor       Color3 that tints the icon (default nil = the image keeps it's own colors)
--	Source          small text saying what sent it; always uppercased; false hides it (default "Lucent")
--	Closable        the user can close it (default false; always on for Persist, as there is no other way to dismiss it).
--	                CloseMethod - a close "Button" (default) or a "Click" anywhere on it
--	Callback        called with the reason when it closes: "Expired" (the time ran out), "Closed" (the close button, a click or :Close()),
--	                "Dismissed" (:Dismiss() or :Destroy()) or "Cleared" (everything was cleared) (default function() end)
--
-- Methods: SetTitle, SetSubtitle, Close, Dismiss, Destroy. SetTitle and SetSubtitle change the text. Close, Dismiss and Destroy all close the
-- notification. Only the Callback reason differs ("Closed" or "Dismissed"). Dismiss(true) and Destroy(true) skip the animation.
-- They all work while the notification still waits in the queue, and nothing happens when it's already closed.
--
-- Fields: Title, Subtitle, Priority (the number), PriorityName, Source, Persist, Closable, Duration, State ("Queued", "Shown" or "Closed") and Closed.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Particles = import("Systems/Effects/Particles")
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")
local Icons = import("Assets/Icons")

local Notification = {}
Notification.__index = Notification

Notification.CloseIcon = "lucent:x" -- the Lucide icon of the close button

local DEFAULT_TITLE = "Untitled"
local DEFAULT_SUBTITLE = "No Content"
local DEFAULT_DURATION = 5
local DEFAULT_VOLUME = 3
local DEFAULT_SOURCE = "Lucent"

local PADDING_X = 12
local PADDING_Y = 10
local STRIPE = 3
local WASH_REST = 0.8 -- the priority tint across the toast (it's gradient fades it out toward the right)
local WASH_HOVER = 0.68 -- slightly stronger while the pointer is on the toast and time is paused
local WASH_PULSE = 0.45 -- the flash when the text changes
local BAR_REST = 0.35
local BAR_PAUSED = 0.75 -- the progess bar dims while the time is paused
local REVEAL_STEP = 0.07 -- the title, the description and the small line appear after one another, this far apart
local ICON = 20
local ICON_GAP = 8
local CLOSE = 16
local META_HEIGHT = 12
local BAR_HEIGHT = 2

local function noop() end

local function toText(value, default)
	if value == nil then
		return default
	end
	return tostring(value)
end

local function toColor(value, name)
	if value == nil then
		return nil
	end
	assert(typeof(value) == "Color3", ("Lucent: a Notification %s must be a Color3"):format(name))
	return value
end

local function toSource(value)
	if value == nil then
		return DEFAULT_SOURCE:upper()
	end
	if value == false then
		return nil
	end
	local text = tostring(value)
	return text ~= "" and text:upper() or nil
end

local function callSafely(callback, ...)
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Lucent] Notification callback error: " .. tostring(err))
	end
end

-- manager: the notifier (via Lucent:Notify)
function Notification.new(manager, config)
	if config == nil then
		config = {}
	elseif type(config) ~= "table" then
		config = { Title = config }
	end

	local self = setmetatable({}, Notification)
	self._manager = manager
	self._janitor = Janitor.new()

	self.Title = toText(config.Title, DEFAULT_TITLE)
	self.Subtitle = toText(config.Subtitle, DEFAULT_SUBTITLE)
	self.TitleColor = toColor(config.TitleColor, "TitleColor")
	self.SubtitleColor = toColor(config.SubtitleColor, "SubtitleColor")
	self.IconColor = toColor(config.IconColor, "IconColor")

	local duration = config.Duration
	if duration ~= nil then
		assert(type(duration) == "number", "Lucent: a Notification Duration must be a number of seconds")
	end
	self.Duration = (duration ~= nil and duration > 0) and duration or DEFAULT_DURATION
	self.Persist = config.Persist == true
	self.Closable = self.Persist or config.Closable == true

	self.Icon = config.Icon
	self.SoundId = config.SoundId
	local volume = config.Volume
	if volume ~= nil then
		assert(type(volume) == "number", "Lucent: a Notification Volume must be a number")
	end
	self.Volume = volume or DEFAULT_VOLUME
	self.Source = toSource(config.Source)
	self.Callback = type(config.Callback) == "function" and config.Callback or noop

	self._priorityInput = config.Priority
	self:_resolvePriority()

	self.State = "Queued"
	self.Closed = false
	self._hover = false
	self._tokens = {} -- [label] = how many text changes it had, to drop the ones that were overtaken
	return self
end

function Notification:_resolvePriority()
	local info = self._manager:ResolvePriority(self._priorityInput)
	self._priority = info
	self.Priority = info.Value
	self.PriorityName = info.Name
end

-- Updates what depends on the priorities (the notifier calls it after they've changed).
function Notification:_refreshPriority()
	self:_resolvePriority()
	self:_paintPriority()
end

function Notification:_titleColor()
	return self.TitleColor or Theme.Get("Text")
end

function Notification:_subtitleColor()
	return self.SubtitleColor or Theme.Get("TextMuted")
end

function Notification:SetTitle(text)
	if self.Closed then
		return
	end
	self.Title = toText(text, DEFAULT_TITLE)
	if self._title then
		self:_swapText(self._title, self.Title, function()
			return self:_titleColor()
		end)
	end
end

function Notification:SetSubtitle(text)
	if self.Closed then
		return
	end
	self.Subtitle = toText(text, DEFAULT_SUBTITLE)
	if self._subtitle then
		self:_swapText(self._subtitle, self.Subtitle, function()
			return self:_subtitleColor()
		end)
	end
end

-- Changes the text of the title or the description.
function Notification:_swapText(label, text, restColor)
	local tokens = self._tokens
	local token = (tokens[label] or 0) + 1
	tokens[label] = token
	if label.Text == text then
		Animation.To(label, "Smooth", { TextTransparency = 0 }) -- an update that was still running is canceled
		return
	end
	self:_pulse()
	Animation.To(label, "PageOut", { TextTransparency = 1 }).Completed:Once(function()
		if token ~= tokens[label] or self.Closed or not label.Parent then
			return
		end
		label.Text = text
		label.TextColor3 = self._priority.Color
		Animation.To(label, "Smooth", { TextTransparency = 0 })
		Animation.To(label, "Expand", { TextColor3 = restColor() })
	end)
end

-- A short flash of the priority tint and a wider stripe: something on the notification changed.
function Notification:_pulse()
	local wash, stripe = self._wash, self._stripe
	if not wash or self.Closed then
		return
	end
	Animation.To(wash, "Fast", { BackgroundTransparency = WASH_PULSE }).Completed:Once(function()
		if not self.Closed then
			Animation.To(wash, "Expand", { BackgroundTransparency = self._hover and WASH_HOVER or WASH_REST })
		end
	end)
	Animation.To(stripe, "Fast", { Size = UDim2.new(0, STRIPE + 3, 1, 0) }).Completed:Once(function()
		if not self.Closed then
			Animation.To(stripe, "Expand", { Size = UDim2.new(0, STRIPE, 1, 0) })
		end
	end)
end

-- The pointer is on the notification or left it. The time pauses while it's on it, and the toast shows that: its tint gets
-- stronger and the progress bar dims.
function Notification:_setHover(hovering)
	if self._hover == hovering then
		return
	end
	self._hover = hovering
	if self.Closed or not self._wash then
		return
	end
	Animation.To(self._wash, "Fast", { BackgroundTransparency = hovering and WASH_HOVER or WASH_REST })
	if self._fill then
		Animation.To(self._fill, "Fast", { BackgroundTransparency = hovering and BAR_PAUSED or BAR_REST })
	end
end

-- Priority color on applicable aspects: the stripe, the tint, the priority name, and the progress bar.
function Notification:_paintPriority()
	local color = self._priority.Color
	if self._stripe then
		Animation.To(self._stripe, "Smooth", { BackgroundColor3 = color })
		Animation.To(self._wash, "Smooth", { BackgroundColor3 = color })
		self._dust:SetColor(color)
		if self._fill then
			Animation.To(self._fill, "Smooth", { BackgroundColor3 = color })
		end
		if self._level then
			self._level.Text = self.PriorityName and self.PriorityName:upper() or ""
			Animation.To(self._level, "Smooth", { TextColor3 = color })
		end
	end
end

function Notification:_playSound()
	local id = self.SoundId
	if id == nil or id == false or id == "" then
		return
	end
	task.spawn(function()
		local ok, err = pcall(function()
			local spec = Icons.Resolve(id)
			if not spec then
				return
			end
			local content = spec.Image or (spec.Pending and spec.Pending())
			if not content or self.Closed then
				return
			end
			local sound = Instance.new("Sound")
			sound.Name = "Notification"
			sound.SoundId = content
			sound.Volume = self.Volume
			sound.Parent = Services.SoundService
			sound.Ended:Once(function()
				sound:Destroy()
			end)
			task.delay(60, function()
				sound:Destroy()
			end)
			sound:Play()
		end)
		if not ok then
			warn("[Lucent] Notification sound failed: " .. tostring(err))
		end
	end)
end

-- Builds the toast in the notifier's holder and animates it in. Called by the notifier when there is a free place.
function Notification:_show()
	if self.Closed or self.State == "Shown" then
		return
	end
	self.State = "Shown"
	local manager = self._manager
	local janitor = self._janitor
	local color = self._priority.Color

	-- The slot is the place in the list. It has no height until the toast is measured, then it grows, so the others glide away.
	local slot = Instance.new("Frame")
	slot.Name = "Slot"
	slot.Size = UDim2.new(1, 0, 0, 0)
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.LayoutOrder = manager:_orderOf(self)
	slot.Parent = manager.Holder
	self._slot = slot

	local panel = Acrylic.CreatePanel(slot, { Name = "Notification" })
	self._panel = panel
	local root = panel.Root
	root.Size = UDim2.new(1, 0, 0, 0)
	root.Active = true
	root.Position = UDim2.fromOffset(manager:_slideOffset(), 0)
	self._card = root
	self._dust = janitor:Add(Particles.Ambient(root, { Color = color, Rate = 3 }))

	-- the priority wash (strongest at the stripe) and the stripe
	local wash = Instance.new("Frame")
	wash.Name = "Wash"
	wash.Size = UDim2.fromScale(1, 1)
	wash.BackgroundColor3 = color
	wash.BackgroundTransparency = WASH_REST
	wash.BorderSizePixel = 0
	wash.Active = false
	wash.ZIndex = 0
	wash.Parent = root
	self._wash = wash
	local washGradient = Instance.new("UIGradient")
	washGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.55, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	washGradient.Parent = wash

	local stripe = Instance.new("Frame")
	stripe.Name = "Stripe"
	stripe.Size = UDim2.new(0, STRIPE, 1, 0)
	stripe.BackgroundColor3 = color
	stripe.BorderSizePixel = 0
	stripe.Active = false
	stripe.ZIndex = 3
	stripe.Parent = root
	self._stripe = stripe

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Parent = panel.Stack

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, PADDING_X + STRIPE)
	padding.PaddingRight = UDim.new(0, PADDING_X)
	padding.PaddingTop = UDim.new(0, PADDING_Y)
	padding.PaddingBottom = UDim.new(0, PADDING_Y + (self.Persist and 0 or BAR_HEIGHT))
	padding.Parent = body

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 6)
	list.Parent = body

	-- title, description, icon and close button
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.Size = UDim2.new(1, 0, 0, 0)
	main.AutomaticSize = Enum.AutomaticSize.Y
	main.BackgroundTransparency = 1
	main.BorderSizePixel = 0
	main.LayoutOrder = 1
	main.Parent = body

	local hasIcon = self.Icon ~= nil and self.Icon ~= false
	local indent = hasIcon and (ICON + ICON_GAP) or 0
	self._main, self._indent = main, indent

	local column = Instance.new("Frame")
	column.Name = "Text"
	column.Position = UDim2.fromOffset(indent, 0)
	column.Size = UDim2.new(1, -indent, 0, 0) -- _applyCloseMethod leaves room for the close button
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.BackgroundTransparency = 1
	column.BorderSizePixel = 0
	column.Parent = main
	self._column = column

	local columnList = Instance.new("UIListLayout")
	columnList.SortOrder = Enum.SortOrder.LayoutOrder
	columnList.Padding = UDim.new(0, 2)
	columnList.Parent = column

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 0)
	title.AutomaticSize = Enum.AutomaticSize.Y
	title.BackgroundTransparency = 1
	title.BorderSizePixel = 0
	title.RichText = true
	title.TextWrapped = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Center
	title.FontFace = Theme.Get("FontBold")
	title.TextSize = Theme.Get("TextSize")
	title.TextColor3 = self:_titleColor()
	title.Text = self.Title
	title.LayoutOrder = 1
	title.Parent = column
	self._title = title
	if hasIcon then
		local titleLimit = Instance.new("UISizeConstraint")
		titleLimit.MinSize = Vector2.new(0, ICON)
		titleLimit.Parent = title
	end

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.Size = UDim2.new(1, 0, 0, 0)
	subtitle.AutomaticSize = Enum.AutomaticSize.Y
	subtitle.BackgroundTransparency = 1
	subtitle.BorderSizePixel = 0
	subtitle.RichText = true
	subtitle.TextWrapped = true
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Top
	subtitle.FontFace = Theme.Get("Font")
	subtitle.TextSize = Theme.Get("TextSize") - 1
	subtitle.TextColor3 = self:_subtitleColor()
	subtitle.Text = self.Subtitle
	subtitle.LayoutOrder = 2
	subtitle.Parent = column
	self._subtitle = subtitle

	if hasIcon then
		self._icon = Icons.new(main, {
			Icon = self.Icon,
			Name = self.Title,
			Size = ICON,
			Color = self.IconColor or Theme.Get("Text"),
			Tint = self.IconColor ~= nil,
		})
		janitor:Add(self._icon)
	end

	-- the close button, or the click that closes it (CloseMethod)
	self:_applyCloseMethod(manager.CloseMethod)

	-- source on the left, priority name on the right
	if self.Source or self._priority.Name then
		local meta = Instance.new("Frame")
		meta.Name = "Meta"
		meta.Size = UDim2.new(1, 0, 0, META_HEIGHT)
		meta.BackgroundTransparency = 1
		meta.BorderSizePixel = 0
		meta.LayoutOrder = 2
		meta.Parent = body

		local function metaLabel(name, alignment, font)
			local label = Instance.new("TextLabel")
			label.Name = name
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.BorderSizePixel = 0
			label.TextXAlignment = alignment
			label.FontFace = font
			label.TextSize = math.max(Theme.Get("TextSize") - 4, 9)
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Parent = meta
			return label
		end
		local source = metaLabel("Source", Enum.TextXAlignment.Left, Theme.Get("Font"))
		source.TextColor3 = Theme.Get("TextMuted")
		source.TextTransparency = 0.15
		source.Text = self.Source or ""
		self._source = source

		local level = metaLabel("Priority", Enum.TextXAlignment.Right, Theme.Get("FontBold"))
		level.TextColor3 = color
		level.Text = self._priority.Name and self._priority.Name:upper() or ""
		self._level = level
	end

	-- the time that is left
	if not self.Persist then
		local track = Instance.new("Frame")
		track.Name = "Time"
		track.AnchorPoint = Vector2.new(0, 1)
		track.Position = UDim2.new(0, STRIPE, 1, 0)
		track.Size = UDim2.new(1, -STRIPE, 0, BAR_HEIGHT)
		track.BackgroundTransparency = 1
		track.BorderSizePixel = 0
		track.ZIndex = 4
		track.Parent = root

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = color
		fill.BackgroundTransparency = BAR_REST
		fill.BorderSizePixel = 0
		fill.Parent = track
		self._fill = fill
	end

	-- the slot follows the toast's height (it changes when the title or the description is updated)
	self._heightConnection = root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		local height = root.AbsoluteSize.Y
		if height > 0 then
			Animation.To(slot, "Smooth", { Size = UDim2.new(1, 0, 0, height + manager.GAP) })
		end
	end)
	janitor:Add(self._heightConnection)

	-- hovering pauses the time
	janitor:Add(root.MouseEnter:Connect(function()
		self:_setHover(true)
	end))
	janitor:Add(root.MouseLeave:Connect(function()
		self:_setHover(false)
	end))

	janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" and not self.TitleColor then
			Animation.To(title, "Smooth", { TextColor3 = value })
		elseif key == "TextMuted" then
			if not self.SubtitleColor then
				Animation.To(subtitle, "Smooth", { TextColor3 = value })
			end
			if self._source then
				Animation.To(self._source, "Smooth", { TextColor3 = value })
			end
		elseif key == "Font" then
			subtitle.FontFace = value
		elseif key == "FontBold" then
			title.FontFace = value
		elseif key == "TextSize" then
			title.TextSize = value
			subtitle.TextSize = value - 1
		elseif key == "NotifyUrgent" or key == "NotifyWarning" or key == "NotifyLow" then
			self:_refreshPriority()
		end
	end))

	-- in: the toast slides in and fades in, then its lines appear one after the other
	Animation.To(root, "Expand", { Position = UDim2.fromOffset(0, 0) })
	Animation.To(root, "Show", { GroupTransparency = 0 })
	self:_playSound()
	local function reveal(label, step, transparency)
		if not label then
			return
		end
		label.TextTransparency = 1
		janitor:Delay(0.12 + step * REVEAL_STEP, function()
			-- a text change in the meantime brings the label back
			if not self.Closed and label.Parent and self._tokens[label] == nil then
				Animation.To(label, "Smooth", { TextTransparency = transparency })
			end
		end)
	end
	reveal(title, 0, 0)
	reveal(subtitle, 1, 0)
	reveal(self._source, 2, 0.15)
	reveal(self._level, 2, 0)

	if not self.Persist then
		self._remaining = self.Duration
		janitor:Add(Services.RunService.Heartbeat:Connect(function(delta)
			if self.Closed or self._hover then
				return
			end
			self._remaining -= delta
			self._fill.Size = UDim2.fromScale(math.clamp(self._remaining / self.Duration, 0, 1), 1)
			if self._remaining <= 0 then
				self:_close("Expired", true)
			end
		end))
	end
end

-- Sets how the user closes this notification (only when Closable): "Button" shows a close button. "Click" has no button and
-- a click anywhere on the notification closes it. Called when it's shown and again by Notifier.SetCloseMethod.
function Notification:_applyCloseMethod(method)
	local main, column, root = self._main, self._column, self._card
	if not main or not column then
		return
	end
	local button = method ~= "Click"

	-- the close button
	if self.Closable and button then
		if not self._closeButton then
			local close = Instance.new("TextButton")
			close.Name = "Close"
			close.AnchorPoint = Vector2.new(1, 0)
			close.Position = UDim2.new(1, 0, 0, 1)
			close.Size = UDim2.fromOffset(CLOSE, CLOSE)
			close.BackgroundTransparency = 1
			close.BorderSizePixel = 0
			close.AutoButtonColor = false
			close.Text = ""
			close.ZIndex = 5
			close.Parent = main
			self._closeButton = close
			local own = Janitor.new()
			own:Add(close)
			local cross = own:Add(Icons.new(close, {
				Icon = Notification.CloseIcon,
				Name = "x",
				Size = CLOSE,
				Color = Theme.Get("TextMuted"),
				Fallback = "none",
			}))
			cross.Root.ZIndex = 5
			own:Add(close.MouseEnter:Connect(function()
				cross:SetColor(Theme.Get("Text"), "Fast")
				Animation.To(cross.Root, "Smooth", { Rotation = 90 }) -- the cross turns a quarter
			end))
			own:Add(close.MouseLeave:Connect(function()
				cross:SetColor(Theme.Get("TextMuted"), "Fast")
				Animation.To(cross.Root, "Smooth", { Rotation = 0 })
			end))
			own:Add(close.Activated:Connect(function()
				self:_close("Closed", true)
			end))
			self._closeJanitor = own
			self._janitor:Add(own)
		end
	elseif self._closeButton then
		self._closeJanitor:Destroy()
		self._closeJanitor, self._closeButton = nil, nil
	end

	-- the text leaves room for the close button only when there is one
	local reserve = self._closeButton and (CLOSE + 6) or 0
	column.Size = UDim2.new(1, -(self._indent + reserve), 0, 0)

	-- A transparent button over the whole notification to allow closing clicks
	if self.Closable and not button then
		if not self._clickCatcher then
			local catcher = Instance.new("TextButton")
			catcher.Name = "ClickToClose"
			catcher.Size = UDim2.fromScale(1, 1)
			catcher.BackgroundTransparency = 1
			catcher.BorderSizePixel = 0
			catcher.AutoButtonColor = false
			catcher.Text = ""
			catcher.ZIndex = 6
			catcher.Parent = root
			self._clickCatcher = catcher
			local own = Janitor.new()
			own:Add(catcher)
			-- the catcher is on top, so it's what the pointer is over: it keeps the hover that pauses the time
			own:Add(catcher.MouseEnter:Connect(function()
				self:_setHover(true)
			end))
			own:Add(catcher.MouseLeave:Connect(function()
				self:_setHover(false)
			end))
			own:Add(catcher.Activated:Connect(function()
				self:_close("Closed", true)
			end))
			self._clickJanitor = own
			self._janitor:Add(own)
		end
	elseif self._clickCatcher then
		self._clickJanitor:Destroy()
		self._clickJanitor, self._clickCatcher = nil, nil
		self:_setHover(false)
	end
end

-- Closes the notification permanently. reason is what the Callback receives; animate false removes it immediately.
function Notification:_close(reason, animate)
	if self.Closed then
		return
	end
	self.Closed = true
	self.State = "Closed"
	self._hover = false
	self._manager:_removed(self) -- frees the place: the next one in the queue is shown

	callSafely(self.Callback, reason)

	local slot, card = self._slot, self._card
	if not slot then
		self._janitor:Cleanup()
		return
	end

	local function finish()
		Animation.CancelIn(slot)
		self._janitor:Cleanup()
		if self._panel then
			self._panel.Destroy()
			self._panel = nil
		end
		slot:Destroy()
	end

	if animate == false then
		finish()
		return
	end

	-- fade and slide out, then give the space back
	if self._heightConnection then
		self._heightConnection:Disconnect()
	end
	local goal = { Position = UDim2.fromOffset(self._manager:_slideOffset(), 0) }
	Animation.To(card, "Expand", goal)
	Animation.To(card, "Hide", { GroupTransparency = 1 }).Completed:Once(function()
		if not slot.Parent then
			return
		end
		Animation.To(slot, "Smooth", { Size = UDim2.new(1, 0, 0, 0) }).Completed:Once(finish)
	end)
end

-- Fades the notification out and lets the others take its place. The Callback gets "Closed".
function Notification:Close(animate)
	self:_close("Closed", animate ~= false)
end

-- Closes the notification. The Callback gets "Dismissed". Dismiss(true) removes it right away, without the animation.
function Notification:Dismiss(instant)
	self:_close("Dismissed", instant ~= true)
end

Notification.Destroy = Notification.Dismiss

return Notification
