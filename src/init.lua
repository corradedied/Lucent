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
		Blur                    background blur while the menu is open: true (default), false, "Auto", "Native" (UIBlur behind the
		                        panels), or "Screen" (a BlurEffect over the whole game). Auto uses both until Roblox draws UIBlur in games
		BlurSize                strength of the "Screen" blur (0 to 56)
		Theme                   table of Theme keys to apply, e.g. { Accent = Color3.fromRGB(...) }
		KeybindMenu             show the Keybind Menu from the start (default false)
		RainbowRestoreColor     a Colorpicker whose rainbow is disabled goes back to its Default color (default false)
		Quality                 "High" (default) or "Low": Low disables blurs, glass layers, shadows and some effects.
		Search                  the global search bar (default on)
			Position      "Window" (positioned at the top of the core window, above the tabs) and "Top" (a floating bar at the
			              top of the screen)
			Width         width of the floating bar when Position is "Top" (default 340)
			Placeholder   the hint in the empty bar
			MaxResults    how much matches can be listed at once (default 30)
			Draggable     a floating bar can be dragged (default true)
			FocusKey      the key that focuses the bar (default "Slash" and Ctrl+F always works)
			HighlightDuration (seconds the found option stays lit, default 3.2)
		Notifications           table of notification options (see Elements/Notification):
			Side          the corner notifications stack in: "TopLeft", "TopRight", "BottomLeft" or "BottomRight" (default "BottomRight")
			Cap           the most notifications on screen at once; the rest wait in a queue (default 5; 0 = no cap)
			Priority      { Urgent = 0, Warning = 1, Low = 2 }: names with numbers for the priorities, lower = more important
			CloseMethod   how a Closable notification is closed: "Button" (a close button, default) or "Click" (no button; click it)
			OnError       an Urgent notification when the script or Lucent errors, a Warning one when Lucent warns (default false)

	Lucent:Notify({ Title = "...", Subtitle = "...", Duration = 5, Priority = "Low" }) shows a notification (see Elements/Notification);
	Lucent:SetNotifySide(side), :SetNotifyCap(cap) and :SetNotifyCloseMethod(method).

	Lucent:SetQuality("Low" | "High") toggles the heavy effects for every window. GetQuality() returns it.

	There is one navigation window at a time: calling CreateNavigation again replaces the previous one.
]]

local env = (typeof(getgenv) == "function" and getgenv()) or _G

local VERSION = "0.9.0"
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
		error("Lucent: shared.LucentDev needs readfile and isfile, which this executor doesn't have.", 0)
	end
	if not isfile(root .. "/src/init.lua") then
		error(("Lucent: shared.LucentDev is on but %s/src/init.lua doesn't exist in the workspace."):format(root), 0)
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

-- A module that cannot be loaded shows an Urgent notification (once Systems/Notifier is loaded).
local lastThrown = nil
local function failLoad(path, shown, thrown)
	lastThrown = thrown -- the modules that imported this one see the same error pass through and don't report it again
	local entry = cache["Systems/Notifier"]
	if entry and entry.value then
		pcall(entry.value.ReportLoadFailure, path, shown)
	end
	error(thrown, 0)
end

-- The modules' warn(): the normal warn, which also tells the notifier (Notifications.OnError shows warnings as notifications). The modules
-- get it through a line put in front of their source.
local function lucentWarn(...)
	warn(...)
	local entry = cache["Systems/Notifier"]
	if entry and entry.value then
		pcall(entry.value.OnWarning, ...)
	end
end
local carrier = typeof(shared) == "table" and shared or nil
if carrier then
	carrier.__LucentWarn = lucentWarn
end
local WARN_PREFIX = 'local warn = (typeof(shared) == "table" and shared.__LucentWarn) or warn; '

local function import(path)
	local entry = cache[path]
	if entry then
		return entry.value
	end

	local fetched, source = pcall(fetch, path)
	if not fetched then
		failLoad(path, "could not be read: " .. tostring(source), ("Lucent: could not read %s: %s"):format(path, tostring(source)))
	end

	local chunk, message = loadstring(WARN_PREFIX .. source, "=Lucent/" .. path)
	if not chunk then
		failLoad(path, "failed to compile: " .. tostring(message), ("Lucent: failed to compile %s: %s"):format(path, tostring(message)))
	end

	local ran, value = pcall(chunk, import)
	if not ran then
		if value == lastThrown then
			error(value, 0)
		end
		failLoad(path, tostring(value), value)
	end
	cache[path] = { value = value }
	return value
end

-- Checks if a local file is a complete install of the current version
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
		-- Every installed file must be the one the manifest lists before anything is ran.
		-- Something that is incorrect makes the installer run again, which replaces just the file.
		local integrityFile = root .. "/src/Systems/Integrity.lua"
		local chunk = isfile(integrityFile) and loadstring(readfile(integrityFile), "=Lucent/Integrity")
		local Integrity = chunk and chunk()
		if not Integrity then
			current = false
		else
			cache["Systems/Integrity"] = { value = Integrity }
			local hashing = Integrity.IsFast()
			for _, file in ipairs(manifest.files) do
				local path = root .. "/" .. file.path
				local content = isfile(path) and readfile(path) or nil
				if not content or (file.size and #content ~= file.size) or (hashing and file.sha256 and not Integrity.Matches(content, file.sha256)) then
					current = false
					break
				end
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
local Notifier = import("Systems/Notifier") -- early, so a module that fails to load can still be reported
local Animation = import("Systems/Animation")
local Glass = import("Systems/Glass")
local Quality = import("Systems/Quality")
local Effects = import("Systems/Effects/Effects")
local Icons = import("Assets/Icons")
local Bundled = import("Assets/Bundled")
local Window = import("Core/Window")
local Label = import("Elements/Label")
local Divider = import("Elements/Divider")
local Button = import("Elements/Button")
local Toggle = import("Elements/Toggle")
local KeybindMenu = import("Systems/KeybindMenu")
local Notification = import("Elements/Notification")

-- The elements a script may never use are loaded the first time something uses them (Systems/Lazy)
local Lazy = import("Systems/Lazy")
local Image = Lazy(import, "Elements/Image")
local Input = Lazy(import, "Elements/Input")
local Slider = Lazy(import, "Elements/Slider")
local Dropdown = Lazy(import, "Elements/Dropdown")
local KeyPicker = Lazy(import, "Elements/KeyPicker")
local Colorpicker = Lazy(import, "Elements/Colorpicker")
local DependencyBox = Lazy(import, "Elements/DependencyBox")

-- Every option CreateNavigation understands; anything else is reported as a likely typo.
local NAVIGATION_OPTIONS = {
	Title = true, Subtitle = true, Logo = true, LogoSize = true, Position = true, Width = true,
	Compact = true, Draggable = true, UnlockCursor = true, DragSmoothing = true, ToggleKey = true,
	Visible = true, Blur = true, BlurSize = true, Theme = true, KeybindMenu = true,
	RainbowRestoreColor = true, Notifications = true, Search = true, Quality = true,
}

local MOVED_NOTIFY_OPTIONS = { NotifySide = "Side", NotifyCap = "Cap", NotifyPriority = "Priority", NotifyOnError = "OnError" }

local Lucent = {
	Version = VERSION,
	Theme = Theme,
	Icons = Icons,
	Animation = Animation,
	Glass = Glass,
	Effects = Effects, -- blurs, particles, and inset shadows for custom frames (Systems/Effects)
	Assets = Bundled, -- Lucent.Assets.Path("lucent_logo.png") is where a bundled image is in your workspace
	Label = Label, -- Lucent.Label.new(parent, config)
	Dropdown = Dropdown, -- Lucent.Dropdown.new(parent, config)
	KeyPicker = KeyPicker, -- KeyPicker.new(host, config); toggles, buttons and labels have :AddKeyPicker(config)
	Colorpicker = Colorpicker, -- Colorpicker.new(host, config); toggles and labels have :AddColorpicker(config)
	DependencyBox = DependencyBox, -- DependencyBox.new(parent, config); tabs/sub-tabs and boxes have :AddDependencyBox(config), and every element config takes DependsOn
	KeybindMenu = nil, -- the floating list of every KeyPicker, made by CreateNavigation (hidden until toggled)
	_keybindMenuVisible = false, -- whether the Keybind Menu should show (set by ToggleKeybindMenu)
	KeybindFrame = nil, -- the Instance of that menu
	Slider = Slider, -- Lucent.Slider.new(parent, config); tabs/sub-tabs have :AddSlider(config)
	Input = Input, -- Lucent.Input.new(parent, config); tabs/sub-tabs have :AddInput(config)
	Toggle = Toggle, -- Lucent.Toggle.new(parent, config); tabs/sub-tabs have :AddToggle(config)
	Button = Button, -- Lucent.Button.new(parent, config); tabs/sub-tabs have :AddButton(config)
	Divider = Divider, -- Lucent.Divider.new(parent, config); tabs also have :AddDivider
	Image = Image, -- Lucent.Image.new(parent, config); tabs/sub-tabs and dependency boxes have :AddImage(config)
	Notification = Notification, -- the class behind Lucent:Notify(config)
	Notifier = Notifier, -- the queue, the cap, the side and the priorities of the notifications (Systems/Notifier)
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

-- Notifications ---------------------------------------------------------------------------------------------------------------
-- Every one of these works with a colon or a dot (Lucent:Notify(config) and Lucent.Notify(config)), before CreateNavigation too:
-- notifications have their own screen gui and blur and do not need the window.
local function arguments(first, ...)
	if first == Lucent then
		return ...
	end
	return first, ...
end

-- "High" (everything, default) or "Low" (no blurs, glass layers, shadows, and simpler effects).
function Lucent.SetQuality(...)
	Quality.Set((arguments(...)))
end

function Lucent.GetQuality()
	return Quality.Get()
end

-- Shows a notification and returns it. See Elements/Notification for the settings and the methods.
function Lucent.Notify(...)
	return Notifier.Notify((arguments(...)))
end

-- Moves the notifications to "TopLeft", "TopRight", "BottomLeft" or "BottomRight". Those already on screen move too.
function Lucent.SetNotifySide(...)
	Notifier.SetSide((arguments(...)))
end

function Lucent.GetNotifySide()
	return Notifier.GetSide()
end

-- The most notifications on screen at once; the rest wait in the queue. 0 (or false) removes the cap.
function Lucent.SetNotifyCap(...)
	Notifier.SetCap((arguments(...)))
end

function Lucent.GetNotifyCap()
	return Notifier.GetCap()
end

-- Replaces the priorities: Lucent:SetNotifyPriority({ Urgent = 0, Warning = 1, Low = 2 }). Lower numbers are more important.
function Lucent.SetNotifyPriority(...)
	Notifier.SetPriorities((arguments(...)))
end

function Lucent.GetNotifyPriority()
	return Notifier.GetPriorities()
end

-- How a Closable notification is closed: "Button" (a close button) or "Click" (no button, click the notification).
function Lucent.SetNotifyCloseMethod(...)
	Notifier.SetCloseMethod((arguments(...)))
end

function Lucent.GetNotifyCloseMethod()
	return Notifier.GetCloseMethod()
end

-- Closes every notification, the ones that are still waiting too. Lucent:ClearNotifications(true) skips the animation.
function Lucent.ClearNotifications(...)
	Notifier.Clear((arguments(...)))
end

-- Shows or hides the Keybind Menu. Lucent:ToggleKeybindMenu() flips it, Lucent:ToggleKeybindMenu(true / false) sets it.
-- Works before CreateNavigation too: the choice is applied when the window is built. Returns whether it's visible.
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

	-- Notifications first: what goes wrong while the window is built can already be reported.
	Notifier.Configure(options.Notifications)

	-- The quality before the window, so it's built the way it's going to look.
	if options.Quality ~= nil then
		Quality.Set(options.Quality)
	end

	for key in pairs(options) do
		if not NAVIGATION_OPTIONS[key] then
			local moved = MOVED_NOTIFY_OPTIONS[key]
			if moved then
				warn(("Lucent: CreateNavigation ignored %q: it's now Notifications = { %s = ... }"):format(tostring(key), moved))
			else
				warn(("Lucent: CreateNavigation ignored unknown option %q"):format(tostring(key)))
			end
		end
	end

	-- Colorpickers go back to their Default color when their rainbow is switched off (unless asked otherwise, they keep it).
	Colorpicker.ResetOnRainbowOff = options.RainbowRestoreColor == true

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
		if type(options.Notifications) == "table" and options.Notifications.OnError == true then
			Notifier.ReportLoadFailure("CreateNavigation", navigation)
		end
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
	Colorpicker.ResetOnRainbowOff = false
	Quality.Set(Quality.Default)
	Notifier.Destroy()
	if carrier and carrier.__LucentWarn == lucentWarn then
		carrier.__LucentWarn = nil
	end
	if env.Lucent == self then
		env.Lucent = nil
	end
end

env.Lucent = Lucent
return Lucent
