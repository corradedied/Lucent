-- Config: the library's loader settings (where modules, assets and the icon cache are).
-- init.lua gives whatever was passed to the loadstring call (or getgenv().LucentConfig) through
-- Config.Set; modules that need a path are also here. Window options are not part of this: they go to
-- Lucent:CreateNavigation.
--
-- Recognised keys: LocalPath, BaseUrl, AssetsPath, AssetsUrl, CacheFolder.
local DEFAULT_ASSETS_URL = "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/"

local Config = {}

local options = {}

function Config.Set(value)
	options = type(value) == "table" and value or {}
end

function Config.Raw()
	return options
end

function Config.Get(key, default)
	local value = options[key]
	if value == nil then
		return default
	end
	return value
end

local function clean(path)
	path = tostring(path):gsub("\\", "/")
	path = path:gsub("/+$", "")
	return path
end

-- Executor-workspace folder that holds the repository's assets/ directory (LocalPath mode only).
function Config.AssetsPath()
	local explicit = Config.Get("AssetsPath")
	if explicit then
		return clean(explicit)
	end
	local localPath = Config.Get("LocalPath")
	if not localPath then
		return nil
	end
	local root = clean(localPath):gsub("/?src$", "")
	return (root ~= "" and (root .. "/") or "") .. "assets"
end

-- Raw URL ending in "/" that the repository's assets are downloaded from.
function Config.AssetsUrl()
	local explicit = Config.Get("AssetsUrl")
	if explicit then
		local trimmed = tostring(explicit):gsub("/+$", "")
		return trimmed .. "/"
	end
	local baseUrl = Config.Get("BaseUrl")
	if baseUrl and baseUrl:match("src/?$") then
		return (baseUrl:gsub("src/?$", "assets/"))
	end
	return DEFAULT_ASSETS_URL
end

-- Workspace folder where downloaded icons are cached.
function Config.CacheFolder()
	return clean(Config.Get("CacheFolder", "Lucent/cache"))
end

return Config
