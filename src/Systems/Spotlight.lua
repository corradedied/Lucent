-- Spotlight: the attention effect that shows where an option is. It lights up one GuiObject with a neon-style flicker that turns
-- into a pulse: an accent glow, a ring w/a rotating gradient, a circling band of light and ripples that spread outwards.
--
--   local spot = Spotlight.Play(gui, target, { Clip = panelRoot, Duration = 3 })
--   spot:Stop()        -- fades it out early
--
-- The effect is above every panel on the ScreenGui and clipped to the Clip object.
-- It only appears while the target can actually be seen, and ends automatically.
local import = ...
local Theme = import("Systems/Theme")
local Janitor = import("Systems/Janitor")
local Services = import("Systems/Services")
local Quality = import("Systems/Quality")

local RunService = Services.RunService

local Z = 2147480500 -- above the panels, under the tab lists
local PAD = 3 -- the ring sits this far outside the target
local RIPPLE = 16 -- how far a ripple spreads
local RIPPLE_PERIOD = 1.05
local HALOS = 3 -- layers of the glow
local HALO_STEP = 4 -- pixels between them

local Spotlight = {}
Spotlight.__index = Spotlight

local WHITE = Color3.new(1, 1, 1)

-- Whether every ancestor of the object up to the gui is shown.
local function visibility(object, gui)
	local fade = 1
	local node = object
	while node and node ~= gui do
		if node:IsA("GuiObject") and not node.Visible then
			return 0
		end
		if node:IsA("CanvasGroup") then
			fade *= 1 - node.GroupTransparency
		end
		node = node.Parent
	end
	if node ~= gui then
		return 0
	end
	return fade
end

-- How bright the effect is at second t: a stuttering start first -> a steady pulse -> fade out.
local function intensity(t, duration, seed)
	local envelope = math.clamp(t / 0.16, 0, 1) * math.clamp((duration - t) / 0.7, 0, 1)
	local flicker
	if t < 0.85 then
		flicker = math.noise(t * 15, seed, 0.5) > -0.04 and 1 or 0.18
	else
		flicker = 0.78 + 0.22 * math.sin((t - 0.85) * 8.5)
	end
	return envelope * flicker
end

--   Clip       a GuiObject the effect is cut to - default: the whole screen
--   Duration   seconds, default 3
--   Color      default: the theme's accent
--   Corner     corner radius of the ring in pixels (default: the target's own, plus the padding)
function Spotlight.Play(gui, target, options)
	options = options or {}
	local self = setmetatable({}, Spotlight)
	self._janitor = Janitor.new()
	self._destroyed = false
	self._elapsed = 0
	self._duration = options.Duration or 3
	self._stopAt = nil
	self._seed = math.random() * 50

	local color = options.Color or Theme.Get("Accent")
	-- Low quality: the ring and one glow only. No light band, no ripples and the glow is not animated outwards.
	local low = Quality.IsLow()

	-- The clip: moved on the clip object's rectangle, every child is positioned relative to it.
	local clip = Instance.new("Frame")
	clip.Name = "Spotlight"
	clip.BackgroundTransparency = 1
	clip.BorderSizePixel = 0
	clip.ClipsDescendants = true
	clip.Active = false
	clip.ZIndex = Z
	clip.Parent = gui
	self._janitor:Add(clip)

	local box = Instance.new("Frame") -- follows the target
	box.Name = "Box"
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.ZIndex = Z
	box.Parent = clip

	-- the glow: soft outlines that grows outwards
	local halos = {}
	for layer = 1, low and 1 or HALOS do
		local frame = Instance.new("Frame")
		frame.Name = "Halo" .. layer
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.ZIndex = Z
		frame.Parent = box
		local haloCorner = Instance.new("UICorner")
		haloCorner.Parent = frame
		local haloStroke = Instance.new("UIStroke")
		haloStroke.Thickness = 3 + layer * 2
		haloStroke.Color = color
		haloStroke.Transparency = 1
		haloStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		haloStroke.Parent = frame
		halos[layer] = { Frame = frame, Corner = haloCorner, Stroke = haloStroke }
	end

	-- a panel of light over the target, with a band that goes across it
	local wash = Instance.new("Frame")
	wash.Name = "Wash"
	wash.BorderSizePixel = 0
	wash.BackgroundColor3 = color
	wash.BackgroundTransparency = 1
	wash.Size = UDim2.fromScale(1, 1)
	wash.ZIndex = Z + 1
	wash.Parent = box
	local washCorner = Instance.new("UICorner")
	washCorner.Parent = wash
	local band = Instance.new("UIGradient")
	band.Rotation = 20
	band.Color = ColorSequence.new(color, WHITE)
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.65, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Parent = wash

	-- the ring: an accent stroke whose gradient keeps rotating
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Size = UDim2.fromScale(1, 1)
	ring.ZIndex = Z + 2
	ring.Parent = box
	local ringCorner = Instance.new("UICorner")
	ringCorner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = WHITE
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = ring
	local strokeGradient = Instance.new("UIGradient")
	strokeGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.25, WHITE),
		ColorSequenceKeypoint.new(0.5, color),
		ColorSequenceKeypoint.new(0.75, WHITE),
		ColorSequenceKeypoint.new(1, color),
	})
	strokeGradient.Parent = stroke

	-- ripples that spread out the ring
	local ripple = Instance.new("Frame")
	ripple.Name = "Ripple"
	ripple.BackgroundTransparency = 1
	ripple.BorderSizePixel = 0
	ripple.AnchorPoint = Vector2.new(0.5, 0.5)
	ripple.Position = UDim2.fromScale(0.5, 0.5)
	ripple.ZIndex = Z + 2
	ripple.Parent = box
	local rippleCorner = Instance.new("UICorner")
	rippleCorner.Parent = ripple
	local rippleStroke = Instance.new("UIStroke")
	rippleStroke.Thickness = 1.5
	rippleStroke.Color = color
	rippleStroke.Transparency = 1
	rippleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rippleStroke.Parent = ripple

	self._janitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Accent" and not options.Color then
			for _, halo in ipairs(halos) do
				halo.Stroke.Color = value
			end
			wash.BackgroundColor3 = value
			band.Color = ColorSequence.new(value, WHITE)
			rippleStroke.Color = value
			strokeGradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, value),
				ColorSequenceKeypoint.new(0.25, WHITE),
				ColorSequenceKeypoint.new(0.5, value),
				ColorSequenceKeypoint.new(0.75, WHITE),
				ColorSequenceKeypoint.new(1, value),
			})
		end
	end))

	local function corner()
		local radius = options.Corner
		if radius == nil then
			local existing = target:FindFirstChildWhichIsA("UICorner")
			radius = existing and existing.CornerRadius.Offset or Theme.Layout.RowCorner
		end
		return UDim.new(0, radius + PAD)
	end

	local function step(dt)
		self._elapsed += dt
		local t = self._elapsed
		if not target:IsDescendantOf(gui) then
			self:Stop(true)
			return
		end

		-- where the clip and the target are relative to the gui
		local origin = gui.AbsolutePosition
		local bounds = options.Clip
		local clipPosition, clipSize
		if bounds and bounds:IsDescendantOf(gui) then
			clipPosition, clipSize = bounds.AbsolutePosition - origin, bounds.AbsoluteSize
		else
			clipPosition, clipSize = Vector2.zero, gui.AbsoluteSize
		end
		clip.Position = UDim2.fromOffset(clipPosition.X, clipPosition.Y)
		clip.Size = UDim2.fromOffset(clipSize.X, clipSize.Y)

		local position = target.AbsolutePosition - origin - clipPosition
		local size = target.AbsoluteSize
		box.Position = UDim2.fromOffset(position.X - PAD, position.Y - PAD)
		box.Size = UDim2.fromOffset(size.X + PAD * 2, size.Y + PAD * 2)

		local radius = corner()
		ringCorner.CornerRadius = radius
		if not low then
			washCorner.CornerRadius = radius
			rippleCorner.CornerRadius = radius
		end

		-- only while the target can be seen, and fading with the panel that holds it
		local seen = visibility(target, gui)
		local fadeOut = 1
		if self._stopAt then
			fadeOut = math.clamp(1 - (t - self._stopAt) / 0.35, 0, 1)
			if fadeOut <= 0 then
				self:Destroy()
				return
			end
		elseif t >= self._duration then
			self:Destroy()
			return
		end
		local level = intensity(t, self._duration, self._seed) * seen * fadeOut

		for layer, halo in ipairs(halos) do
			local grow = layer * HALO_STEP
			halo.Frame.Size = UDim2.fromOffset(box.AbsoluteSize.X + grow * 2, box.AbsoluteSize.Y + grow * 2)
			halo.Corner.CornerRadius = UDim.new(0, radius.Offset + grow)
			halo.Stroke.Transparency = 1 - level * 0.85 / layer
		end
		stroke.Transparency = 1 - level
		if low then
			return
		end
		wash.BackgroundTransparency = 1 - 0.16 * level
		band.Offset = Vector2.new(((t * 0.85) % 1.6) - 0.8, 0)
		strokeGradient.Rotation = (t * 160) % 360

		local phase = (t % RIPPLE_PERIOD) / RIPPLE_PERIOD
		ripple.Size = UDim2.fromOffset(
			box.AbsoluteSize.X + phase * RIPPLE * 2,
			box.AbsoluteSize.Y + phase * RIPPLE * 2
		)
		rippleStroke.Transparency = 1 - (1 - phase) * 0.7 * level
	end

	self._janitor:Add(RunService.RenderStepped:Connect(step))
	step(0)
	return self
end

-- Fades the effect out early
function Spotlight:Stop(immediate)
	if self._destroyed then
		return
	end
	if immediate then
		self:Destroy()
		return
	end
	if not self._stopAt then
		self._stopAt = self._elapsed
	end
end

function Spotlight:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._janitor:Cleanup()
end

return Spotlight
