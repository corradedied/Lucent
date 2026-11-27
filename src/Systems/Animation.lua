-- Animation: shared tween presets + a helper that cancels conflicting tweens on the same property.
local import = ...
local Services = import("Systems/Services")
local TweenService = Services.TweenService

local Animation = {}

Animation.Presets = {
	Instant = TweenInfo.new(0),
	Fast = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Expand = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Collapse = TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut),
	Show = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), -- menu fades in
	Hide = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), -- menu fades out
	BlurIn = TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	BlurOut = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

local active = setmetatable({}, { __mode = "k" }) -- [instance] = { [property] = tween }

-- Tweens properties on instance. Cancel in-progress same-property tweens
function Animation.To(instance, info, properties)
	if type(info) == "string" then
		info = Animation.Presets[info] or Animation.Presets.Smooth
	end

	local record = active[instance]
	if not record then
		record = {}
		active[instance] = record
	end

	for property in pairs(properties) do
		local running = record[property]
		if running then
			running:Cancel()
			record[property] = nil
		end
	end

	local tween = TweenService:Create(instance, info, properties)
	for property in pairs(properties) do
		record[property] = tween
	end

	tween.Completed:Once(function()
		for property in pairs(properties) do
			if record[property] == tween then
				record[property] = nil
			end
		end
	end)

	tween:Play()
	return tween
end

return Animation
