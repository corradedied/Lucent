-- Janitor: collects connections / instances / callbacks / objects and cleans them up together.
-- Cleanup runs every item, newest first. An item that errors is reported with a warn and everything after continues.
--
-- What it can hold: a disconnected connection, an Instance with stopped tweens, a called function, a canceled thread (see Janitor:Delay)
-- or an object with a Destroy or Disconnect method.
local import = ...
local Animation = import("Systems/Animation")

local Janitor = {}
Janitor.__index = Janitor

function Janitor.new()
	return setmetatable({ _items = {} }, Janitor)
end

function Janitor:Add(item)
	table.insert(self._items, item)
	return item
end

-- Takes an item out of the list without cleaning it.
function Janitor:Remove(item)
	local index = table.find(self._items, item)
	if index then
		table.remove(self._items, index)
		return true
	end
	return false
end

-- If task.delay is canceled with the janitor, the function never runs once the janitor is cleaned up, and returns the thread.
function Janitor:Delay(seconds, callback)
	local thread
	thread = task.delay(seconds, function()
		self:Remove(thread)
		callback()
	end)
	table.insert(self._items, thread)
	return thread
end

local function clean(item)
	local kind = typeof(item)
	if kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		Animation.Cancel(item)
		item:Destroy()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "running" then
			task.cancel(item)
		end
	elseif kind == "function" then
		item()
	elseif kind == "table" then
		if item.Destroy then
			item:Destroy()
		elseif item.Disconnect then
			item:Disconnect()
		end
	end
end

function Janitor:Cleanup()
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		-- one failing step must not leave the rest of the list uncleaned
		local ok, err = pcall(clean, items[index])
		if not ok then
			warn("Lucent: a cleanup step failed: " .. tostring(err))
		end
	end
end

Janitor.Destroy = Janitor.Cleanup

return Janitor
