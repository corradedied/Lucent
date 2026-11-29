--[[
	Lucent - entry point and module loader.

	local Lucent = loadstring(game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"), "=Lucent")()

	local window = Lucent:CreateNavigation({
		Title = "Lucent",
		Subtitle = "My script",
		Theme = { Accent = Color3.fromRGB(104, 196, 255) },
	})

	local tab = window:CreateTab({ Name = "Combat" })

	Lucent:CreateNavigation(options) builds the core window and returns it (a Window). Every option is
	optional:

		Title, Subtitle         header text
		Logo                    any icon source; false hides it; default is the Lucent mark
		LogoSize                logo size in pixels
		Position (Vector2), Width (number)
		Compact                 icons only in the core window (logo + tab icons, no text); default false
		Draggable               default true
		UnlockCursor            unlock and show the mouse while the menu is open, even in first person (default true)
		DragSmoothing           how tightly windows follow the pointer while dragging (default 20); 0 / false = instant
		ToggleKey               Enum.KeyCode or its name; false disables the hotkey (default RightShift)
		Visible                 default true
		Blur, BlurSize          animated background blur while the menu is open
		Theme                   table of Theme keys to apply, e.g. { Accent = Color3.fromRGB(...) }

	There is one navigation window at a time: calling CreateNavigation again replaces the previous one.

	WHERE LUCENT LOADS ITS OWN FILES FROM
	These settings are needed while the library loads, before any window exists, so they are not part
	of CreateNavigation. Pass them as the argument of the loadstring call (all optional):

		loadstring(source, "=Lucent")({ LocalPath = "Lucent/src" })

		LocalPath / BaseUrl     modules come from an executor workspace folder, e.g. "Lucent/src", or from a
		                        raw URL ending in "/src/"; the default is the GitHub raw URL below
		AssetsPath / AssetsUrl  where assets/ (the logo) comes from; derived from the two above
		CacheFolder             workspace folder for downloaded icons (default "Lucent/cache")

	getgenv().LucentConfig is read for these loader keys if no argument is passed, but window
	options placed there are no longer used.
]]

local env = (typeof(getgenv) == "function" and getgenv()) or _G
local passed = ...
local loaderOptions = (type(passed) == "table" and passed) or env.LucentConfig or {}

local DEFAULT_BASE = "https://raw.githubusercontent.com/corradedied/Lucent/main/src/"

-- Re-executing replaces the previous instance instead of stacking a second window.
if type(env.Lucent) == "table" and type(env.Lucent.Destroy) == "function" then
	pcall(function()
		env.Lucent:Destroy()
	end)
end

local function fetch(path)
	if loaderOptions.LocalPath then
		return readfile(loaderOptions.LocalPath .. "/" .. path .. ".lua")
	end
	return game:HttpGet((loaderOptions.BaseUrl or DEFAULT_BASE) .. path .. ".lua")
end

local cache = {}
local function import(path)
	local entry = cache[path]
	if entry then
		return entry.value
	end

	local chunk, message = loadstring(fetch(path), "=Lucent/" .. path)
	if not chunk then
		error(("Lucent: failed to compile %s: %s"):format(path, tostring(message)), 2)
	end

	local value = chunk(import)
	cache[path] = { value = value }
	return value
end

local Config = import("Systems/Config")
Config.Set(loaderOptions)

local Container = import("Systems/Container")
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Glass = import("Systems/Glass")
local Icons = import("Assets/Icons")
local Window = import("Core/Window")

-- Every option CreateNavigation understands; anything else is reported as a likely typo.
local NAVIGATION_OPTIONS = {
	Title = true, Subtitle = true, Logo = true, LogoSize = true, Position = true, Width = true,
	Compact = true, Draggable = true, UnlockCursor = true, DragSmoothing = true, ToggleKey = true,
	Visible = true, Blur = true, BlurSize = true, Theme = true,
}

-- Window options that used to be read from getgenv().LucentConfig.
for key in pairs(loaderOptions) do
	if NAVIGATION_OPTIONS[key] then
		warn(("Lucent: LucentConfig.%s is no longer used. Pass window options to Lucent:CreateNavigation({ ... }) instead."):format(key))
		break
	end
end

local Lucent = {
	Version = "0.2.1",
	Theme = Theme,
	Icons = Icons,
	Animation = Animation,
	Glass = Glass,
	Navigation = nil, -- the current core window, set by CreateNavigation
}

-- Builds the core window from `options` and returns it. See the list at the top of this file.
function Lucent:CreateNavigation(options)
	assert(
		options == nil or type(options) == "table",
		"Lucent: CreateNavigation expects a table, e.g. Lucent:CreateNavigation({ Title = \"My script\" })"
	)
	options = options or {}

	for key in pairs(options) do
		if not NAVIGATION_OPTIONS[key] then
			warn(("Lucent: CreateNavigation ignored unknown option %q"):format(tostring(key)))
		end
	end

	-- One navigation window at a time.
	if self.Navigation then
		self.Navigation:Destroy()
	end

	-- Theme first, so the window is built with the colors it was asked for.
	if type(options.Theme) == "table" then
		Theme.Apply(options.Theme)
	end

	local windowOptions = table.clone(options)

	local gui = Container.Create()
	local built, navigation = pcall(Window.new, gui, windowOptions)
	if not built then
		gui:Destroy() -- don't leave an empty ScreenGui behind
		error(navigation, 0)
	end
	self.Navigation = navigation
	navigation.Destroyed:Once(function()
		if self.Navigation == navigation then
			self.Navigation = nil
		end
	end)

	return navigation
end

-- The current core window, or nil before CreateNavigation / after it was destroyed.
function Lucent:GetNavigation()
	return self.Navigation
end

-- Destroys the navigation window (and every tab) and unregisters the library.
function Lucent:Destroy()
	if self.Navigation then
		self.Navigation:Destroy()
	end
	if env.Lucent == self then
		env.Lucent = nil
	end
end

env.Lucent = Lucent
return Lucent
