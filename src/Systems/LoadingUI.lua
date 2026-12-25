-- LoadingUI: the panel shown at the top-center of the screen while the installer downloads the
-- library for the first time (or after an update) and shows:
--   - the percentage of files downloaded, with a progress bar
--   - how many files are done, and the estimated time left
--   - the file that is currently being downloaded
--
--   local ui = LoadingUI.new({ Status = "Setting up Lucent" })
--   ui:SetProgress(0.4)            -- 0..1, animated
--   ui:SetStatus("First-time setup · 12/30")
--   ui:SetFile("Systems/Glass.lua")
--   ui:SetEta(8)                   -- seconds; nil shows nothing
--   ui:Complete()                  -- 100%, then fades out and removes itself
--   ui:Fail("Systems/Glass.lua could not be downloaded") -- error state, removes itself after a few seconds
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Acrylic = import("Systems/Acrylic")
local Container = import("Systems/Container")
local Janitor = import("Systems/Janitor")
local Icons = import("Assets/Icons")
local Textures = import("Assets/Textures")
local Particles = import("Systems/Effects/Particles")

local LoadingUI = {}
LoadingUI.__index = LoadingUI

local WIDTH = 340
local TOP = 28 -- distance from the top edge of the screen
local ERROR_COLOR = Color3.fromRGB(255, 128, 128)

local function text(parent, properties)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = properties.Font or Theme.Get("Font")
	label.TextSize = properties.Size or 12
	label.TextColor3 = properties.Color or Theme.Get("TextMuted")
	label.TextXAlignment = properties.Align or Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = properties.Text or ""
	label.AnchorPoint = properties.AnchorPoint or Vector2.zero
	label.Position = properties.Position
	label.Size = properties.Size2
	label.Parent = parent
	return label
end

-- options: Status (the line under the title)
function LoadingUI.new(options)
	options = options or {}
	local self = setmetatable({}, LoadingUI)
	self._janitor = Janitor.new()
	self._destroyed = false
	self._failed = false

	local gui = Container.Create()
	self._janitor:Add(gui)
	self.Gui = gui

	local panel = Acrylic.CreatePanel(gui, { Name = "Loading", Width = WIDTH })
	self._janitor:Add(panel)
	local root = panel.Root
	self.Root = root
	self._janitor:Add(Particles.Ambient(root, { Rate = 5 }))

	-- Header: logo, title + status, percentage ------------------------------------------------------
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 60)
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.LayoutOrder = 1
	header.Parent = panel.Stack

	local logo = Icons.new(header, {
		Icon = Icons.Logo,
		Name = "L",
		Size = 30,
		Tint = false,
		Fallback = "dot",
		Position = UDim2.fromOffset(16, 15),
	})
	self._janitor:Add(logo)

	text(header, {
		Text = "Lucent",
		Font = Theme.Get("FontBold"),
		Size = Theme.Layout.TitleSize,
		Color = Theme.Get("Text"),
		Position = UDim2.fromOffset(58, 12),
		Size2 = UDim2.fromOffset(150, 18),
	})
	self._status = text(header, {
		Text = options.Status or "Setting up",
		Size = Theme.Layout.SubtitleSize,
		Position = UDim2.fromOffset(58, 31),
		Size2 = UDim2.new(1, -150, 0, 16),
	})
	self._percent = text(header, {
		Text = "0%",
		Font = Theme.Get("FontBold"),
		Size = 22,
		Color = Theme.Get("Accent"),
		Align = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 15),
		Size2 = UDim2.fromOffset(80, 28),
	})

	-- Progress bar: an inset well with an accent fill and a soft glow --------------------------------
	local barRow = Instance.new("Frame")
	barRow.Name = "Bar"
	barRow.Size = UDim2.new(1, 0, 0, 18)
	barRow.BackgroundTransparency = 1
	barRow.BorderSizePixel = 0
	barRow.LayoutOrder = 2
	barRow.Parent = panel.Stack

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Position = UDim2.fromOffset(16, 6)
	track.Size = UDim2.new(1, -32, 0, 6)
	track.BackgroundColor3 = Theme.Get("GlassInsetColor")
	track.BackgroundTransparency = Theme.Get("GlassInsetTransparency")
	track.BorderSizePixel = 0
	track.Parent = barRow

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local accent = Theme.Get("Accent")
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	self._fill = fill

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	local fillGradient = Instance.new("UIGradient")
	fillGradient.Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.35), accent)
	fillGradient.Parent = fill

	local glowScale = 0.35
	local expand = Textures.Core * glowScale
	local glow = Textures.NewGlow(fill, glowScale)
	glow.ImageColor3 = accent
	glow.Position = UDim2.fromOffset(-expand, -expand)
	glow.Size = UDim2.new(1, expand * 2, 1, expand * 2)
	self._glow = glow

	-- Footer: the current file on the left, the estimate on the right -------------------------------
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, 0, 0, 34)
	footer.BackgroundTransparency = 1
	footer.BorderSizePixel = 0
	footer.LayoutOrder = 3
	footer.Parent = panel.Stack

	self._file = text(footer, {
		Text = "",
		Position = UDim2.fromOffset(16, 4),
		Size2 = UDim2.new(1, -130, 0, 16),
	})
	self._eta = text(footer, {
		Text = "",
		Align = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 4),
		Size2 = UDim2.fromOffset(110, 16),
	})

	-- The shown percentage uses this value, so the number counts up together with the bar.
	local shown = Instance.new("NumberValue")
	self._shown = shown
	self._janitor:Add(shown)
	self._janitor:Add(shown.Changed:Connect(function(value)
		self._percent.Text = string.format("%d%%", math.floor(value * 100 + 0.5))
	end))

	-- Top-center, and stays there when the screen is resized.
	local function placed(y)
		local width = gui.AbsoluteSize.X
		if width <= 0 then
			local camera = workspace.CurrentCamera
			width = camera and camera.ViewportSize.X or 1280
		end
		return UDim2.fromOffset(math.floor((width - WIDTH) / 2), y)
	end
	self._placed = placed
	self._janitor:Add(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not self._destroyed then
			root.Position = placed(TOP)
		end
	end))

	-- Slide down slightly while fading in.
	root.Position = placed(TOP - 14)
	Animation.To(root, "Show", { GroupTransparency = 0 })
	Animation.To(root, "Glide", { Position = placed(TOP) })

	self:SetProgress(0)
	return self
end

-- fraction: 0..1. The bar and the number animate toward it.
function LoadingUI:SetProgress(fraction)
	if self._destroyed then
		return
	end
	fraction = math.clamp(fraction, 0, 1)
	Animation.To(self._shown, "Glide", { Value = fraction })
	Animation.To(self._fill, "Glide", { Size = UDim2.fromScale(fraction, 1) })
	-- No glow while the bar is empty (it would show as a small blob).
	Animation.To(self._glow, "Smooth", {
		ImageTransparency = fraction > 0 and Theme.Get("GlowTransparency") or 1,
	})
end

function LoadingUI:SetStatus(status)
	if not self._destroyed and not self._failed then
		self._status.Text = status
	end
end

-- The file being currently downloaded.
function LoadingUI:SetFile(path)
	if not self._destroyed and not self._failed then
		self._file.Text = path or ""
	end
end

-- Seconds until the download is finished; nil (not known yet) shows nothing.
function LoadingUI:SetEta(seconds)
	if self._destroyed or self._failed then
		return
	end
	if seconds == nil then
		self._eta.Text = ""
	elseif seconds < 1 then
		self._eta.Text = "Almost done"
	elseif seconds < 60 then
		self._eta.Text = string.format("~%ds left", math.ceil(seconds))
	else
		self._eta.Text = string.format("~%dm %ds left", math.floor(seconds / 60), math.ceil(seconds % 60))
	end
end

-- Fades the panel out and removes it.
function LoadingUI:_dismiss(delay)
	task.delay(delay, function()
		if self._destroyed then
			return
		end
		local fade = Animation.To(self.Root, "Hide", {
			GroupTransparency = 1,
			Position = self._placed(TOP - 10),
		})
		fade.Completed:Once(function()
			self:Destroy()
		end)
	end)
end

-- Everything is downloaded: 100%, "Ready", then the panel fades out by itself.
function LoadingUI:Complete()
	if self._destroyed or self._failed then
		return
	end
	self:SetProgress(1)
	self._status.Text = "Ready"
	self._file.Text = ""
	self._eta.Text = ""
	self:_dismiss(0.8) -- long enough for the bar and the number to reach 100%
end

-- Something could not be downloaded: red text and the reason; the panel removes itself after a few seconds.
function LoadingUI:Fail(message)
	if self._destroyed then
		return
	end
	self._failed = true
	self._status.Text = "Setup failed"
	self._status.TextColor3 = ERROR_COLOR
	self._percent.TextColor3 = ERROR_COLOR
	self._file.Text = message or ""
	self._file.TextColor3 = ERROR_COLOR
	self._file.Size = UDim2.new(1, -32, 0, 16)
	self._eta.Text = ""
	self:_dismiss(12)
end

function LoadingUI:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Cleanup()
end

return LoadingUI
