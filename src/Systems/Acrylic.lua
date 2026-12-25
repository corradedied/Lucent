-- Acrylic: builds the glass surface every panel shares (translucent fill, light sheen, accent bloom,
-- specular edge, fading rim) and keeps it in sync with the Theme. Acrylic.Blur controls the blur
-- that eases in whenever the menu opens (Systems/Effects/Blur).
local import = ...
local Theme = import("Systems/Theme")
local Blur = import("Systems/Effects/Blur")
local Animation = import("Systems/Animation")
local Shadow = import("Systems/Shadow")
local Quality = import("Systems/Quality")

local Acrylic = {}

Acrylic.Blur = Blur

-- properties: Name, Width, Position, and Blur = priority (number) to put a UIBlur behind the panel.
-- Returns { Root = CanvasGroup, Stack = Frame, Shadow, Blur, Destroy = fn }.
-- Root is the glass surface (fade it with GroupTransparency); parent your content into Stack -
-- an auto-sized vertical list ordered by LayoutOrder.
--
-- The glass is four thin layers under the content, all driven by Theme keys:
--   fill      Surface / SurfaceTransparency - the translucent body (the blurred game shows through)
--   sheen     SheenTransparency - white light pooling in the top-left corner
--   tint      TintTransparency - a faint accent bloom in the bottom-right corner
--   specular  SpecularTransparency - a bright hairline along the top edge
-- plus a 1px rim (StrokeColor / StrokeTransparency) that is bright at the top-left and fades out.
local PANEL_RIM = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.3, 0.6),
	NumberSequenceKeypoint.new(0.7, 0.8),
	NumberSequenceKeypoint.new(1, 0.35),
})

-- Strongest at the start, gone at the end; the layer frame's own BackgroundTransparency is the intensity.
local DIAGONAL = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.5, 0.7),
	NumberSequenceKeypoint.new(1, 1),
})

local SPECULAR = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.15, 0.35),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.85, 0.35),
	NumberSequenceKeypoint.new(1, 1),
})

local function layer(root, name, color, rotation, sequence, transparency)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.ZIndex = 0
	frame.Parent = root

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = sequence
	gradient.Parent = frame
	return frame
end

function Acrylic.CreatePanel(parent, properties)
	local layout = Theme.Layout

	local root = Instance.new("CanvasGroup")
	root.Name = properties.Name or "Panel"
	root.Size = UDim2.fromOffset(properties.Width or layout.PanelWidth, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.Position = properties.Position or UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = Theme.Get("Surface")
	root.BackgroundTransparency = Theme.Get("SurfaceTransparency")
	root.BorderSizePixel = 0
	root.GroupTransparency = 1

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, layout.Corner)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Get("StrokeColor")
	stroke.Transparency = Theme.Get("StrokeTransparency")
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = root

	local rim = Instance.new("UIGradient")
	rim.Rotation = 35
	rim.Transparency = PANEL_RIM
	rim.Parent = stroke

	local white = Color3.new(1, 1, 1)
	local sheen = layer(root, "Sheen", white, 55, DIAGONAL, Theme.Get("SheenTransparency"))
	local tint = layer(root, "Tint", Theme.Get("Accent"), 235, DIAGONAL, Theme.Get("TintTransparency"))
	local specular = layer(root, "Specular", white, 0, SPECULAR, Theme.Get("SpecularTransparency"))
	specular.Size = UDim2.new(1, 0, 0, 1)

	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.Size = UDim2.new(1, 0, 0, 0)
	stack.AutomaticSize = Enum.AutomaticSize.Y
	stack.BackgroundTransparency = 1
	stack.BorderSizePixel = 0
	stack.Parent = root

	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = stack

	-- A UIStroke parented straight to a CanvasGroup is drawn outside the group's canvas, so
	-- GroupTransparency never reaches it.
	local strokeBase = Instance.new("NumberValue")
	strokeBase.Value = Theme.Get("StrokeTransparency")
	local function syncStroke()
		stroke.Transparency = 1 - (1 - strokeBase.Value) * (1 - root.GroupTransparency)
	end
	syncStroke()
	local strokeSync = {
		root:GetPropertyChangedSignal("GroupTransparency"):Connect(syncStroke),
		strokeBase.Changed:Connect(syncStroke),
	}

	local connection = Theme.Changed:Connect(function(key)
		if key == "Surface" then
			Animation.To(root, "Smooth", { BackgroundColor3 = Theme.Get("Surface") })
		elseif key == "SurfaceTransparency" then
			Animation.To(root, "Smooth", { BackgroundTransparency = Theme.Get("SurfaceTransparency") })
		elseif key == "StrokeColor" then
			Animation.To(stroke, "Smooth", { Color = Theme.Get("StrokeColor") })
		elseif key == "StrokeTransparency" then
			Animation.To(strokeBase, "Smooth", { Value = Theme.Get("StrokeTransparency") })
		elseif key == "SheenTransparency" then
			Animation.To(sheen, "Smooth", { BackgroundTransparency = Theme.Get("SheenTransparency") })
		elseif key == "TintTransparency" then
			Animation.To(tint, "Smooth", { BackgroundTransparency = Theme.Get("TintTransparency") })
		elseif key == "SpecularTransparency" then
			Animation.To(specular, "Smooth", { BackgroundTransparency = Theme.Get("SpecularTransparency") })
		elseif key == "Accent" then
			Animation.To(tint, "Smooth", { BackgroundColor3 = Theme.Get("Accent") })
		end
	end)

	root.Parent = parent
	local shadow = Shadow.new(root)
	local blur = properties.Blur and Blur.Attach(root, { Priority = properties.Blur }) or nil

	-- Low quality: the sheen, tint and specular layers (three frames with gradients per panel) are not drawn.
	local function applyQuality()
		local full = not Quality.IsLow()
		sheen.Visible = full
		tint.Visible = full
		specular.Visible = full
	end
	applyQuality()
	local qualityConnection = Quality.Changed:Connect(applyQuality)

	return {
		Root = root,
		Stack = stack,
		Shadow = shadow,
		Blur = blur,
		Destroy = function()
			connection:Disconnect()
			qualityConnection:Disconnect()
			for _, sync in ipairs(strokeSync) do
				sync:Disconnect()
			end
			strokeBase:Destroy()
			shadow:Destroy()
			if blur then
				blur:Destroy()
			end
			root:Destroy()
		end,
	}
end

return Acrylic
