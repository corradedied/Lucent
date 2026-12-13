-- Tooltip: the small glass label that appears next to the cursor after hovering an element.
--
--   local detach = Tooltip.Attach(guiObject, function() return "Text to show, or nil for none" end)
--   Tooltip.Refresh(guiObject)   -- re-reads the text (after it changed or went nil) while the tooltip is up
--   detach()                     -- stops watching the object (also happens when it's destroyed)
--
-- Only one tooltip can exist at a time. It hides when the cursor leaves, when the object is pressed, and when it's hidden.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")

local UserInputService = Services.UserInputService

local Tooltip = {}

local DELAY = 0.15 -- seconds the cursor has to be hovered on the object
local OFFSET = Vector2.new(14, 20)
local MAX_WIDTH = 240

local frame, label, stroke
local frameJanitor -- everything that belongs to the current frame: the Theme connection and the frame itself
local owner, getters = nil, setmetatable({}, { __mode = "k" })
local token = 0

local function ensure(gui)
	if frame and frame.Parent then
		frame.Parent = gui
		return
	end
	-- The frame is made again after its ScreenGui was destroyed: release the old one first, so its Theme connection
	-- (w/the old frame and label) don't pile up with every window.
	if frameJanitor then
		frameJanitor:Cleanup()
	end
	frameJanitor = Janitor.new()
	frame = Instance.new("CanvasGroup")
	frame.Name = "Tooltip"
	frame.AutomaticSize = Enum.AutomaticSize.XY
	frame.Size = UDim2.new()
	frame.BackgroundColor3 = Theme.Get("Surface")
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.GroupTransparency = 1
	frame.Active = false
	frame.Visible = false
	frame.ZIndex = 2147483000
	frame.Parent = gui
	local thisFrame = frame
	frameJanitor:Add(thisFrame)
	frameJanitor:Add(function()
		Animation.CancelIn(thisFrame)
	end)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = frame

	label = Instance.new("TextLabel")
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Size = UDim2.new()
	label.BackgroundTransparency = 1
	label.RichText = true
	label.TextWrapped = true
	label.FontFace = Theme.Get("Font")
	label.TextSize = Theme.Get("TextSize") - 1
	label.TextColor3 = Theme.Get("Text")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = frame

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(MAX_WIDTH, math.huge)
	constraint.Parent = label

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 9), UDim.new(0, 9)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	padding.Parent = frame

	stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Color = Theme.Get("Highlight")
	stroke.Transparency = 1 -- a stroke is not part of the CanvasGroup fade, so it's tweened separately
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local thisLabel = label
	frameJanitor:Add(Theme.Changed:Connect(function(key, value)
		if key == "Text" then
			thisLabel.TextColor3 = value
		elseif key == "Surface" then
			thisFrame.BackgroundColor3 = value
		elseif key == "Font" then
			thisLabel.FontFace = value
		end
	end))

	-- If it's ScreenGui was destroyed, free everything now instead of at the next tooltip.
	local ownJanitor = frameJanitor
	thisFrame.Destroying:Once(function()
		if frameJanitor == ownJanitor then
			frame, label, stroke, frameJanitor, owner = nil, nil, nil, nil, nil
			token += 1
		end
		ownJanitor:Cleanup()
	end)
end

local function place()
	if not (frame and frame.Visible) then
		return
	end
	local gui = frame.Parent
	local mouse = UserInputService:GetMouseLocation()
	local view = gui and gui:IsA("ScreenGui") and gui.AbsoluteSize or workspace.CurrentCamera.ViewportSize
	local size = frame.AbsoluteSize
	local x, y = mouse.X + OFFSET.X, mouse.Y + OFFSET.Y
	if x + size.X > view.X - 4 then
		x = mouse.X - size.X - 8
	end
	if y + size.Y > view.Y - 4 then
		y = mouse.Y - size.Y - 8
	end
	frame.Position = UDim2.fromOffset(math.max(4, x), math.max(4, y))
end

function Tooltip.Hide()
	token += 1
	owner = nil
	if frame and frame.Visible then
		local current = token
		Animation.To(stroke, "PageOut", { Transparency = 1 })
		Animation.To(frame, "PageOut", { GroupTransparency = 1 }).Completed:Once(function()
			if current == token then
				frame.Visible = false
			end
		end)
	end
end

local function show(object)
	local getText = getters[object]
	local text = getText and getText()
	if text == nil or text == "" then
		return Tooltip.Hide()
	end
	local gui = object:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui then
		return
	end
	token += 1
	owner = object
	ensure(gui)
	label.Text = tostring(text)
	frame.Visible = true
	place()
	task.defer(place) -- the size is only known after the first layout pass
	Animation.To(frame, "Fast", { GroupTransparency = 0 })
	Animation.To(stroke, "Fast", { Transparency = 0.8 })
	
	return
end

function Tooltip.Refresh(object)
	if owner == object then
		show(object)
	end
end

function Tooltip.Attach(object, getText)
	getters[object] = getText
	local connections = {}
	local hovering = false

	connections[1] = object.MouseEnter:Connect(function()
		hovering = true
		token += 1
		local current = token
		task.delay(DELAY, function()
			if hovering and current == token and owner ~= object then
				show(object)
			end
		end)
	end)
	connections[2] = object.MouseLeave:Connect(function()
		hovering = false
		if owner == object then
			Tooltip.Hide()
		else
			token += 1
		end
	end)
	connections[3] = object.MouseMoved:Connect(function()
		if owner == object then
			place()
		end
	end)
	connections[4] = object.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and owner == object then
			Tooltip.Hide()
		end
	end)

	local detached = false
	local function detach()
		if detached then
			return
		end
		detached = true
		hovering = false
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		getters[object] = nil
		if owner == object then
			Tooltip.Hide()
		end
	end
	connections[5] = object.Destroying:Connect(detach)
	return detach
end

return Tooltip
