-- Depth: an inset UIShadow that makes an element look carved in or raised. It's drawn inside of the object, never around it: the drop
-- shadows behind the panels are Systems/Shadow.
--
--   Depth.Apply(track, "Well")       -- dark under the top edge: toggles and checkboxes
--   Depth.Apply(knob, "Knob")        -- shaded at the bottom, so a circle looks round
--   Depth.Apply(button, "Button")    -- shaded at the bottom and the sides, a raised pane
--   Depth.Apply(body, "Surface")     -- a wide, soft one along the inside of a menu or a dialog
--
-- A third argument makes it lighter: Depth.Apply(row, "Button", 0.5) is half as dark.
-- The object needs its own UICorner. UIShadow ignores the GroupTransparency of the CanvasGroup it's parented to, so for a
-- panel use Depth.Inside(root, "Surface"), which puts it on a frame inside of the group.
local import = ...
local Theme = import("Systems/Theme")
local Quality = import("Systems/Quality")

local Depth = {}

Depth.Supported = pcall(function()
	Instance.new("UIShadow"):Destroy()
end)

-- Strength: how much of InsetShadowTransparency's darkness the kind gets
Depth.Kinds = {
	Well = { Blur = 7, Offset = 3, Strength = 1 },
	Knob = { Blur = 6, Offset = -3, Strength = 0.75 },
	Button = { Blur = 10, Offset = -3, Strength = 0.95 },
	Surface = { Blur = 26, Offset = -4, Strength = 1.4 }, -- menus and dialogs are dark already so they need more
}

local live = {} -- [UIShadow] = its strength

local function refresh(shadow, strength)
	local alpha = math.clamp((1 - Theme.Get("InsetShadowTransparency")) * strength, 0, 1)
	shadow.Color = Theme.Get("ShadowColor")
	shadow.Transparency = 1 - alpha
	shadow.Enabled = alpha > 0 and not Quality.IsLow()
end

local function refreshAll()
	for shadow, strength in pairs(live) do
		refresh(shadow, strength)
	end
end

-- Returns the UIShadow
function Depth.Apply(object, kindName, amount)
	local kind = Depth.Kinds[kindName]
	assert(kind, 'Lucent: unknown depth (use "Well", "Knob", "Button" or "Surface")')
	if not Depth.Supported then
		return nil
	end
	local shadow = Instance.new("UIShadow")
	shadow.Name = "Depth"
	shadow.Inset = true
	shadow.BlurRadius = UDim.new(0, kind.Blur)
	shadow.Offset = UDim2.fromOffset(0, kind.Offset)
	local strength = kind.Strength * (amount or 1)
	refresh(shadow, strength)
	live[shadow] = strength
	shadow.Destroying:Once(function()
		live[shadow] = nil
	end)
	shadow.Parent = object
	return shadow
end

-- For a panel (CanvasGroup w/UICorner): the shadow is on a frame that fills it, behind the content, so it fades with the panel.
function Depth.Inside(root, kindName, amount)
	local frame = Instance.new("Frame")
	frame.Name = "Inside"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.ZIndex = 0
	local rounding = root:FindFirstChildOfClass("UICorner")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = rounding and rounding.CornerRadius or UDim.new(0, Theme.Layout.Corner)
	corner.Parent = frame
	frame.Parent = root
	return Depth.Apply(frame, kindName, amount)
end

Theme.Changed:Connect(function(key)
	if key == "InsetShadowTransparency" or key == "ShadowColor" then
		refreshAll()
	end
end)
Quality.Changed:Connect(refreshAll)

return Depth
