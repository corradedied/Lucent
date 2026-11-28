--[[
	Lucent - entry point and module loader.

	Every file under src/ is a chunk that receives import as its only argument:
		local import = ...
		local Theme = import("Systems/Theme")

	Modules are fetched from:
		getgenv().LucentConfig.LocalPath -> executor workspace folder, e.g. "Lucent/src"
		getgenv().LucentConfig.BaseUrl -> raw URL ending in "/src/"
		the default GitHub raw URL below.

	Loading the library creates the core window automatically. Set getgenv().LucentConfig
	BEFORE loading to customise it (every key is optional):

		LocalPath / BaseUrl     where modules are loaded from (see above)
		AssetsPath / AssetsUrl  where assets/ (the logo) is loaded from; derived from the two above
		CacheFolder             workspace folder for downloaded icons (default "Lucent/cache")

		Title, Subtitle         header text
		Logo                    any icon source; false hides it; default is the Lucent mark
		LogoSize                logo size in pixels
		Position (Vector2), Width (number)
		Draggable               default true
		ToggleKey               Enum.KeyCode or its name; false disables the hotkey (default RightShift)
		Visible                 default true
		Blur, BlurSize          animated background blur while the menu is open
		Theme                   table of Theme keys to apply on load, e.g. { Accent = Color3.fromRGB(...) }
]]

local env = (typeof(getgenv) == "function" and getgenv()) or _G
local config = env.LucentConfig or {}

local DEFAULT_BASE = "https://raw.githubusercontent.com/corradedied/Lucent/main/src/"

-- Re-executing replaces the previous instance instead of stacking a second window.
if type(env.Lucent) == "table" and type(env.Lucent.Destroy) == "function" then
	pcall(function()
		env.Lucent:Destroy()
	end)
end

local function fetch(path)
	if config.LocalPath then
		return readfile(config.LocalPath .. "/" .. path .. ".lua")
	end
	return game:HttpGet((config.BaseUrl or DEFAULT_BASE) .. path .. ".lua")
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

local Container = import("Systems/Container")
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Glass = import("Systems/Glass")
local Icons = import("Assets/Icons")
local Window = import("Core/Window")

if type(config.Theme) == "table" then
	Theme.Apply(config.Theme)
end

local Lucent = {
	Version = "0.2.1",
	Theme = Theme,
	Icons = Icons,
	Animation = Animation,
	Glass = Glass,
}

Lucent.Gui = Container.Create()
Lucent.Window = Window.new(Lucent.Gui, {
	Title = config.Title or "Lucent",
	Subtitle = config.Subtitle,
	Logo = config.Logo,
	LogoSize = config.LogoSize,
	Position = config.Position,
	Width = config.Width,
	Draggable = config.Draggable,
	ToggleKey = config.ToggleKey,
	Visible = config.Visible,
	Blur = config.Blur,
	BlurSize = config.BlurSize,
})

-- Signals, re-exported for convenience.
Lucent.VisibleChanged = Lucent.Window.VisibleChanged
Lucent.CollapsedChanged = Lucent.Window.CollapsedChanged
Lucent.TabAdded = Lucent.Window.TabAdded
Lucent.TabRemoved = Lucent.Window.TabRemoved

-- Shortcut for Lucent.Window:AddTab(...). Returns the Tab.
function Lucent:CreateTab(tabConfig)
	return self.Window:AddTab(tabConfig)
end

-- Lucent:Show() == Lucent.Window:Show(), and so on.
for _, name in ipairs({
	"Show", "Hide", "Toggle", "SetVisible", "IsVisible",
	"SetTitle", "SetSubtitle", "SetLogo", "SetLogoSize", "SetLogoTint",
	"SetPosition", "GetPosition", "SetWidth", "SetDraggable", "IsDraggable",
	"SetCollapsed", "ToggleCollapsed", "IsCollapsed",
	"SetToggleKey", "GetToggleKey", "SetBlur", "SetBlurSize",
	"GetTab", "GetTabs", "RemoveTab",
}) do
	Lucent[name] = function(self, ...)
		local window = self.Window
		return window[name](window, ...)
	end
end

function Lucent:Destroy()
	self.Window:Destroy()
	self.Gui:Destroy()
	if env.Lucent == self then
		env.Lucent = nil
	end
end

env.Lucent = Lucent
return Lucent
