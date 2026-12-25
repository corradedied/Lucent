-- Particles: faint dust that drifts behind the content of a few surfaces, using the ParticleEmitter2D class.
--
--   local dust = Particles.Ambient(frame, { Color = accent })     -- frame: preferably a CanvasGroup (clips and fades them)
--   dust:SetEnabled(false)                                        -- stops new ones. those on screen live out their time
--
-- Used only where something is shown for a short time: notifications, dialogs, and the loading panel.
-- At most Particles.Limit emitters run at once (an extra one simply shows nothing until another stops), every
-- emitter has a low rate, and none run on Low quality or when the Theme key ParticleTransparency is 1.
local import = ...
local Theme = import("Systems/Theme")
local Quality = import("Systems/Quality")

local Particles = {}
Particles.__index = Particles

Particles.Limit = 4

Particles.Supported = pcall(function()
	Instance.new("ParticleEmitter2D"):Destroy()
end)

local live = {} -- in the order they were made

local function distribute()
	local free = (Quality.IsLow() or Theme.Get("ParticleTransparency") >= 1) and 0 or Particles.Limit
	for _, handle in ipairs(live) do
		local on = handle._wanted and free > 0
		if on then
			free -= 1
		end
		if handle.Instance.Enabled ~= on then
			handle.Instance.Enabled = on
			if not on and Quality.IsLow() then
				handle.Instance:Clear()
			end
		end
	end
end

function Particles:_restyle()
	-- every particle fades in, stays faint, and fades out
	local base = Theme.Get("ParticleTransparency")
	self.Instance.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, base),
		NumberSequenceKeypoint.new(0.7, math.min(base + 0.1, 1)),
		NumberSequenceKeypoint.new(1, 1),
	})
end

function Particles:SetColor(color)
	if self.Instance then
		self.Instance.Color = ColorSequence.new(color)
	end
end

function Particles:SetEnabled(enabled)
	self._wanted = enabled and true or false
	if self.Instance then
		distribute()
	end
end

function Particles:_release()
	local index = table.find(live, self)
	if index then
		table.remove(live, index)
	end
	self.Instance = nil
	distribute()
end

function Particles:Destroy()
	local instance = self.Instance
	if instance then
		self:_release()
		instance:Destroy()
	end
end

-- options: Color (default the accent), Rate (per second, default 4), Size (pixels, default 5), Speed (pixels per second, default 7),
-- Lifetime (seconds, default 4), ZIndex (default 0, behind the content)
function Particles.Ambient(object, options)
	options = options or {}
	local self = setmetatable({ _wanted = true }, Particles)
	if not Particles.Supported then
		return self
	end
	local speed, lifetime, size = options.Speed or 7, options.Lifetime or 4, options.Size or 5

	local emitter = Instance.new("ParticleEmitter2D" :: any)
	emitter.Name = "Particles"
	emitter.Enabled = false
	emitter.EmissionMode = (Enum :: any).ParticleEmitter2DEmissionMode.BoundingBox
	emitter.Rate = options.Rate or 4
	emitter.Lifetime = NumberRange.new(lifetime * 0.7, lifetime * 1.3)
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = 360
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5, size * 0.3),
		NumberSequenceKeypoint.new(0.5, size, size * 0.4),
		NumberSequenceKeypoint.new(1, size * 0.5, size * 0.3),
	})
	emitter.LockedToParent = true -- they move with a panel that slides in
	emitter.ZIndex = options.ZIndex or 0
	self.Instance = emitter
	self:SetColor(options.Color or Theme.Get("Accent"))
	self:_restyle()

	table.insert(live, self)
	emitter.Destroying:Once(function()
		if self.Instance then
			self:_release()
		end
	end)
	emitter.Parent = object
	distribute()
	return self
end

Theme.Changed:Connect(function(key)
	if key == "ParticleTransparency" then
		for _, handle in ipairs(live) do
			handle:_restyle()
		end
		distribute()
	end
end)
Quality.Changed:Connect(distribute)

return Particles
