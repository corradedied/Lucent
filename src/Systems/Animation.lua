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
	Glide = TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), -- sizes and positions
	Page = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), -- page fade-in
	PageOut = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), -- page / text fade-out
	Line = TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), -- underline grows
	LineOut = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), -- underline shrinks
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

-- Sets properties immediately. Unlike assigning them directly, this first cancels any running same-property
-- tweens, so a snap is never overridden by an in-progress animation.
function Animation.Snap(instance, properties)
	local record = active[instance]
	for property, value in pairs(properties) do
		local running = record and record[property]
		if running then
			record[property] = nil
			running:Cancel()
		end
		instance[property] = value
	end
end

local textTokens = setmetatable({}, { __mode = "k" })

-- Changes a TextLabel/TextButton's text with a fade: out, swap, back in. Repeated calls keep only the
-- latest text. Pass instant = true to skip the animation.
function Animation.SetText(label, text, instant)
	text = tostring(text)
	local token = (textTokens[label] or 0) + 1
	textTokens[label] = token

	if instant or not label.Parent then
		label.Text = text
		Animation.To(label, "Instant", { TextTransparency = 0 })
		return
	end
	if label.Text == text then
		Animation.To(label, "Smooth", { TextTransparency = 0 })
		return
	end

	local fade = Animation.To(label, "PageOut", { TextTransparency = 1 })
	fade.Completed:Once(function()
		if token ~= textTokens[label] then
			return
		end
		label.Text = text
		Animation.To(label, "Smooth", { TextTransparency = 0 })
	end)
end

return Animation
