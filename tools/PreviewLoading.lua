--[[
	tools/PreviewLoading.lua - shows the loading panel exactly as a user sees it on their first run, without GitHub and
	without touching your real Lucent files. The real installer runs against your local Lucent files and installs into a
	throwaway folder (LucentPreview, removed afterwards); every download is slowed down so the panel stays up long
	enough to look at.

		loadstring(readfile("lucent/tools/PreviewLoading.lua"))()
		loadstring(readfile("lucent/tools/PreviewLoading.lua"))("lucent/new", 0.8) -- folder, seconds per download

	Edit src/Systems/LoadingUI.lua or src/Systems/Installer.lua, run this, repeat. manifest.json is regenerated first.
]]
local checkout, delay = ...
checkout = checkout or (type(shared.LucentDev) == "string" and shared.LucentDev) or "lucent"
checkout = checkout:gsub("\\", "/")
delay = delay or 0.45

local TARGET = "LucentPreview"
local BASE = "preview://checkout/"

if isfolder(TARGET) then
	delfolder(TARGET) -- a clean folder is a first run
end

local runManifest = assert(loadstring(readfile(checkout .. "/tools/Manifest.lua"), "=Lucent/tools/Manifest"))
local manifest = runManifest(checkout)
local version = game:GetService("HttpService"):JSONDecode(manifest).version

-- The same import as init.lua's, pointed at the throwaway install.
local cache = {}
local function import(path)
	local entry = cache[path]
	if entry then
		return entry.value
	end
	local value = assert(loadstring(readfile(TARGET .. "/src/" .. path .. ".lua"), "=Lucent/" .. path))(import)
	cache[path] = { value = value }
	return value
end

local installer = assert(loadstring(readfile(checkout .. "/src/Systems/Installer.lua"), "=Lucent/Installer"))(import)
installer.Run({
	Root = TARGET,
	RepoUrl = BASE,
	Version = version,
	Delay = delay,
	Fetch = function(url)
		local ok, body = pcall(readfile, checkout .. "/" .. url:sub(#BASE + 1))
		return ok and body or nil
	end,
})

task.delay(3, function() -- after the panel has faded out
	if isfolder(TARGET) then
		delfolder(TARGET)
	end
end)
