-- Services: cached, cloneref'd service access (falls back to the raw service).
local _import = ...

local function get(name)
	local service = game:GetService(name)
	local ok, cloned = pcall(function()
		return cloneref(service)
	end)
	return ok and cloned or service
end

return setmetatable({}, {
	__index = function(self, name)
		local service = get(name)
		rawset(self, name, service)
		return service
	end,
})
