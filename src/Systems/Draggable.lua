-- Draggable: drag target by handle (mouse + touch). A press that barely moves counts as a click.
-- The target eases toward the pointer, and comes to a stop after release.
local import = ...
local Services = import("Systems/Services")
local Janitor = import("Systems/Janitor")
local UserInputService = Services.UserInputService
local RunService = Services.RunService

local CLICK_THRESHOLD = 4 -- pixels
local DEFAULT_SMOOTHING = 20 -- follow speed per second; the target covers ~63% of the gap every 1/20s
local SETTLE_DISTANCE = 0.5 -- pixels; closer than this the target snaps onto the goal
local MAX_STEP = 1 / 20 -- seconds; longer frames are clamped so a hitch can't throw the window across the screen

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

-- Smoothing can be a number, false (instant), nil (default) or a function returning one of those,
-- so a window can change the feel of every draggable at runtime.
local function resolveSmoothing(option)
	if type(option) == "function" then
		option = option()
	end
	if option == nil then
		return DEFAULT_SMOOTHING
	end
	if option == false then
		return 0
	end
	return math.max(tonumber(option) or 0, 0)
end

-- options: Bounds (GuiObject), Margin (number), Enabled (default true),
--          Smoothing (follow speed, default 20; higher is tighter, 0 / false drags instantly),
--          OnBegan(), OnEnded(), OnClick()
function Draggable.new(handle, target, options)
	options = options or {}
	local self = setmetatable({ Dragging = false, Enabled = options.Enabled ~= false }, Draggable)
	self._janitor = Janitor.new()

	local activeInput, startPointer, startPosition
	local moved = 0

	local goal -- where the pointer wants the target (Vector2, offsets)
	local current -- where the target currently is (Vector2, kept as a fraction)
	local written -- last UDim2 this module assigned, to notice when something else moves the target
	local stepper

	local function write(position)
		written = UDim2.fromOffset(math.round(position.X), math.round(position.Y))
		target.Position = written
	end

	local function stopStepping()
		if stepper then
			stepper:Disconnect()
			stepper = nil
		end
	end

	local function step(dt)
		-- If something else (e.g. Window:SetPosition) moved the target after the drag ended, let it.
		if not self.Dragging and target.Position ~= written then
			stopStepping()
			return
		end

		local remaining = goal - current
		local speed = resolveSmoothing(options.Smoothing)
		if speed <= 0 or remaining.Magnitude <= SETTLE_DISTANCE then
			current = goal
			write(current)
			if not self.Dragging then
				stopStepping()
			end
			return
		end

		current += remaining * (1 - math.exp(-speed * math.min(dt, MAX_STEP)))
		write(current)
	end

	local function startStepping()
		if not stepper then
			stepper = RunService.RenderStepped:Connect(step)
		end
	end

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
		-- The stepper is kept running until the target has caught up with the goal, then stops itself.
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
		goal, current = startPosition, startPosition
		stopStepping() -- a drag animation from the previous drag is taken over from where the target is now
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
		goal = position
		startStepping()
	end))

	self._janitor:Add(stopStepping)

	return self
end

function Draggable:SetEnabled(enabled)
	self.Enabled = enabled and true or false
end

function Draggable:Destroy()
	self._janitor:Cleanup()
end

return Draggable
