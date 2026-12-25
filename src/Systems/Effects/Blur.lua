-- Blur: the frosted background of the panels, plus the dark tint behind the open menu.
--
-- There are two blurs:
--   native   UIBlur, the main one. It blurs what is behind one panel, the game, and the UI under it.
--   screen   a BlurEffect in Lighting that blurs the whole game. The fallback.
-- UIBlur can already be created in the game but Roblox doesn't draw it yet (it's in Studio beta), and a script can't tell whether
-- it was drawn. So the "Auto" mode uses both until Blur.Released is set to true and only apply UIBlur after that.
--
--   Blur.Attach(panelRoot, { Priority = 1 })     -- gives a GuiObject a native blur
--   Blur.new(gui, { Enabled, Mode, Size })       -- the controller of the menu's blur and tint (window.Blur)
--
-- Roblox draws at most 10 UIBlurs, covering 1.5 times the screen together. Lucent decides itself which panels get one, so it's
-- always the ones in front: highest Priority first, then highest ZIndex.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")
local Quality = import("Systems/Quality")

local Blur = {}
Blur.__index = Blur

Blur.Released = false -- true when live clients draw UIBlur: "Auto" then stops using the BlurEffect
Blur.Limit = 9 -- one less than Roblox's own limit, so a blur of the game itself can still be drawn
Blur.AreaLimit = 1.5 -- screens

Blur.Supported = pcall(function()
	Instance.new("UIBlur"):Destroy()
end)

Blur.Modes = { "Auto", "Native", "Screen" }

-- Native: one UIBlur per panel ------------------------------------------------------------------------------------------------

local Native = {}
Native.__index = Native

local handles = {} -- [handle] = true
local nativeOn = false -- set by the controller of the menu
local scheduled = false

local function strength()
	local value = Theme.Get("BlurStrength")
	local ok, item = pcall(function()
		return typeof(value) == "EnumItem" and value or (Enum :: any).UIBlurStrength[value]
	end)
	return ok and item or (Enum :: any).UIBlurStrength.Heavy
end

local function visibleArea(object, screen)
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	local width = math.min(position.X + size.X, screen.X) - math.max(position.X, 0)
	local height = math.min(position.Y + size.Y, screen.Y) - math.max(position.Y, 0)
	return math.max(width, 0) * math.max(height, 0) / math.max(screen.X * screen.Y, 1)
end

local function distribute()
	scheduled = false
	local wanted = {}
	for handle in pairs(handles) do
		if handle:_wants() then
			table.insert(wanted, handle)
		else
			handle.Instance.Enabled = false
		end
	end
	table.sort(wanted, function(a, b)
		if a.Priority ~= b.Priority then
			return a.Priority > b.Priority
		end
		return a.Object.ZIndex > b.Object.ZIndex
	end)

	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize or Vector2.new(1280, 720)
	local count, area = 0, 0
	for _, handle in ipairs(wanted) do
		local size = visibleArea(handle.Object, screen)
		local fits = size > 0 and count < Blur.Limit and area + size <= Blur.AreaLimit
		if fits then
			count += 1
			area += size
		end
		handle.Instance.Enabled = fits
	end
end

local function schedule()
	if not scheduled then
		scheduled = true
		task.defer(distribute)
	end
end

function Native:_shown()
	local object = self.Object
	return object:IsA("CanvasGroup") and 1 - object.GroupTransparency or self._level
end

function Native:_wants()
	return nativeOn and not Quality.IsLow() and self.Object.Visible and self:_shown() > 0.01
end

function Native:_refresh()
	self.Instance.Transparency = 1 - (1 - Theme.Get("BlurTransparency")) * self:_shown()
end

function Native:_restyle()
	self.Instance.Strength = strength()
	self.Instance.Color = Theme.Get("BlurColor")
	self:_refresh()
end

-- How much of the blur shows (0 to 1) for an object that isn't a CanvasGroup. A CanvasGroup's own GroupTransparency is used.
function Native:SetLevel(level)
	local before = self._level > 0.01
	self._level = level
	if self.Instance then
		self:_refresh()
		if before ~= (level > 0.01) then
			schedule()
		end
	end
end

function Native:Destroy()
	handles[self] = nil
	if self._janitor then
		self._janitor:Cleanup()
		self._janitor = nil
		self.Instance = nil
		schedule()
	end
end

-- object: a GuiObject in a ScreenGui with a transparent background. It must not be inside a CanvasGroup.
function Blur.Attach(object, options)
	options = options or {}
	local self = setmetatable({ Object = object, Priority = options.Priority or 1, _level = options.Level or 1 }, Native)
	if not Blur.Supported then
		return self
	end
	local janitor = Janitor.new()
	self._janitor = janitor

	local instance = Instance.new("UIBlur" :: any)
	instance.Name = "Blur"
	instance.Enabled = false
	self.Instance = janitor:Add(instance)
	self:_restyle()
	instance.Parent = object
	handles[self] = true

	for _, property in ipairs({ "Visible", "ZIndex", "AbsoluteSize" }) do
		janitor:Add(object:GetPropertyChangedSignal(property):Connect(schedule))
	end
	if object:IsA("CanvasGroup") then
		local shown = self:_shown() > 0.01
		janitor:Add(object:GetPropertyChangedSignal("GroupTransparency"):Connect(function()
			self:_refresh()
			local now = self:_shown() > 0.01
			if now ~= shown then
				shown = now
				schedule()
			end
		end))
	end
	janitor:Add(object.Destroying:Once(function()
		self:Destroy()
	end))
	schedule()
	return self
end

Theme.Changed:Connect(function(key)
	if key == "BlurStrength" or key == "BlurColor" or key == "BlurTransparency" then
		for handle in pairs(handles) do
			handle:_restyle()
		end
	end
end)
Quality.Changed:Connect(schedule)

-- The menu's controller. turns the native blurs on, runs the fallback, and fades the tint -----------------------------------------

local function randomName()
	local chars = {}
	for index = 1, 10 do
		chars[index] = string.char(math.random(97, 122))
	end
	return table.concat(chars)
end

-- true / false / "Auto" / "Native" / "Screen" -> enabled, mode
local function parse(value, current)
	if type(value) == "string" then
		for _, mode in ipairs(Blur.Modes) do
			if string.lower(mode) == string.lower(value) then
				return true, mode
			end
		end
		warn(('Lucent: %q is not a blur mode (use "Auto", "Native", "Screen", true or false), using "Auto"'):format(value))
		return true, "Auto"
	end
	return value and true or false, current or "Auto"
end

-- gui: the ScreenGui that receives the tint.
-- options: Enabled (default true; a mode name also works), Size (of the screen blur, default Theme "BlurSize")
function Blur.new(gui, options)
	options = options or {}
	local self = setmetatable({}, Blur)
	self._janitor = Janitor.new()
	self._token = 0
	self.Enabled, self.Mode = parse(options.Enabled == nil and true or options.Enabled)
	self.Size = options.Size -- nil follows Theme "BlurSize"
	self.Visible = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Theme.Get("BackdropColor")
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 0
	backdrop.Visible = false
	backdrop.Parent = gui
	self._janitor:Add(backdrop)
	self.Backdrop = backdrop

	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key == "BackdropColor" then
			backdrop.BackgroundColor3 = Theme.Get("BackdropColor")
		elseif key == "BlurSize" or key == "BackdropTransparency" then
			self:_syncNative()
			if self.Visible then
				self:_apply()
			end
		end
	end))

	self._janitor:Add(Quality.Changed:Connect(function()
		if self.Visible then
			self:_apply()
		end
	end))

	self._janitor:Add(function()
		if self.Effect then
			self.Effect:Destroy()
			self.Effect = nil
		end
	end)

	self:_syncNative()
	return self
end

function Blur:_size()
	return math.clamp(self.Size or Theme.Get("BlurSize"), 0, 56)
end

-- The native blurs fade with their panels, so they only have to know whether they're allowed at all.
function Blur:_syncNative()
	nativeOn = Blur.Supported and self.Enabled and self.Mode ~= "Screen" and self:_size() > 0
	schedule()
end

function Blur:_usesScreen()
	return self.Mode == "Screen" or not Blur.Supported or (self.Mode == "Auto" and not Blur.Released)
end

-- The effect is created when needed and rebuilt if the game removed it.
function Blur:_getEffect()
	local effect = self.Effect
	if effect and effect.Parent then
		return effect
	end

	effect = Instance.new("BlurEffect")
	effect.Name = randomName()
	effect.Size = 0
	effect.Enabled = false
	effect.Parent = Services.Lighting
	self.Effect = effect
	return effect
end

function Blur:_apply()
	self._token += 1
	local token = self._token

	-- Low quality: no blurs
	local blurOn = self.Visible and self.Enabled and self:_usesScreen() and not Quality.IsLow()
	local size = blurOn and self:_size() or 0

	-- A BlurEffect is only made when it's needed. Never on Low quality, unless one was made before and has to fade out.
	local effect = (blurOn or self.Effect) and self:_getEffect() or nil
	if effect then
		if blurOn then
			effect.Enabled = true
		end
		local tween = Animation.To(effect, blurOn and "BlurIn" or "BlurOut", { Size = size })
		if not blurOn then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and token == self._token then
					effect.Enabled = false
				end
			end)
		end
	end

	local backdrop = self.Backdrop
	local dim = Theme.Get("BackdropTransparency")
	if self.Visible and dim < 1 then
		backdrop.Visible = true
		Animation.To(backdrop, "BlurIn", { BackgroundTransparency = dim })
	else
		local fade = Animation.To(backdrop, "BlurOut", { BackgroundTransparency = 1 })
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and token == self._token then
				backdrop.Visible = false
			end
		end)
	end
end

-- Eases the blur + tint in (true) or out (false).
function Blur:SetVisible(visible)
	self.Visible = visible and true or false
	self:_apply()
end

-- Turns the blur on/off, or picks the mode: "Auto", "Native", or "Screen". The tint is controlled by Theme's BackdropTransparency.
function Blur:SetEnabled(enabled)
	self.Enabled, self.Mode = parse(enabled, self.Mode)
	self:_syncNative()
	self:_apply()
end

-- Overrides Theme's BlurSize. nil goes back to using the theme. 0 turns disables the native blurs.
function Blur:SetSize(size)
	self.Size = size
	self:_syncNative()
	if self.Visible then
		self:_apply()
	end
end

function Blur:Destroy()
	self._token += 1
	nativeOn = false
	schedule()
	self._janitor:Cleanup()
end

return Blur
