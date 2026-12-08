-- Chevron: the right-facing arrow on tab rows and panel headers via Lucide's "chevron-right" image (Icons.Builtin)
-- Rotating it 90 degrees turns it into a down arrow, which is how open tabs are shown.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Icons = import("Assets/Icons")

local Chevron = {}
Chevron.__index = Chevron

Chevron.Asset = "lucent:chevron-right"

-- properties: Color, Position, AnchorPoint, Rotation
function Chevron.new(parent, properties)
	local self = setmetatable({}, Chevron)

	-- Icons.new handles loading, tinting and the fade-in. If the asset ever fails to load, it falls
	-- back to a small dot instead of an empty slot.
	self._icon = Icons.new(parent, {
		Icon = Chevron.Asset,
		Name = "Chevron",
		Size = Theme.Layout.IconSize,
		Color = properties.Color or Theme.Get("TextMuted"),
		AnchorPoint = properties.AnchorPoint or Vector2.new(0.5, 0.5),
		Position = properties.Position or UDim2.fromScale(0.5, 0.5),
		Fallback = "dot",
	})

	local root = self._icon.Root
	root.Name = "Chevron"
	root.Rotation = properties.Rotation or 0
	self.Root = root

	return self
end

function Chevron:SetRotation(degrees, animate)
	if animate == false then
		Animation.Snap(self.Root, { Rotation = degrees })
	else
		Animation.To(self.Root, "Smooth", { Rotation = degrees })
	end
end

function Chevron:SetColor(color)
	self._icon:SetColor(color, "Fast")
end

function Chevron:Destroy()
	self._icon:Destroy()
end

return Chevron
