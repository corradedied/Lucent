--[[
	Lucent - entry point.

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
]]

local env = (typeof(getgenv) == "function" and getgenv()) or _G
local passed = ...

local VERSION = "0.6.0"
local REPO_URL = "https://raw.githubusercontent.com/corradedied/Lucent/main/" -- must end with a slash
local INSTALL_ROOT = "LucentLib" -- workspace folder the library installs itself into
local DEV_ROOT = "lucent" -- workspace folder of the Lucent repository when shared.LucentDev is simply true

-- Re-executing replaces the previous instance instead of stacking a second window.
if type(env.Lucent) == "table" and type(env.Lucent.Destroy) == "function" then
	pcall(function()
		env.Lucent:Destroy()
	end)
end

-- The library installs itself
if type(passed) == "table" or env.LucentConfig ~= nil then
	warn(
		"Lucent: loader options and getgenv().LucentConfig are no longer used - Lucent installs itself into the "
			.. INSTALL_ROOT
			.. " folder and loads from there. To load a repository checkout while developing, set shared.LucentDev."
	)
end

local dev = typeof(shared) == "table" and shared.LucentDev or nil
if dev == false then
	dev = nil
end

local canRead = typeof(readfile) == "function" and typeof(isfile) == "function"
local canWrite = typeof(writefile) == "function" and typeof(makefolder) == "function" and typeof(isfolder) == "function"
local hasFiles = canRead and canWrite

local root = INSTALL_ROOT
if dev then
	root = (type(dev) == "string" and dev ~= "") and dev or DEV_ROOT
	root = root:gsub("\\", "/"):gsub("/+$", "")
	if not canRead then
		error("Lucent: shared.LucentDev needs readfile and isfile, which this executor does not have.", 0)
	end
	if not isfile(root .. "/src/init.lua") then
		error(("Lucent: shared.LucentDev is on but %s/src/init.lua does not exist in the workspace."):format(root), 0)
	end
end

-- Modules are read locally - or straight from GitHub on an executor with no file access.
local function fetch(path)
	if dev or hasFiles then
		return readfile(root .. "/src/" .. path .. ".lua")
	end
	return game:HttpGet(REPO_URL .. "src/" .. path .. ".lua")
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

-- Checks if a local file is a coimplete install of the current version
local function installedManifest()
	if not isfile(root .. "/manifest.json") then
		return nil
	end
	local ok, manifest = pcall(function()
		return game:GetService("HttpService"):JSONDecode(readfile(root .. "/manifest.json"))
	end)
	if ok and type(manifest) == "table" and type(manifest.files) == "table" then
		return manifest
	end
	return nil
end

if dev then
	local tool = root .. "/tools/Manifest.lua"
	if typeof(listfiles) == "function" and typeof(writefile) == "function" and isfile(tool) then
		local ok, message = pcall(function()
			assert(loadstring(readfile(tool), "=Lucent/tools/Manifest"))(root, VERSION)
		end)
		if not ok then
			warn("Lucent: manifest.json was not updated: " .. tostring(message))
		end
	end
elseif hasFiles then
	local manifest = installedManifest()
	local current = manifest ~= nil and manifest.version == VERSION
	if current then
		for _, file in ipairs(manifest.files) do
			if not isfile(root .. "/" .. file.path) then
				current = false
				break
			end
		end
	end

	if not current then
		local source = game:HttpGet(REPO_URL .. "src/Systems/Installer.lua")
		local installer = assert(loadstring(source, "=Lucent/Installer"))(import)
		installer.Run({ Root = root, RepoUrl = REPO_URL, Version = VERSION, Update = manifest ~= nil })
	end
else
	warn(
		"Lucent: this executor can't read and write files, so Lucent cannot install itself. Modules are downloaded on"
			.. " every load and its images are unavailable."
	)
end

local Config = import("Systems/Config")
Config.Set({ Root = root, DataRoot = INSTALL_ROOT, Dev = dev ~= nil, RepoUrl = REPO_URL })

local Container = import("Systems/Container")
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Glass = import("Systems/Glass")
local Icons = import("Assets/Icons")
local Bundled = import("Assets/Bundled")
local Window = import("Core/Window")
local Label = import("Elements/Label")
local Divider = import("Elements/Divider")
local Button = import("Elements/Button")
local Toggle = import("Elements/Toggle")
local Input = import("Elements/Input")
local Slider = import("Elements/Slider")
local Dropdown = import("Elements/Dropdown")
local KeyPicker = import("Elements/KeyPicker")
local DependencyBox = import("Elements/DependencyBox")
local KeybindMenu = import("Systems/KeybindMenu")

-- Every option CreateNavigation understands; anything else is reported as a likely typo.
local NAVIGATION_OPTIONS = {
	Title = true, Subtitle = true, Logo = true, LogoSize = true, Position = true, Width = true,
	Compact = true, Draggable = true, UnlockCursor = true, DragSmoothing = true, ToggleKey = true,
	Visible = true, Blur = true, BlurSize = true, Theme = true, KeybindMenu = true,
}

local Lucent = {
	Version = VERSION,
	Theme = Theme,
	Icons = Icons,
	Animation = Animation,
	Glass = Glass,
	Assets = Bundled, -- Lucent.Assets.Path("lucent_logo.png") is where a bundled image is in your workspace
	Label = Label, -- Lucent.Label.new(parent, text, wrap, size, visible); tabs also have :AddLabel
	Dropdown = Dropdown, -- Lucent.Dropdown.new(parent, config); tabs and sub-tabs also have :AddDropdown(config); Dropdown.Divider(title)
	KeyPicker = KeyPicker, -- KeyPicker.new(host, config); toggles, buttons and labels have :AddKeyPicker(config), tabs and sub-tabs too (own row)
	DependencyBox = DependencyBox, -- DependencyBox.new(parent, config); tabs, sub-tabs and boxes have :AddDependencyBox(config), and every element config takes DependsOn
	KeybindMenu = nil, -- the floating list of every KeyPicker, made by CreateNavigation (hidden until you toggle it)
	_keybindMenuVisible = false, -- whether the Keybind Menu should show (set by ToggleKeybindMenu)
	KeybindFrame = nil, -- the Instance of that menu
	Slider = Slider, -- Lucent.Slider.new(parent, config); tabs and sub-tabs also have :AddSlider(config)
	Input = Input, -- Lucent.Input.new(parent, config); tabs and sub-tabs also have :AddInput(config)
	Toggle = Toggle, -- Lucent.Toggle.new(parent, config); tabs and sub-tabs also have :AddToggle(config)
	Button = Button, -- Lucent.Button.new(parent, config); tabs and sub-tabs also have :AddButton(config)
	Divider = Divider, -- Lucent.Divider.new(parent, text, margin, marginTop, marginBottom); tabs also have :AddDivider
	Navigation = nil, -- the current core window, set by CreateNavigation
}

-- Builds the core window from `options` and returns it. See the list at the top of this file.
-- A divider entry for array Values: Lucent:DropdownDivider() is a line, Lucent:DropdownDivider("Title") a line with a title.
function Lucent.DropdownDivider(first, second)
	local title = first
	if first == Lucent then
		title = second
	end
	return Dropdown.Divider(title)
end

-- Shows or hides the Keybind Menu. Lucent:ToggleKeybindMenu() flips it, Lucent:ToggleKeybindMenu(true / false) sets it.
-- Works before CreateNavigation too: the choice is applied when the window is built. Returns whether it is visible.
function Lucent.ToggleKeybindMenu(first, second)
	local visible = first
	if first == Lucent then
		visible = second
	end
	if visible == nil then
		visible = not Lucent._keybindMenuVisible
	end
	Lucent._keybindMenuVisible = visible == true
	if Lucent.KeybindMenu then
		Lucent.KeybindMenu:SetVisible(Lucent._keybindMenuVisible)
	end
	return Lucent._keybindMenuVisible
end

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

	-- The Keybind Menu lives next to the window and stays until the window is destroyed.
	if self.KeybindMenu then
		self.KeybindMenu:Destroy()
	end
	if options.KeybindMenu ~= nil then
		self._keybindMenuVisible = options.KeybindMenu == true
	end
	local keybindMenu = KeybindMenu.new(gui, navigation, { Visible = self._keybindMenuVisible })
	self.KeybindMenu = keybindMenu
	self.KeybindFrame = keybindMenu.Frame
	navigation.Destroyed:Once(function()
		keybindMenu:Destroy()
		if self.KeybindMenu == keybindMenu then
			self.KeybindMenu = nil
			self.KeybindFrame = nil
		end
	end)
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
