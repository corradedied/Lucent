-- Shadow: a soft drop shadow that follows a CanvasGroup panel. CanvasGroups clip their children,
-- so the shadow is a sibling kept in sync with the panel's position, size, layer and fade.
-- Configured by the Theme keys ShadowColor, ShadowTransparency, ShadowSize and ShadowOffset.
local import = ...
local Theme = import("Systems/Theme")
local Janitor = import("Systems/Janitor")
local Textures = import("Assets/Textures")
local Quality = import("Systems/Quality")

local Shadow = {}
Shadow.__index = Shadow

-- target: a CanvasGroup that already has its final parent.
function Shadow.new(target)
	local self = setmetatable({}, Shadow)
	self._janitor = Janitor.new()

	local image = Textures.NewGlow(target.Parent, Theme.Get("ShadowSize"))
	image.Name = "Shadow"
	image.ImageColor3 = Theme.Get("ShadowColor")
	self._janitor:Add(image)
	self.Image = image

	local function sync()
		local scale = Theme.Get("ShadowSize")
		local expand = Textures.Core * scale
		local size = target.AbsoluteSize
		image.SliceScale = scale
		image.Size = UDim2.fromOffset(size.X + expand * 2, size.Y + expand * 2)
		image.Position = UDim2.fromOffset(
			target.Position.X.Offset - expand,
			target.Position.Y.Offset - expand + Theme.Get("ShadowOffset")
		)
		image.ZIndex = target.ZIndex - 1
		image.Visible = target.Visible and not Quality.IsLow() -- Low quality: no shadows
		image.ImageTransparency = 1 - (1 - Theme.Get("ShadowTransparency")) * (1 - target.GroupTransparency)
	end
	sync()

	for _, property in ipairs({ "Position", "AbsoluteSize", "ZIndex", "Visible", "GroupTransparency" }) do
		self._janitor:Add(target:GetPropertyChangedSignal(property):Connect(sync))
	end
	self._janitor:Add(Quality.Changed:Connect(sync))
	self._janitor:Add(Theme.Changed:Connect(function(key)
		if key:sub(1, 6) == "Shadow" then
			sync()
		end
	end))

	return self
end

function Shadow:Destroy()
	self._janitor:Cleanup()
end

return Shadow
