-- Draggable: drag target by handle (mouse + touch). A press that barely moves counts as a click.
local import = ...
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")
local UserInputService = Services.UserInputService

local CLICK_THRESHOLD = 4 -- pixels

local Draggable = {}
Draggable.__index = Draggable

-- Clamps a position. With margin the frame may leave the screen but margin pixels stay
-- reachable; without it the frame stays fully on screen.
function Draggable.Clamp(position, size, bounds, margin)
	if margin then
		return Vector2.new(
			math.clamp(position.X, margin - size.X, math.max(bounds.X - margin, 0)),
			math.clamp(position.Y, 0, math.max(bounds.Y - margin, 0))
		)
	end
	return Vector2.new(
		math.clamp(position.X, 0, math.max(bounds.X - size.X, 0)),
		math.clamp(position.Y, 0, math.max(bounds.Y - size.Y, 0))
	)
end

-- options: Bounds (GuiObject), Margin (number), Enabled (default true), OnBegan(), OnEnded(), OnClick()
function Draggable.new(handle, target, options)
	options = options or {}
	local self = setmetatable({ Dragging = false, Enabled = options.Enabled ~= false }, Draggable)
	self._janitor = Janitor.new()

	local activeInput, startPointer, startPosition
	local moved = 0

	local function finish()
		if not self.Dragging then
			return
		end
		self.Dragging = false
		activeInput = nil
		if options.OnEnded then
			options.OnEnded()
		end
		if moved < CLICK_THRESHOLD and options.OnClick then
			options.OnClick()
		end
	end

	self._janitor:Add(handle.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		if not self.Enabled then
			return
		end

		activeInput = input
		startPointer = Vector2.new(input.Position.X, input.Position.Y)
		startPosition = Vector2.new(target.Position.X.Offset, target.Position.Y.Offset)
		moved = 0
		self.Dragging = true
		if options.OnBegan then
			options.OnBegan()
		end

		local connection
		connection = input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				connection:Disconnect()
				finish()
			end
		end)
	end))

	self._janitor:Add(UserInputService.InputChanged:Connect(function(input)
		if not self.Dragging then
			return
		end
		local kind = input.UserInputType
		local isMove = kind == Enum.UserInputType.MouseMovement
			or (kind == Enum.UserInputType.Touch and input == activeInput)
		if not isMove then
			return
		end

		local delta = Vector2.new(input.Position.X, input.Position.Y) - startPointer
		moved = math.max(moved, delta.Magnitude)
		if moved < CLICK_THRESHOLD then
			return
		end

		local position = startPosition + delta
		if options.Bounds then
			position = Draggable.Clamp(position, target.AbsoluteSize, options.Bounds.AbsoluteSize, options.Margin or 60)
		end
		target.Position = UDim2.fromOffset(position.X, position.Y)
	end))

	return self
end

function Draggable:SetEnabled(enabled)
	self.Enabled = enabled and true or false
end

function Draggable:Destroy()
	self._janitor:Cleanup()
end

return Draggable
