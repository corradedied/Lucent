-- Config: where the library's files are in the executor workspace and where they come from.
-- init.lua (and the installer, while its still downloading) calls Config.Set once, before anything
-- else uses these paths. Window options go to Lucent:CreateNavigation.
--
--   Root     workspace folder that holds src/ ("LucentLib" for the installed copy, your local Lucent files
--            while shared.LucentDev is on)
--   DataRoot workspace folder that holds assets/ and cache/. Always "LucentLib", also in dev mode, so
--            downloaded files never end up in your local files
--   Dev      true while shared.LucentDev is on: Root is a repository checkout
--   RepoUrl  raw URL of the repository root, ending in "/"
local Config = {}

local values = {
	Root = "LucentLib",
	DataRoot = "LucentLib",
	Dev = false,
	RepoUrl = "https://raw.githubusercontent.com/corradedied/Lucent/main/",
}

local function clean(path)
	path = tostring(path):gsub("\\", "/")
	path = path:gsub("/+$", "")
	return path
end

function Config.Set(new)
	for key, value in pairs(new) do
		values[key] = value
	end
	values.Root = clean(values.Root)
	values.DataRoot = clean(values.DataRoot)
	values.RepoUrl = clean(values.RepoUrl) .. "/"
end

function Config.IsDev()
	return values.Dev == true
end

function Config.RepoUrl()
	return values.RepoUrl
end

function Config.Root()
	return values.Root
end

-- Folder with the library's modules.
function Config.SrcFolder()
	return values.Root .. "/src"
end

-- Folder with the library's bundled images (assets/lucent_logo.png, ...).
function Config.AssetsFolder()
	return values.DataRoot .. "/assets"
end

-- Folder for images downloaded from URLs (https:// icons). Safe to delete.
function Config.CacheFolder()
	return values.DataRoot .. "/cache"
end

return Config
