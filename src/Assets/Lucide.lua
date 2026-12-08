-- Lucide: the Lucide icon set via Molto (https://molto.pages.dev).
-- It's loader is downloaded once per session (and kept in the cache folder, so a later session still has it when the site cannot be reached),
-- it fetches the sprite sheets Lucent draws the icons from and stores them locally (molto-icons/), so after the first run nothing is downloaded for an icon again.
--
-- Everything that may yield (the loader, a sprite sheet) happens in Lucide.Load / Lucide.Fetch. Lucide.Get never yields: it looks
-- at the icons that were fetched already, which is what Icons.Resolve uses to show an icon immediately. Lucide.Prefetch fetches
-- names in the background. Lucent's own interface doesn't depend on any of this: see Icons.Builtin.
local import = ...
local Config = import("Systems/Config")
local Files = import("Assets/Files")

local Lucide = {}

Lucide.Source = "https://molto.pages.dev/source.lua"
Lucide.Provider = "lucide"
Lucide.CacheName = "molto_source.lua"
local RETRY_AFTER = 30 -- seconds before a failed load is tried again
local LOAD_TIMEOUT = 20 -- seconds an icon waits for a load that another icon started

local registry = nil -- the Molto module, once loaded
local loading = false
local failedAt = nil
local failure = nil
local specs = {} -- name -> spec { Image, RectOffset, RectSize }
local missing = {} -- name -> true: Molto doesn't know this icon

-- "Home", "lucide:chevron_right" -> "home", "chevron-right". nil when the text cannot be an icon name.
function Lucide.Normalize(text)
	if type(text) ~= "string" then
		return nil
	end
	local name = text:lower()
	name = name:gsub("^%s+", "")
	name = name:gsub("%s+$", "")
	name = name:gsub("^lucide:", "")
	name = name:gsub("[%s_]+", "-")
	if name == "" or not name:match("^[%a%d][%a%d%-]*$") then
		return nil
	end
	return name
end

local function cachePath()
	return Config.CacheFolder() .. "/" .. Lucide.CacheName
end

local function compile(source)
	if type(loadstring) ~= "function" then
		return nil, "this executor has no loadstring"
	end
	local chunk, err = loadstring(source, "=Molto")
	if not chunk then
		return nil, err
	end
	local ok, module = pcall(chunk)
	if not ok then
		return nil, tostring(module)
	end
	if type(module) ~= "table" or type(module.GetAsset) ~= "function" or type(module.SetProvider) ~= "function" then
		return nil, "the loader did not return an icon registry"
	end
	return module
end

-- Downloads the loader (or reads the copy of an earlier session). Yields.
local function fetchModule()
	local hasHttp = pcall(function()
		return game.HttpGet
	end)
	local err
	if hasHttp and type(game.HttpGet) == "function" then
		local ok, body = pcall(function()
			return game:HttpGet(Lucide.Source)
		end)
		if ok and type(body) == "string" and #body > 100 then
			local module, compileError = compile(body)
			if module then
				pcall(Files.Write, cachePath(), body) -- when the site is down
				return module
			end
			err = compileError
		else
			err = ok and "empty response" or tostring(body)
		end
	else
		err = "this executor has no game:HttpGet"
	end
	local cached = Files.Read(cachePath())
	if cached then
		local module = compile(cached)
		if module then
			return module
		end
	end
	return nil, err or "no loader"
end

-- Remembers that loading failed, so nothing retries (and warns) for a while.
local function fail(reason)
	failedAt, failure = os.clock(), tostring(reason)
	warn("[Lucent] Lucide icons are not available: " .. failure)
end

-- The Molto module, or nil and the reason. Yields the first time (the download); everything after is instant.
-- Never throws and never waits forever: whatever goes wrong while loading (a request that fails or never responds, a loader that
-- errors) ends in nil and the reason, and the icons that waited for it show their fallback.
function Lucide.Load()
	if registry then
		return registry
	end
	if failedAt and os.clock() - failedAt < RETRY_AFTER then
		return nil, failure
	end
	if loading then
		local started = os.clock()
		while loading and not registry do
			if os.clock() - started > LOAD_TIMEOUT then
				-- the loader is stuck (a request that never responds): stop waiting for it, for everyone
				loading = false
				fail("timed out waiting for the icon loader")
				return nil, failure
			end
			task.wait(0.05)
		end
		return registry, failure
	end

	loading = true
	local ok, module, err = pcall(function()
		local loaded, fetchError = fetchModule()
		if loaded then
			local setOk, setError = pcall(loaded.SetProvider, Lucide.Provider)
			if not setOk then
				return nil, tostring(setError)
			end
		end
		return loaded, fetchError
	end)
	loading = false
	if not ok then
		module, err = nil, module -- pcall's second value is the error message
	end
	if module then
		registry, failedAt, failure = module, nil, nil
		return registry
	end
	fail(err or "no loader")
	return nil, failure
end

-- True once Molto is loaded; false while it's not (yet) or couldn't be loaded.
function Lucide.IsLoaded()
	return registry ~= nil
end

-- True when loading was tried and failed (until the retry).
function Lucide.HasFailed()
	return registry == nil and failedAt ~= nil and os.clock() - failedAt < RETRY_AFTER
end

local function specOf(asset)
	if type(asset) ~= "table" or not asset.Url then
		return nil
	end
	return {
		Image = asset.Url,
		RectOffset = asset.ImageRectOffset,
		RectSize = asset.ImageRectSize,
	}
end

-- The spec of an icon that was fetched already ({ Image, RectOffset, RectSize }), or nil. Never yields.
function Lucide.Get(name)
	name = Lucide.Normalize(name)
	return name and specs[name] or nil
end

-- True when Molto answered that it has no such icon.
function Lucide.IsMissing(name)
	name = Lucide.Normalize(name)
	return name ~= nil and missing[name] == true
end

-- The spec of an icon, fetching what it needs. Yields. nil when Molto isn't available or has no such icon.
function Lucide.Fetch(name)
	name = Lucide.Normalize(name)
	if not name then
		return nil
	end
	if specs[name] then
		return specs[name]
	end
	if missing[name] then
		return nil
	end
	local module = Lucide.Load()
	if not module then
		return nil
	end
	if specs[name] then
		return specs[name]
	end
	local ok, asset = pcall(module.GetAsset, name, Lucide.Provider)
	if not ok then
		warn(("[Lucent] Lucide icon %q could not be loaded: %s"):format(name, tostring(asset)))
		return nil
	end
	local spec = specOf(asset)
	if not spec then
		missing[name] = true
		return nil
	end
	specs[name] = spec
	return spec
end

-- Fetches icons in the background so they show up right away later. names: { "x", "check", ... }
function Lucide.Prefetch(names)
	task.spawn(function()
		for _, name in ipairs(names) do
			Lucide.Fetch(name)
		end
	end)
end

-- Every icon name Molto has (loads Molto first and yields). nil when it's not available.
function Lucide.List()
	local module = Lucide.Load()
	if not module then
		return nil
	end
	local ok, names = pcall(module.GetIcons, Lucide.Provider)
	return ok and names or nil
end

return Lucide
