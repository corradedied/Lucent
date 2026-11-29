-- Cursor: unlocks the mouse while the menu is open.
--
-- Binds a render step that runs after it and sets MouseBehavior to Default and shows the cursor.
-- When released, the previous MouseBehavior and cursor visibility are restored.
local import = ...
local Services = import("Systems/Services")
local UserInputService = Services.UserInputService
local RunService = Services.RunService

local Cursor = {}
Cursor.__index = Cursor

local counter = 0

function Cursor.new()
	counter += 1
	return setmetatable({
		Active = false,
		_bindName = "LucentCursor" .. counter,
		_rotating = false, -- right mouse button held after a press that no GUI took
		_connections = {},
	}, Cursor)
end

-- Unlocks (true) or releases (false) the mouse.
function Cursor:SetActive(active)
	active = active and true or false
	if active == self.Active then
		return
	end
	self.Active = active

	if active then
		self._behavior = UserInputService.MouseBehavior
		self._iconEnabled = UserInputService.MouseIconEnabled

		-- A right-button press the GUI did not take starts a camera drag; the menu takes
		-- presses on itself, so right-clicking the menu never counts.
		self._rotating = false
		table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, processed)
			if input.UserInputType == Enum.UserInputType.MouseButton2 and not processed then
				self._rotating = true
			end
		end))
		table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton2 then
				self._rotating = false
			end
		end))

		-- Last priority: after the camera has locked the mouse for this frame.
		RunService:BindToRenderStep(self._bindName, Enum.RenderPriority.Last.Value, function()
			if self._rotating then
				-- Check the real button state too, in case the release happened while the window was unfocused.
				if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
					return
				end
				self._rotating = false
			end
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
		return
	end

	RunService:UnbindFromRenderStep(self._bindName)
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self._rotating = false
	UserInputService.MouseIconEnabled = self._iconEnabled
	-- Return the mouse back as it was right away.
	if self._behavior ~= Enum.MouseBehavior.Default then
		UserInputService.MouseBehavior = self._behavior
	end
end

function Cursor:Destroy()
	self:SetActive(false)
end

return Cursor
