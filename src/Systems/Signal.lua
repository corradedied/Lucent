-- Signal: tiny event class (no BindableEvents, so nothing extra is parented to the game).
local _import = ...

local Connection = {}
Connection.__index = Connection

function Connection:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false
	local index = table.find(self._signal._list, self)
	if index then
		table.remove(self._signal._list, index)
	end
end

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _list = {} }, Signal)
end

function Signal:Connect(callback)
	local connection = setmetatable({ Connected = true, _callback = callback, _signal = self }, Connection)
	table.insert(self._list, connection)
	return connection
end

function Signal:Once(callback)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		callback(...)
	end)
	return connection
end

function Signal:Fire(...)
	for _, connection in ipairs(table.clone(self._list)) do
		if connection.Connected then
			task.spawn(connection._callback, ...)
		end
	end
end

function Signal:Destroy()
	for _, connection in ipairs(self._list) do
		connection.Connected = false
	end
	table.clear(self._list)
end

return Signal
