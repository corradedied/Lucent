-- Lazy: a substitute for a module that is only loaded (read, compiled and run) when something is first used.
--
--   local Dropdown = Lazy(import, "Elements/Dropdown")
--   Dropdown.new(parent, config)   -- loads Elements/Dropdown here, the first time
--
-- Reading any key loads the module and reads it from there. Setting a key before the module has loaded is remembered and
-- applied to the module when it loads. A module whose load fails raises the same error as an import would, wherever it's first used.
local _import = ...

return function(import, path)
	local module = nil
	local pending = {}

	local function load()
		if module == nil then
			module = import(path)
			for key, value in pairs(pending) do
				module[key] = value
			end
			pending = {}
		end
		return module
	end

	return setmetatable({}, {
		__index = function(_, key)
			if module == nil and pending[key] ~= nil then
				return pending[key]
			end
			return load()[key]
		end,
		__newindex = function(_, key, value)
			if module == nil then
				pending[key] = value
			else
				module[key] = value
			end
		end,
	})
end
