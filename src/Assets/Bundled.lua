-- Bundled: the built-in library images (assets/lucent_logo.png, assets/lucent_glow.png, ...).
--   Bundled.Path(name)  -> the workspace path of the file, e.g. "LucentLib/assets/lucent_logo.png"
--   Bundled.Get(name)   -> content, pending
-- shared.LucentDev only ever reads the local files: nothing is downloaded and nothing is copied into LucentLib.
local import = ...
local Config = import("Systems/Config")
local Files = import("Assets/Files")

local Bundled = {}

function Bundled.Path(name)
	if Config.IsDev() then
		return Config.Root() .. "/assets/" .. name
	end
	return Config.AssetsFolder() .. "/" .. name
end

-- content is the content/source id. pending is only returned when the file is not in LucentLib/assets yet
-- if an asset is missing, download the file there (yields) and return the content id.
-- Both are nil when the executor has no getcustomasset, and in dev mode when the local file is missing.
function Bundled.Get(name)
	if not Files.IsSupported() then
		return nil, nil
	end

	local content = Files.GetAsset(Bundled.Path(name))
	if content then
		return content, nil
	end

	if Config.IsDev() then
		return nil, nil
	end
	if typeof(writefile) ~= "function" then
		return nil, nil
	end
	return nil, function()
		return Files.Download(Config.RepoUrl() .. "assets/" .. name, Bundled.Path(name))
	end
end

return Bundled
