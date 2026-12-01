-- Bundled: the built-in library images (assets/lucent_logo.png, assets/lucent_glow.png).
--   Bundled.Path(name)  -> the workspace path of the file, e.g. "LucentLib/assets/lucent_logo.png"
--   Bundled.Get(name)   -> content, pending
local import = ...
local Config = import("Systems/Config")
local Files = import("Assets/Files")

local Bundled = {}

function Bundled.Path(name)
	return Config.AssetsFolder() .. "/" .. name
end

-- content is the content/source id. pending is only returned when the file is not in LucentLib/assets yet
-- (gone missing, or first load in shared.LucentDev mode): it puts the file there (yields) and returns the content id.
-- Both are nil when the executor has no getcustomasset.
function Bundled.Get(name)
	if not Files.IsSupported() then
		return nil, nil
	end

	local content = Files.GetAsset(Bundled.Path(name))
	if content then
		return content, nil
	end

	if typeof(writefile) ~= "function" then
		return nil, nil
	end
	return nil, function()
		if Config.IsDev() then
			local body = Files.Read(Config.Root() .. "/assets/" .. name)
			if body and Files.Write(Bundled.Path(name), body) then
				return Files.GetAsset(Bundled.Path(name))
			end
		end
		return Files.Download(Config.RepoUrl() .. "assets/" .. name, Bundled.Path(name))
	end
end

return Bundled
