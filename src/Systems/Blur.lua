-- Blur: the animated acrylic backdrop shown while the menu is open.
-- A BlurEffect eases from 0 to Theme "BlurSize" and a dark tint fades in
-- behind the panels; closing the menu reverses both, then switches the effect off.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")
local Quality = import("Systems/Quality")

local Blur = {}
Blur.__index = Blur

local function randomName()
	local chars = {}
	for index = 1, 10 do
		chars[index] = string.char(math.random(97, 122))
	end
	return table.concat(chars)
end

-- gui: the ScreenGui that receives the tint. options: Enabled (default true), Size (default Theme "BlurSize")
function Blur.new(gui, options)
	options = options or {}
	local self = setmetatable({}, Blur)
	self._janitor = Janitor.new()
	self._token = 0
	self.Enabled = options.Enabled ~= false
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
		elseif (key == "BlurSize" or key == "BackdropTransparency") and self.Visible then
			self:_apply()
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

	return self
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
	local blurOn = self.Visible and self.Enabled and not Quality.IsLow()
	local size = blurOn and math.clamp(self.Size or Theme.Get("BlurSize"), 0, 56) or 0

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

-- Turns the blur itself on/off (the tint is controlled by Theme "BackdropTransparency").
function Blur:SetEnabled(enabled)
	self.Enabled = enabled and true or false
	self:_apply()
end

-- Overrides Theme "BlurSize" for this window; nil goes back to following the theme.
function Blur:SetSize(size)
	self.Size = size
	if self.Visible then
		self:_apply()
	end
end

function Blur:Destroy()
	self._token += 1
	self._janitor:Cleanup()
end

return Blur
