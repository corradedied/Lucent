-- Chevron: the right-facing arrow drawn from two rounded bars (no font or asset needed).
-- Rotating it 90 degrees turns it into a down arrow, which is how open tabs are shown.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")

local Chevron = {}
Chevron.__index = Chevron

-- properties: Color, Position, AnchorPoint, Rotation
function Chevron.new(parent, properties)
	local self = setmetatable({}, Chevron)

	local root = Instance.new("Frame")
	root.Name = "Chevron"
	root.Size = UDim2.fromOffset(14, 14)
	root.AnchorPoint = properties.AnchorPoint or Vector2.new(0.5, 0.5)
	root.Position = properties.Position or UDim2.fromScale(0.5, 0.5)
	root.Rotation = properties.Rotation or 0
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = parent

	self.Root = root
	self._arms = {}

	local color = properties.Color or Theme.Get("TextMuted")
	for _, arm in ipairs({ { y = 4.5, rotation = 45 }, { y = 9.5, rotation = -45 } }) do
		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromOffset(7, 2)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromOffset(7, arm.y)
		bar.Rotation = arm.rotation
		bar.BackgroundColor3 = color
		bar.BorderSizePixel = 0
		bar.Parent = root

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = bar

		table.insert(self._arms, bar)
	end

	return self
end

function Chevron:SetRotation(degrees, animate)
	if animate == false then
		self.Root.Rotation = degrees
	else
		Animation.To(self.Root, "Smooth", { Rotation = degrees })
	end
end

function Chevron:SetColor(color)
	for _, bar in ipairs(self._arms) do
		Animation.To(bar, "Fast", { BackgroundColor3 = color })
	end
end

function Chevron:Destroy()
	self.Root:Destroy()
end

return Chevron
