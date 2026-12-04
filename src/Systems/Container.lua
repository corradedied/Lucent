-- Container: creates the ScreenGui in the safest place the executor can take.
-- gethui() -> protect_gui/protectgui + CoreGui -> CoreGui -> PlayerGui.
local import = ...
local Services = import("Systems/Services")

local Container = {}

local function randomName()
	local chars = {}
	for index = 1, 12 do
		chars[index] = string.char(math.random(97, 122))
	end
	return table.concat(chars)
end

local function tryParent(gui, getParent)
	return pcall(function()
		gui.Parent = getParent()
	end) and gui.Parent ~= nil
end

function Container.Create(name)
	local gui = Instance.new("ScreenGui")
	gui.Name = name or randomName()
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 2147483647
	gui.ScreenInsets = Enum.ScreenInsets.None

	local parented = false

	if typeof(gethui) == "function" then
		parented = tryParent(gui, gethui)
	end

	if not parented then
		local env: any = typeof(getgenv) == "function" and getgenv() or {}
		local protect = (typeof(env.protect_gui) == "function" and env.protect_gui)
			or (typeof(env.protectgui) == "function" and env.protectgui)
		if protect then
			pcall(protect, gui)
		end
		parented = tryParent(gui, function()
			return Services.CoreGui
		end)
	end

	if not parented then
		local player = Services.Players.LocalPlayer
		gui.Parent = player:WaitForChild("PlayerGui")
	end

	return gui
end

return Container
