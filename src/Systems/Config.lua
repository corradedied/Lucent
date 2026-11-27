-- Config: read-only view of getgenv().LucentConfig plus the paths derived from it.
-- (init.lua reads the same table to fetch modules; everything else asks here.)
--
-- Recognised keys: LocalPath, BaseUrl, AssetsPath, AssetsUrl, CacheFolder, and every window
-- option listed in init.lua (Title, Subtitle, Logo, ...).
local import = ...

local env = (typeof(getgenv) == "function" and getgenv()) or _G

local DEFAULT_ASSETS_URL = "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/"

local Config = {}

function Config.Raw()
	return env.LucentConfig or {}
end

function Config.Get(key, default)
	local value = Config.Raw()[key]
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
