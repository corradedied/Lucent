-- Acrylic: builds the glass surface every panel shares (tinted translucent fill, hairline stroke,
-- top-down sheen) and keeps it in sync with the Theme. Acrylic.Blur is the animated background
-- blur that eases in behind the panels whenever the menu opens.
local import = ...
local Theme = import("Systems/Theme")
local Blur = import("Systems/Blur")

local Acrylic = {}

Acrylic.Blur = Blur

-- Returns { Root = CanvasGroup, Stack = Frame, Destroy = fn }.
-- Root is the glass surface (fade it with GroupTransparency); parent your content into Stack -
-- an auto-sized vertical list ordered by LayoutOrder.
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

	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 0
	sheen.Parent = root

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, Theme.Get("SheenTransparency")),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = sheen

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

	local connection = Theme.Changed:Connect(function(key)
		if key == "Surface" then
			root.BackgroundColor3 = Theme.Get("Surface")
		elseif key == "SurfaceTransparency" then
			root.BackgroundTransparency = Theme.Get("SurfaceTransparency")
		elseif key == "StrokeColor" then
			stroke.Color = Theme.Get("StrokeColor")
		elseif key == "StrokeTransparency" then
			stroke.Transparency = Theme.Get("StrokeTransparency")
		elseif key == "SheenTransparency" then
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, Theme.Get("SheenTransparency")),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end)

	root.Parent = parent

	return {
		Root = root,
		Stack = stack,
		Destroy = function()
			connection:Disconnect()
			root:Destroy()
		end,
	}
end

return Acrylic
