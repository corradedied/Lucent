-- Image: a static picture for a tab or panel, with optional tinting, cropping and sizing. For player thumbnails, game icons,
-- rbxassetid images, branding, etc...
--
--	local image = Image.new(tab:GetContainer(), { Image = "rbxassetid://135666356081915", Height = 160 })
--	-- or, from a tab / sub-tab: tab:AddImage({ Image = "rbxassetid://135666356081915", Height = 160 })
--
-- Config:
--	Image                   an asset id (12345 or "12345"), an "rbxassetid://" / "http://www.roblox.com/asset/?id=" link, or the path
--	                        a getcustomasset() call returned (default "" = nothing is shown)
--	Transparency            transparency of the picture, 0-1 (default 0)
--	BackgroundTransparency  transparency of the well behind the picture, 0-1 (default 0)
--	TintColor               color the picture is multiplied with (default Color3.new(1, 1, 1) = untouched). Color works too
--	Height                  height of the frame in pixels; it's always as wide as the panel (default 200)
--	RectOffset              Vector2: where in the picture the shown part starts, in pixels (default Vector2.zero)
--	RectSize                Vector2: how big the shown part is, in pixels (default Vector2.zero = the whole picture)
--	ScaleType               Enum.ScaleType, or its name as a string, e.g. "Crop" (default Enum.ScaleType.Fit)
--	Callback                called with the new image when changed via SetImage (default function() end)
--	Visible                 whether the image is shown (default true)
--
-- Methods: SetImage, SetTransparency, SetBackgroundTransparency, SetTintColor (SetColor is the same), SetHeight, SetRectOffset,
-- SetRectSize, SetScaleType, SetVisible, Destroy. Everything animates by default; pass false as the last argument to snap
-- instead.
--
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Janitor = import("Systems/Janitor")

local Image = {}
Image.__index = Image

local DEFAULT_HEIGHT = 200
local MIN_HEIGHT = 1
local MAX_HEIGHT = 2000
local CORNER = 6

local function noop() end

local function callSafely(callback, ...)
	if type(callback) ~= "function" then
		return
	end
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Lucent] Image callback error: " .. tostring(err))
	end
end

-- 12345, "12345" -> "rbxassetid://12345"; any other text (a link, a custom asset path) stays as it is; nil -> "".
local function toImage(value)
	if value == nil then
		return ""
	end
	if type(value) == "number" then
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	assert(type(value) == "string", "Lucent: an Image must be an asset id or a link")
	local digits = value:match("^%s*(%d+)%s*$")
	if digits then
		return "rbxassetid://" .. digits
	end
	return value
end

local function toUnit(value, name, default)
	if value == nil then
		return default
	end
	assert(type(value) == "number", ("Lucent: an Image %s must be a number from 0 to 1"):format(name))
	return math.clamp(value, 0, 1)
end

local function toColor(value)
	if value == nil then
		return Color3.new(1, 1, 1)
	end
	assert(typeof(value) == "Color3", "Lucent: an Image TintColor must be a Color3")
	return value
end

local function toHeight(value)
	if value == nil then
		return DEFAULT_HEIGHT
	end
	assert(type(value) == "number", "Lucent: an Image Height must be a number")
	return math.clamp(math.floor(value + 0.5), MIN_HEIGHT, MAX_HEIGHT)
end

local function toVector(value, name)
	if value == nil then
		return Vector2.zero
	end
	assert(typeof(value) == "Vector2", ("Lucent: an Image %s must be a Vector2"):format(name))
	return value
end

local function toScaleType(value)
	if value == nil then
		return Enum.ScaleType.Fit
	end
	if typeof(value) == "EnumItem" and value.EnumType == Enum.ScaleType then
		return value
	end
	if type(value) == "string" and Enum.ScaleType[value] then
		return Enum.ScaleType[value]
	end
	error("Lucent: an Image ScaleType must be an Enum.ScaleType or its name, e.g. \"Crop\"", 0)
end

local function set(instance, properties, animate)
	if animate == false then
		Animation.Snap(instance, properties)
	else
		Animation.To(instance, "Smooth", properties)
	end
end

function Image.new(parent, config)
	assert(typeof(parent) == "Instance", "Lucent: Image.new expects the Instance to parent the image to")
	if config == nil then
		config = {}
	elseif type(config) ~= "table" then
		config = { Image = config } -- Image.new(parent, "rbxassetid://123") is enough
	end

	local self = setmetatable({}, Image)

	self.Image = toImage(config.Image)
	self.Transparency = toUnit(config.Transparency, "Transparency", 0)
	self.BackgroundTransparency = toUnit(config.BackgroundTransparency, "BackgroundTransparency", 0)
	self.TintColor = toColor(config.TintColor ~= nil and config.TintColor or config.Color)
	self.Height = toHeight(config.Height)
	self.RectOffset = toVector(config.RectOffset, "RectOffset")
	self.RectSize = toVector(config.RectSize, "RectSize")
	self.ScaleType = toScaleType(config.ScaleType)
	self.Visible = config.Visible ~= false
	self.Callback = type(config.Callback) == "function" and config.Callback or noop
	self._janitor = Janitor.new()
	self._destroyed = false
	self._visibleToken = 0

	-- The root is the cell in the panel: full width, as tall as Height. Hiding it makes the panel close the gap.
	local root = Instance.new("Frame")
	root.Name = "Image"
	root.Size = UDim2.new(1, 0, 0, self.Height)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Visible = self.Visible

	-- A CanvasGroup so the whole image fades as one when it's visibility is toggled.
	local fade = Instance.new("CanvasGroup")
	fade.Name = "Fade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.GroupTransparency = self.Visible and 0 or 1
	fade.Parent = root
	self._fade = fade

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CORNER)
	corner.Parent = fade

	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.Size = UDim2.fromScale(1, 1)
	picture.BorderSizePixel = 0
	picture.BackgroundColor3 = Theme.Get("GlassInsetColor")
	picture.BackgroundTransparency = self.BackgroundTransparency
	picture.Image = self.Image
	picture.ImageTransparency = self.Transparency
	picture.ImageColor3 = self.TintColor
	picture.ImageRectOffset = self.RectOffset
	picture.ImageRectSize = self.RectSize
	picture.ScaleType = self.ScaleType
	picture.Parent = fade
	self._picture = picture

	root.Parent = parent
	self.Root = root
	self.Instance = picture

	-- If it's destroyed externally (the tab was removed, the window was destroyed...), release the connections.
	self._janitor:Add(root.Destroying:Connect(function()
		self:_release()
	end))

	self._janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "GlassInsetColor" then
			Animation.To(picture, "Smooth", { BackgroundColor3 = value })
		end
	end))

	return self
end

-- Shows another picture. The Callback runs when it's image has really changed.
function Image:SetImage(image)
	if self._destroyed then
		return
	end
	image = toImage(image)
	if image == self.Image then
		return
	end
	self.Image = image
	self._picture.Image = image
	callSafely(self.Callback, image)
end

function Image:SetTransparency(transparency, animate)
	if self._destroyed then
		return
	end
	self.Transparency = toUnit(transparency, "Transparency", 0)
	set(self._picture, { ImageTransparency = self.Transparency }, animate)
end

function Image:SetBackgroundTransparency(transparency, animate)
	if self._destroyed then
		return
	end
	self.BackgroundTransparency = toUnit(transparency, "BackgroundTransparency", 0)
	set(self._picture, { BackgroundTransparency = self.BackgroundTransparency }, animate)
end

function Image:SetTintColor(color, animate)
	if self._destroyed then
		return
	end
	self.TintColor = toColor(color)
	set(self._picture, { ImageColor3 = self.TintColor }, animate)
end

Image.SetColor = Image.SetTintColor

function Image:SetHeight(height, animate)
	if self._destroyed then
		return
	end
	self.Height = toHeight(height)
	set(self.Root, { Size = UDim2.new(1, 0, 0, self.Height) }, animate)
end

function Image:SetRectOffset(offset)
	if self._destroyed then
		return
	end
	self.RectOffset = toVector(offset, "RectOffset")
	self._picture.ImageRectOffset = self.RectOffset
end

function Image:SetRectSize(size)
	if self._destroyed then
		return
	end
	self.RectSize = toVector(size, "RectSize")
	self._picture.ImageRectSize = self.RectSize
end

function Image:SetScaleType(scaleType)
	if self._destroyed then
		return
	end
	self.ScaleType = toScaleType(scaleType)
	self._picture.ScaleType = self.ScaleType
end

-- Fades the image in or out. Hiding takes its space away (once the fade is over), showing gives it back first.
function Image:SetVisible(visible, animate)
	visible = visible ~= false
	if self._destroyed or self.Visible == visible then
		return
	end
	self.Visible = visible
	self._visibleToken += 1
	local token = self._visibleToken

	if visible then
		self.Root.Visible = true
		set(self._fade, { GroupTransparency = 0 }, animate)
	elseif animate == false then
		Animation.Snap(self._fade, { GroupTransparency = 1 })
		self.Root.Visible = false
	else
		Animation.To(self._fade, "Smooth", { GroupTransparency = 1 }).Completed:Once(function()
			if token == self._visibleToken and not self._destroyed then
				self.Root.Visible = false
			end
		end)
	end
end

-- Stops the image: later theme changes do nothing and its connections are dropped.
function Image:_release()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Cleanup()
end

function Image:Destroy()
	if self._destroyed then
		return
	end
	self:_release()
	self.Root:Destroy()
end

return Image
