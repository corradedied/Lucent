--[[
	Lucent example

	Run it from the executor:
		loadstring(readfile("lucent/Example.lua"))()

	Lucent:CreateNavigation({...}) builds the core window and returns it: window:CreateTab, window:Hide, window:SetTitle, window.VisibleChanged, and so on.
]]

-- 1. Load the library
-- shared.LucentDev enabled = Lucent loads straight from your local Lucent repository via readfile. It has to
-- be set BEFORE the loadstring call.
shared.LucentDev = "lucent" -- the folder that contains the Lucent files in the workspace; remove this line to test the user experience

-- loadstring returns nil (and an error message) when the source fails to compile, so check it first.
local loader, loadError = loadstring(
	(shared.LucentDev and readfile("lucent/src/init.lua"))
		or game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"),
	"=Lucent"
)
assert(loader, loadError)

-- The Lucent type and every type from it comes from Lucent.d.luau - see the setup note at the top of that file.
local Lucent: Lucent = (loader :: any)()

-- 2. Create the core window: every option, in one table ----------------------------------------
local window = Lucent:CreateNavigation({
	Title = "Lucent",
	Subtitle = "Example script",
	Logo = nil, -- nil = built-in logo, false = none, or any icon source
	LogoSize = 40,
	Position = Vector2.new(24, 72),
	Width = 240,
	Compact = false, -- true = icons only in the core window (logo + tab icons, no text)
	Draggable = true,
	UnlockCursor = true, -- unlock + show the mouse while the menu is open, even in first person
	DragSmoothing = 20, -- higher = tighter, 0 / false = instant (native) dragging
	ToggleKey = Enum.KeyCode.RightShift, -- or "RightShift", or false to disable the hotkey
	Visible = true,
	Blur = true, -- or "Native" (UIBlur behind the panels), "Screen" (the whole game). true uses both until Roblox draws UIBlur in games
	Quality = "High", -- "High" or "Low": Low turns off the blurs, the glass layers, the shadows, the particles, and the extra effects
	BlurSize = 22,
	RainbowRestoreColor = true, -- a Colorpicker whose rainbow is switched off goes back to its Default color
	Notifications = {
		Side = "BottomRight", -- "TopLeft", "TopRight", "BottomLeft" or "BottomRight"
		Cap = 4, -- at most 4 on screen, the rest wait in a queue (0 = no cap)
		Priority = { Urgent = 0, Warning = 1, Low = 2 }, -- lower = more important
		CloseMethod = "Button", -- "Button" (a close button) or "Click" (no button, click the notification)
		OnError = true, -- an Urgent notification when the script or Lucent errors
	},
	Search = { -- the global search bar; false disables. Press / or Ctrl+F (always allowed) to jump into it
		Position = "Window", -- "Window" (docked above all tabs in the core window), "Top" (floating pill), or a Vector2 / UDim2 for a floating bar
		Placeholder = "Search...",
		Width = 340,
		MaxResults = 30,
		Draggable = true,
		HighlightDuration = 3.2, -- how many seconds the found option flickers for
		FocusKey = "Slash", -- or an Enum.KeyCode, or false and Ctrl+F will be used
	},
	Theme = {
		Accent = Color3.fromRGB(104, 196, 255),
		SurfaceTransparency = 0.5, -- how much of the blurred game shows through the panels
		BackdropTransparency = 0.7,
	},
})

local Theme = Lucent.Theme
local Icons = Lucent.Icons
local Animation = Lucent.Animation
local Glass = Lucent.Glass

-- 3. Small helpers ---------------------------------------------------------------------------
local function cycle(list)
	local index = 0
	return function()
		index = index % #list + 1
		return list[index]
	end
end

local lastEvent = nil -- set below once the status row exists
local function report(text)
	if lastEvent then
		lastEvent.Text = "Last event: " .. text
	end
end

-- A clickable glass row inside a tab's panel (Tab:GetContainer() is the panel's content frame).
-- chipText adds a small inset badge on the right (like a keybind); the label is returned as the second value.
local function row(tab, text, callback, chipText)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 30)
	button.AutoButtonColor = false
	button.FontFace = Theme.Get("Font")
	button.Text = text
	button.TextSize = 13
	button.TextColor3 = Theme.Get("Text")
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.Parent = tab:GetContainer()

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.Parent = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Layout.RowCorner)
	corner.Parent = button

	-- Glass.Interactive: translucent fill + sheen + fading rim, with hover and press states wired up.
	Glass.Interactive(button)

	local chipLabel = nil
	if chipText then
		local _, _, label = Glass.Chip(button, chipText, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
		})
		chipLabel = label
	end

	button.Activated:Connect(function()
		callback(button)
	end)
	-- Lucent doesn't know about custom-made elements: this adds it to the search bar results (found by its text).
	window:AddToSearch(button, { Kind = "Button" })
	return button, chipLabel
end

local function label(tab, text)
	local holder = Instance.new("TextLabel")
	holder.Size = UDim2.new(1, 0, 0, 26)
	holder.BackgroundTransparency = 1
	holder.FontFace = Theme.Get("Font")
	holder.Text = text
	holder.TextSize = 12
	holder.TextColor3 = Theme.Get("TextMuted")
	holder.TextXAlignment = Enum.TextXAlignment.Left
	holder.TextTruncate = Enum.TextTruncate.AtEnd
	holder.Parent = tab:GetContainer()

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.Parent = holder
	return holder
end

-- 4. Icons: every kind of source --------------------------------------------------------------
local logoPath = Lucent.Assets.Path("lucent_logo.png") -- where the bundled logo is in your workspace
local customAsset = isfile(logoPath) and getcustomasset(logoPath) or nil -- what getcustomasset returns works as-is

Icons.Register("gem", Icons.Logo) -- your own names for any source
Icons.Register("Look", "palette") -- a registered name can point at a Lucide icon too

local iconSources = {
	{ "Lucide name", "home" }, -- any icon of lucide.dev, loaded through Molto
	{ "rbxassetid string", "rbxassetid://6031094678" },
	{ "getcustomasset() result", customAsset },
	{ "workspace file path", logoPath },
	{ "https URL (downloaded + cached)", "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/lucent_logo.png" },
	{ "table: sprite rect + no tint", { Image = logoPath, RectOffset = Vector2.new(0, 0), RectSize = Vector2.new(160, 160), Tint = false } },
	{ "invalid id (falls back to a badge)", "rbxassetid://0000000" },
}

-- 5. Tabs ------------------------------------------------------------------------------------
local appearance = window:CreateTab({ Name = "Appearance", Icon = "palette" })
local windowTab = window:CreateTab({ Name = "Window", Icon = "app-window", Open = true })
local icons = window:CreateTab({ Name = "Icons", Icon = customAsset or logoPath, IconTint = false })
local tabs = window:CreateTab({ Name = "Tabs" }) -- no icon: lettered badge
local buttons = window:CreateTab({ Name = "Buttons" })
local toggles = window:CreateTab({ Name = "Toggles" })
local inputs = window:CreateTab({ Name = "Inputs" })
local sliders = window:CreateTab({ Name = "Sliders" })
local dropdowns = window:CreateTab({ Name = "Dropdowns" })
local keybinds = window:CreateTab({ Name = "Keybinds" })
local colorpickers = window:CreateTab({ Name = "Colorpickers" })
local labels =window:CreateTab({ Name = "Labels" })
local images = window:CreateTab({ Name = "Images" })
local notifications = window:CreateTab({ Name = "Notifications" })
local dialogs = window:CreateTab({ Name = "Dialogs" })
local elementSettings = window:CreateTab({ Name = "Element Settings" })
local dividers = window:CreateTab({ Name = "Dividers" })

-- Appearance: live theme changes, split into sub-tabs ------------------------------------------
-- Elements added to the tab itself (the Reset row) show on every page; the sub-tab containers
-- hold page-specific elements.
local colors = appearance:AddSubTab({ Name = "Colors" })
local text = appearance:AddSubTab({ Name = "Text" })
local accents = cycle({
	Color3.fromRGB(255, 120, 170), Color3.fromRGB(140, 255, 170), Color3.fromRGB(255, 200, 90), Color3.fromRGB(104, 196, 255),
})
local transparencies = cycle({ 0.3, 0.5, 0.7, 0.85 })
local textSizes = cycle({ 16, 12, 14 })
-- Theme fonts are Font values. Font.fromName("Montserrat") finds one from a font family name.
local montserrat = Font.fromName("Montserrat")
local gotham = "rbxasset://fonts/families/GothamSSm.json"
local fonts = cycle({
	{ montserrat, montserrat },
	{ Font.fromEnum(Enum.Font.Code), Font.fromEnum(Enum.Font.Code) },
	{ Font.new(gotham, Enum.FontWeight.Medium), Font.new(gotham, Enum.FontWeight.Bold) },
})
local dims = cycle({ 1, 0.5, 0.72 })

row(colors, "Cycle accent color", function()
	Theme.Set("Accent", accents())
end)
row(colors, "Cycle surface transparency", function()
	Theme.Set("SurfaceTransparency", transparencies())
end)
row(text, "Cycle text size", function()
	Theme.Set("TextSize", textSizes())
end)
row(text, "Cycle fonts", function()
	local pair = fonts()
	Theme.Apply({ Font = pair[1], FontBold = pair[2] }) -- Theme.Apply sets several keys at once
end)
row(colors, "Cycle backdrop tint", function()
	Theme.Set("BackdropTransparency", dims()) -- 1 = no tint
end)
local panes = cycle({
	{ 0.92, 0.84, 0.76 }, -- default
	{ 0.85, 0.75, 0.65 }, -- frostier
	{ 0.97, 0.92, 0.85 }, -- barely there
})
row(colors, "Cycle glass strength", function()
	local pane = panes()
	Theme.Apply({ GlassTransparency = pane[1], GlassHoverTransparency = pane[2], GlassPressTransparency = pane[3] })
end)
row(appearance, "Reset theme", function()
	Theme.Reset()
end)

-- Window: everything on the core window, split into sub-tabs with icons --------------------------
local menuPage = windowTab:AddSubTab({ Name = "Menu" })
local headerPage = windowTab:AddSubTab({ Name = "Header", Icon = "gem", IconTint = false })
local framePage = windowTab:AddSubTab({ Name = "Frame", Icon = "frame" })
local blurOn, draggable, subtitleOn = true, true, true
local titles = cycle({ "Prism", "Lucent", "Glass" })
local logoSizes = cycle({ 56, 28, 40 })
local blurSizes = cycle({ 36, 8, 22 })
local keys = cycle({ Enum.KeyCode.Insert, Enum.KeyCode.RightControl, Enum.KeyCode.RightShift })
local logos = cycle({ false, logoPath, Icons.Logo })

row(menuPage, "Hide for 2s (blur eases out/in)", function()
	window:Hide()
	task.delay(2, function()
		window:Show()
	end)
end)
row(menuPage, "Toggle background blur", function(button)
	blurOn = not blurOn
	window:SetBlur(blurOn)
	button.Text = blurOn and "Toggle background blur" or "Toggle background blur (off)"
end)
local blurModes = { "Native", "Screen", "Auto" }
local blurMode = 0
row(menuPage, "Cycle blur mode", function(button)
	blurMode = blurMode % #blurModes + 1
	blurOn = true
	window:SetBlur(blurModes[blurMode] :: any)
	button.Text = "Cycle blur mode (now " .. blurModes[blurMode] .. ")"
end)
row(menuPage, "Toggle quality (High / Low)", function(button)
	if Lucent:GetQuality() == "High" then
		Lucent:SetQuality("Low")
	else
		Lucent:SetQuality("High")
	end
	button.Text = "Toggle quality (now " .. Lucent:GetQuality() .. ")"
end)
row(menuPage, "Cycle blur size", function()
	window:SetBlurSize(blurSizes())
end)
row(headerPage, "Cycle title", function()
	window:SetTitle(titles())
end)
row(headerPage, "Toggle subtitle", function()
	subtitleOn = not subtitleOn
	window:SetSubtitle(subtitleOn and "Example script" or false)
end)
row(headerPage, "Cycle logo (none / file / built-in)", function()
	window:SetLogo(logos())
end)
row(headerPage, "Cycle logo size", function()
	window:SetLogoSize(logoSizes())
end)
row(framePage, "Toggle dragging", function(button)
	draggable = not draggable
	window:SetDraggable(draggable)
	button.Text = draggable and "Toggle dragging" or "Toggle dragging (locked)"
end)
local cursorFree = true
row(framePage, "Toggle cursor unlock (first person)", function(button)
	cursorFree = not cursorFree
	window:SetUnlockCursor(cursorFree)
	button.Text = cursorFree and "Toggle cursor unlock (first person)" or "Toggle cursor unlock (off)"
end)
local smoothing = cycle({ 0, 8, 20 })
row(framePage, "Cycle drag smoothing (instant / soft / default)", function(button)
	local value = smoothing()
	window:SetDragSmoothing(value)
	button.Text = "Cycle drag smoothing (" .. (value == 0 and "instant" or tostring(value)) .. ")"
end)
row(framePage, "Move window to top-left", function()
	window:SetPosition(Vector2.new(24, 72))
end)
local widths = cycle({ 300, 200, 240 })
local spots = cycle({ Vector2.new(300, 140), Vector2.new(60, 300), Vector2.new(24, 72) })
local logoTint = false
row(framePage, "Cycle core width (animated)", function()
	window:SetWidth(widths())
end)
row(framePage, "Glide to another spot", function()
	window:SetPosition(spots())
end)
row(framePage, "Snap to top-left (no animation)", function()
	window:SetPosition(Vector2.new(24, 72), false) -- pass false as the last argument to skip the animation
end)
row(framePage, "Fold core window into header", function()
	window:ToggleCollapsed() -- the tab list folds up under the header and unfolds again
end)
row(framePage, "Toggle compact mode (icons only)", function()
	window:ToggleCompact() -- text fades out, tab icons center, the window narrows
end)
row(headerPage, "Toggle logo tint (animated)", function()
	logoTint = not logoTint
	window:SetLogoTint(logoTint)
end)
local keyChip
local toggleKey = window:GetToggleKey() -- nil when the hotkey is disabled
_, keyChip = row(menuPage, "Cycle toggle key", function()
	local key = keys()
	window:SetToggleKey(key)
	Animation.SetText(keyChip, string.upper(key.Name))
end, string.upper(toggleKey and toggleKey.Name or "None"))

-- Icons: swap this tab's icon through every source type ---------------------------------------------
local nextIcon = cycle(iconSources)
local iconStatus = label(icons, "Click to try the next icon source")
row(icons, "Next icon source", function()
	local entry = nextIcon()
	if entry[2] then
		icons:SetIcon(entry[2])
		iconStatus.Text = entry[1]
	end
end)
row(icons, "Icon tint on/off", function()
	icons:SetIconTint(not icons.IconTint)
	iconStatus.Text = "IconTint = " .. tostring(icons.IconTint)
end)

-- Tabs: the Tab / Window tab API + signals -----------------------------------------------------
lastEvent = label(tabs, "Last event: -")
local extra = 0
local added = {}

local function addTab()
	extra += 1
	local tab = window:CreateTab({ Name = "Extra " .. extra, Icon = iconSources[1][2] })
	label(tab, "Created at runtime")
	tab.Opened:Connect(function()
		report(tab.Name .. " opened")
	end)
	tab.Closed:Connect(function()
		report(tab.Name .. " closed")
	end)
	tab.Panel.CollapsedChanged:Connect(function(collapsed)
		report(tab.Name .. (collapsed and " folded" or " unfolded"))
	end)
	table.insert(added, tab)
end

-- The core window eases to its new height whenever tabs are added or removed.
row(tabs, "Add a tab", addTab)
row(tabs, "Add 3 tabs (window grows step by step)", function()
	for _ = 1, 3 do
		addTab()
		task.wait(0.25)
	end
end)
row(tabs, "Remove all added tabs", function()
	while #added > 0 do
		local tab = table.remove(added)
		if tab then
			window:RemoveTab(tab)
		end
		task.wait(0.25)
	end
end)
row(tabs, "Remove the last added tab", function()
	local tab = table.remove(added)
	if tab then
		window:RemoveTab(tab)
	end
end)
row(tabs, "Open every tab", function()
	for _, tab in ipairs(window:GetTabs()) do
		tab:Open()
	end
end)
row(tabs, "Close every tab", function()
	for _, tab in ipairs(window:GetTabs()) do
		tab:Close()
	end
end)
row(tabs, "Toggle the Window tab", function()
	windowTab:Toggle()
end)
row(tabs, "Fold the Window panel", function()
	local panel = windowTab.Panel
	panel:SetCollapsed(not panel.Collapsed)
end)
local subCount = 0
row(tabs, "Add a sub-tab to Icons", function()
	subCount += 1
	local sub = icons:AddSubTab({ Name = "Page " .. subCount, Select = true })
	label(sub, "Page " .. subCount .. " content")
end)
row(tabs, "Remove the selected Icons sub-tab", function()
	icons:RemoveSubTab(icons:GetSelectedSubTab())
end)
row(tabs, "Select next Window sub-tab", function()
	local subTabs = windowTab:GetSubTabs()
	local selected = windowTab:GetSelectedSubTab()
	local current = selected and table.find(subTabs, selected) or 0
	windowTab:SelectSubTab(subTabs[current % #subTabs + 1])
end)
local panelWidths = cycle({ 320, 220, 260 })
row(tabs, "Cycle Window panel width", function()
	windowTab:SetWidth(panelWidths())
end)
local clicks = 0
local phrases = { "Text fades between changes", "Click again", "Any label can do this", "Animation.SetText" }
row(tabs, "Animated text: click me", function(button)
	clicks += 1
	Animation.SetText(button, phrases[clicks % #phrases + 1])
end)
row(tabs, "Rename Appearance <-> Look", function()
	local tab = window:GetTab("Appearance") or window:GetTab("Look")
	if tab then
		tab:SetName(tab.Name == "Appearance" and "Look" or "Appearance")
	end
end)

-- Buttons: Tab:AddButton({}) ------
local buttonBasics = buttons:AddSubTab({ Name = "Basics" })
local buttonStates = buttons:AddSubTab({ Name = "States" })

buttonBasics:AddButton({
	Text = "This is a button",
	Func = function()
		print("Button clicked!")
		report("Button clicked!")
	end,
})
buttonBasics:AddButton({
	Text = "Dangerous button",
	Tooltip = "This text is shown as you hover over the button",
	Dangerous = true,
	Func = function()
		report("Dangerous Button clicked!")
	end,
})
buttonBasics:AddButton({ Text = "Primary button", Func = function() report("primary clicked") end })
	:AddButton({ Text = "Sub button", Func = function() report("sub button clicked") end })
buttonBasics:AddButton({ Text = "Icon on the left", Icon = "10734898355", Func = function() report("icon button") end })
buttonBasics:AddButton({ Text = "Safety (click twice)", Safety = true, Dangerous = true, Func = function() report("Safety fired") end })

local iconToggle
local iconButton = buttonStates:AddButton({ Text = "SetIcon: add / remove" })
iconButton.Func = function()
	iconToggle = not iconToggle
	iconButton:SetIcon(iconToggle and "Look" or nil)
end
local targetBtn = buttonStates:AddButton({
	Text = "Target button",
	Tooltip = "Hover tooltip",
	DisabledTooltip = "Disabled: use the button below",
	Func = function() report("Target clicked") end,
})
local disabledToggle = false
buttonStates:AddButton({ Text = "SetDisabled", Func = function()
	disabledToggle = not disabledToggle
	targetBtn:SetDisabled(disabledToggle)
end })
buttonStates:AddButton({ Text = "SetVisible", Func = function()
	targetBtn:SetVisible(not targetBtn.Visible)
end })
buttonStates:AddButton({ Text = "Add, then destroy after 2s", Func = function()
	local temporary = buttonStates:AddButton({ Text = "Temporary", Dangerous = true })
	task.delay(2, function()
		temporary:Destroy()
	end)
end })
buttonStates:AddButton({ Text = "Disabled from the start", Disabled = true, DisabledTooltip = "Not available" })

-- Toggles: Tab:AddToggle({}) -----
local toggleBasics = toggles:AddSubTab({ Name = "Basics" })
local toggleStates = toggles:AddSubTab({ Name = "States" })

toggleBasics:AddToggle({
	Name = "This is a toggle",
	Callback = function(state)
		report("Toggle: " .. tostring(state))
	end,
})
local listened = toggleBasics:AddToggle({ Name = "Listen with OnChanged", Default = true, Tooltip = "Hover tooltip" })
listened:OnChanged(function(state)
	report("OnChanged: " .. tostring(state))
end)
toggleBasics:AddToggle({ Name = "This is a checkbox", Checkbox = true })
toggleBasics:AddToggle({ Name = "Dangerous toggle", Dangerous = true })
toggleBasics:AddToggle({ Name = "Dangerous checkbox", Checkbox = true, Dangerous = true, Default = true })

local targetToggle = toggleStates:AddToggle({
	Name = "Target toggle",
	Tooltip = "Hover tooltip",
	DisabledTooltip = "Disabled: use the button below",
})
toggleStates:AddButton({ Text = "SetState (flip it)", Func = function() targetToggle:SetState(not targetToggle.Value) end })
toggleStates:AddButton({ Text = "SetState without callbacks", Func = function() targetToggle:SetState(not targetToggle.Value, { Callback = false }) end })
toggleStates:AddButton({ Text = "SetState with callbacks", Func = function() targetToggle:SetState(not targetToggle.Value) end })
local renamed = false
toggleStates:AddButton({ Text = "SetName", Func = function()
	renamed = not renamed
	targetToggle:SetName(renamed and "Renamed toggle" or "Target toggle")
end })
toggleStates:AddButton({ Text = "SetDisabled", Func = function() targetToggle:SetDisabled(not targetToggle.Disabled) end })
toggleStates:AddButton({ Text = "SetVisible", Func = function() targetToggle:SetVisible(not targetToggle.Visible) end })
toggleStates:AddToggle({ Name = "Disabled from the start", Disabled = true, DisabledTooltip = "Not available" })

targetToggle:OnChanged(function(value)
	if value then
		print(targetToggle.Name .. ": enabled")
	else
		print(targetToggle.Name .. ": disabled")
	end
end)

-- Inputs: Tab:AddInput({}) ------------------------------------------------------------------------
local inputText = inputs:AddSubTab({ Name = "Text" })
local inputNumbers = inputs:AddSubTab({ Name = "Numbers" })

inputText:AddInput({
	Name = "Alphanumeric (the default mode)",
	Placeholder = "Letters and numbers only",
	Tooltip = "Anything else you type is rejected",
	Callback = function(text)
		report("Input: " .. text)
	end,
})
local letters = inputText:AddInput({ Name = "Alphabetic, at most 8 characters", InputMode = "Alphabetic", MaxLength = 8, AllowEmpty = true })
letters:OnChanged(function(text)
	report("Letters: '" .. text .. "'")
end)
inputText:AddInput({ Name = "Only reports when Enter is pressed", CallbackOnEnter = true, ClearOnFocus = false, Default = "Press Enter", Callback = function(text) report("Entered: " .. text) end })
inputText:AddInput({ Name = "Empty falls back to 'none'", AllowEmpty = "none", Default = "none", ClearOnFocus = false })
inputText:AddInput({ Name = "Disabled", Default = "Locked", Disabled = true, DisabledTooltip = "Not available" })

local quantity = inputNumbers:AddInput({
	Name = "Quantity (0 to 10)",
	InputMode = "Numeric",
	Default = 3,
	Minimum = 0,
	Maximum = 10,
	Callback = function(value)
		report("Quantity: " .. value)
	end,
})
quantity:AddButton({ Text = "Reset", Func = function() quantity:SetText(3) end })
inputNumbers:AddInput({ Name = "Opacity (steps of 0.25)", InputMode = "Numeric", Default = 1, Minimum = 0, Maximum = 1, Stepper = { Step = 0.25 } })
inputNumbers:AddButton({ Text = "Button first" }):AddInput({ Name = "Count", InputMode = "Numeric" })
inputNumbers:AddButton({ Text = "SetText(7) without callbacks", Func = function() quantity:SetText(7, { Callback = false }) end })

-- Dropdowns: Tab:AddDropdown({}) ----------------------------------------------------------------------------------------
local dropdownBasics = dropdowns:AddSubTab({ Name = "Basics" })
local dropdownSpecial = dropdowns:AddSubTab({ Name = "Players & Teams" })
local dropdownApi = dropdowns:AddSubTab({ Name = "Methods" })

local single = dropdownBasics:AddDropdown({ Name = "A dropdown", Values = { "This", "is", "a", "dropdown" }, Default = 1 })
single:OnChanged(function(value)
	report("Selected value: " .. tostring(value))
end)

-- Dictionary Values: the key is what is received, the value is what the user sees.
local items = dropdownBasics:AddDropdown({
	Name = "Dictionary + Multi + DragSelect",
	Values = { item01 = "Excalibur", item05 = "Aegis Shield", item07 = "Longbow", item08 = "Quiver of Endless Arrows" },
	Default = "item01",
	Multi = true,
	DragSelect = true,
	Tooltip = "Click, or press and drag over several rows",
})
items:OnChanged(function(value)
	for key in value do
		report(key .. " -> " .. items.Values[key])
	end
end)

dropdownBasics:AddDropdown({
	Name = "Searchable list with dividers and disabled values",
	Searchable = true,
	MaxVisible = 6,
	Values = {
		"Sword", "Axe",
		Lucent:DropdownDivider(),
		"Bow",
		Lucent:DropdownDivider("Rare items"),
		"Dragon Blade", "Void Staff", "Wand", "Mace", "Dagger", "Spear", "Hammer",
	},
	DisabledValues = { "Axe", "Wand" },
	ValueImages = { Sword = 10709791437, Bow = 10709791437 },
})
dropdownBasics:AddDropdown({
	Name = "KeepDisabledPosition",
	Values = { "Alpha", "Beta", "Gamma", "Delta" },
	DisabledValues = { "Alpha", "Gamma" },
	KeepDisabledPosition = true,
	AllowNone = false,
})
local large = {}
for index = 1, 2000 do
	large[index] = "Item " .. index
end
dropdownBasics:AddDropdown({ Name = "2000 values (a fixed pool of rows)", Values = large, Default = 1200, Searchable = true })

dropdownSpecial:AddDropdown({ Name = "Players (with headshots)", SpecialType = "Player", PlayerImages = true })
dropdownSpecial:AddDropdown({ Name = "Players (without you)", SpecialType = "Player", ExcludeLocalPlayer = true, Multi = true })
dropdownSpecial:AddDropdown({ Name = "Teams", SpecialType = "Team" })

local target = dropdownApi:AddDropdown({ Name = "Target dropdown", Values = { "Red", "Green", "Blue" }, Default = "Green", Tooltip = "Hover tooltip", DisabledTooltip = "Disabled: use the button below" })
dropdownApi:AddButton({ Text = "SetValue(\"Blue\")", Func = function() target:SetValue("Blue") end })
dropdownApi:AddButton({ Text = "SetValue(\"Red\") without callbacks", Func = function() target:SetValue("Red", { Callback = false }) end })
dropdownApi:AddButton({ Text = "SetValues / AddValues", Func = function()
	if target.Values[1] == "Red" then
		target:SetValues({ "Cyan", "Magenta", "Yellow" })
	else
		target:SetValues({ "Red", "Green", "Blue" })
		target:AddValues({ "Purple" })
	end
end })
dropdownApi:AddButton({ Text = "SetDisabledValues({ Blue })", Func = function() target:SetDisabledValues({ "Blue" }) end })
dropdownApi:AddButton({ Text = "SetName", Func = function() target:SetName(target.Name == "Target dropdown" and "Renamed dropdown" or "Target dropdown") end })
dropdownApi:AddButton({ Text = "SetDisabled", Func = function() target:SetDisabled(not target.Disabled) end })
dropdownApi:AddButton({ Text = "SetVisible", Func = function() target:SetVisible(not target.Visible) end })

-- Sliders: Tab:AddSlider({}) -------------------------------------------------------
local sliderBasics = sliders:AddSubTab({ Name = "Basics" })
local sliderStates = sliders:AddSubTab({ Name = "States" })

local sensitivity = sliderBasics:AddSlider({ Name = "Sensitivity", Default = 50, Min = 0, Max = 100, Rounding = 0, Suffix = "%" })
sensitivity:OnChanged(function(value)
	report("Sensitivity: " .. value)
end)
sliderBasics:AddSlider({ Name = "Step of 10 (HideMax)", Default = 20, Step = 10, HideMax = true, Prefix = "$", Tooltip = "Drags in steps of 10" })
sliderBasics:AddSlider({ Name = "Decimals", Default = 0.5, Min = 0, Max = 1, Rounding = 2, Step = 0.25 })
sliderBasics:AddSlider({ Name = "Compact (the name is hidden)", Default = 52, Compact = true })
sliderBasics:AddSlider({ Name = "Double click the value to type", Default = 5, Min = 0, Max = 10, AllowInput = true, Tooltip = "Double click the value on the top right" })
sliderBasics:AddSlider({ Name = "Typed values may leave the range", Default = 5, Min = 0, Max = 10, AllowInput = true, AllowOutOfRange = true })
-- A Step that cannot reach Max is dropped with a warning:
sliderBasics:AddSlider({ Name = "Step 10, Max 99 (warns)", Max = 99, Step = 10 })

local sliderTarget = sliderStates:AddSlider({ Name = "Target slider", Default = 30, Tooltip = "Hover tooltip", DisabledTooltip = "Disabled: use the button below" })
sliderStates:AddButton({ Text = "SetValue(80)", Func = function() sliderTarget:SetValue(80) end })
sliderStates:AddButton({ Text = "SetValue(10) without callbacks", Func = function() sliderTarget:SetValue(10, { Callback = false }) end })
sliderStates:AddButton({ Text = "SetMax(50) / SetMax(100)", Func = function() sliderTarget:SetMax(sliderTarget.Max == 100 and 50 or 100) end })
sliderStates:AddButton({ Text = "SetPrefix / SetSuffix", Func = function()
	sliderTarget:SetPrefix(sliderTarget.Prefix == "" and "~" or "")
	sliderTarget:SetSuffix(sliderTarget.Suffix == "" and " studs" or "")
end })
sliderStates:AddButton({ Text = "SetName", Func = function() sliderTarget:SetName(sliderTarget.Name == "Target slider" and "Renamed slider" or "Target slider") end })
sliderStates:AddButton({ Text = "SetDisabled", Func = function() sliderTarget:SetDisabled(not sliderTarget.Disabled) end })
sliderStates:AddButton({ Text = "SetVisible", Func = function() sliderTarget:SetVisible(not sliderTarget.Visible) end })

-- Keybinds: toggle / button / label :AddKeyPicker({}) -------------------------------------------------------------------------------------------
local keybindBasics = keybinds:AddSubTab({ Name = "Basics" })
local keybindApi = keybinds:AddSubTab({ Name = "Methods" })

local autoFarm = keybindBasics:AddToggle({ Name = "Enable Auto Farm" })
local autoFarmKey = autoFarm:AddKeyPicker({ Name = "Auto Farm Key", Default = "F", Mode = "Toggle", SyncState = true })
autoFarmKey:OnClick(function() report("keybind clicked, active: " .. tostring(autoFarmKey:GetState())) end)
autoFarmKey:OnChanged(function(key, mode) report("keybind is now " .. key .. " (" .. mode .. ")") end)

local lockpick = keybindBasics:AddToggle({ Name = "Auto lockpick safes", Checkbox = true })
lockpick:AddKeyPicker({ Name = "Auto lockpick safes", Default = "MB2", Mode = "Hold", Callback = function(active) report("lockpick " .. tostring(active)) end })

local increase = keybindBasics:AddButton({ Text = "Increase Number" })
increase:AddKeyPicker({
	Name = "Increase Number",
	Default = "X",
	Mode = "Press",
	Modes = { "Press", "Toggle", "Hold", "Always" }, -- the modes the right-click menu allows
	SyncState = true, -- on a button: pressing the key clicks it
	WaitForCallback = true, -- ignore presses while the callback is still running
	Callback = function() report("number increased") end,
})
keybindBasics:AddLabel({ Text = "Labels can carry a keybind too", Size = 14 }):AddKeyPicker({ Name = "Label key", Default = "LeftShift", NoUI = true })
keybindBasics:AddKeyPicker({ Name = "A keybind on its own row", Default = "None", Blacklist = { "W", "A", "S", "D", "MB1" } })

keybindApi:AddButton({ Text = "Lucent:ToggleKeybindMenu()", Func = function() Lucent:ToggleKeybindMenu() end })
keybindApi:AddButton({ Text = "Keybind Menu: ToggleCollapsed", Func = function() if Lucent.KeybindMenu then Lucent.KeybindMenu:ToggleCollapsed() end end })
keybindApi:AddButton({ Text = "SetValue(\"G\", \"Hold\")", Func = function() autoFarmKey:SetValue("G", "Hold") end })
keybindApi:AddButton({ Text = "SetValue(\"F\", \"Toggle\")", Func = function() autoFarmKey:SetValue("F", "Toggle") end })
keybindApi:AddButton({ Text = "SetName", Func = function() autoFarmKey:SetName(autoFarmKey.Name == "Auto Farm Key" and "Renamed key" or "Auto Farm Key") end })
keybindApi:AddButton({ Text = "SetNoUI (hide from the Keybind Menu)", Func = function() autoFarmKey:SetNoUI(not autoFarmKey.NoUI) end })
keybindApi:AddButton({ Text = "SetDisabled", Func = function() autoFarmKey:SetDisabled(not autoFarmKey.Disabled) end })

-- Colorpickers: toggle / label :AddColorpicker({}) ---------------------------------------------------------------------------------------------
local colorBasics = colorpickers:AddSubTab({ Name = "Basics" })
local colorApi = colorpickers:AddSubTab({ Name = "Methods" })

local colorToggle = colorBasics:AddToggle({ Name = "This is a toggle", Default = true })
local chamsColor = colorToggle:AddColorpicker({
	Default = Color3.new(1, 0, 0),
	Title = "Some color",
	Transparency = 0, -- giving a transparency adds the transparency slider
	Resizable = true, -- drag the grip in the corner of the dialog
	Callback = function(color, transparency)
		report(("colorpicker callback: #%s, transparency %.2f"):format(color:ToHex(), transparency or 0))
	end,
})
chamsColor:OnChanged(function(color) -- as many of these as you like; rainbow changes the color every frame, so stay quiet then
	if not chamsColor.Rainbow then
		print("Color changed!", chamsColor.Value, chamsColor.Transparency)
	end
end)

-- A color without transparency (picker.Transparency is nil), on a label, with a fixed size dialog.
local skyLabel = colorBasics:AddLabel({ Text = "Labels can carry a colorpicker too", Size = 14 })
skyLabel:AddColorpicker({ Name = "Sky color", Default = Color3.fromRGB(104, 196, 255), Title = "Sky", Resizable = false })

-- On its own row, next to a keybind on the same toggle: they line up from the right.
local espToggle = colorBasics:AddToggle({ Name = "ESP", Checkbox = true })
espToggle:AddKeyPicker({ Name = "ESP key", Default = "G", Mode = "Toggle", SyncState = true })
espToggle:AddColorpicker({ Name = "ESP color", Default = Color3.fromRGB(73, 230, 133), Transparency = 0.25 })
colorBasics:AddColorpicker({ Name = "A colorpicker on its own row", Default = Color3.fromRGB(255, 120, 160), Title = "Pick a color" })

-- Two more rainbows: enable their rainbow and they will keep their exact time with each other.
colorBasics:AddColorpicker({ Name = "Rainbow A (double click)", Default = Color3.fromRGB(255, 0, 0) }):SetRainbow(true)
colorBasics:AddColorpicker({ Name = "Rainbow B (double click)", Default = Color3.fromRGB(0, 120, 255) }):SetRainbow(true)

colorApi:AddButton({ Text = "SetValue(Color3.fromRGB(0, 255, 140))", Func = function() chamsColor:SetValue(Color3.fromRGB(0, 255, 140)) end })
colorApi:AddButton({ Text = "SetValueRGB(Color3.fromRGB(255, 170, 0), 0.5)", Func = function() chamsColor:SetValueRGB(Color3.fromRGB(255, 170, 0), 0.5) end })
colorApi:AddButton({ Text = "SetValueHSV({ 0.75, 0.8, 1 }, 0)", Func = function() chamsColor:SetValueHSV({ 0.75, 0.8, 1 }, 0) end })
colorApi:AddButton({ Text = "SetValue(white, { Callback = false })", Func = function() chamsColor:SetValue(Color3.new(1, 1, 1), { Callback = false }) end })
colorApi:AddButton({ Text = "SetRainbow (toggle)", Func = function() chamsColor:SetRainbow(not chamsColor.Rainbow) end })

-- Dependency boxes: tab:AddDependencyBox({ Dependencies = { { element, condition }, ... }, Require = "All" | "Any" }) ----------------
local deps = window:CreateTab({ Name = "Dependencies" })
local depBasics = deps:AddSubTab({ Name = "Basics" })
local depAuto = depBasics:AddToggle({ Name = "Auto farm" })
local depMode = depBasics:AddDropdown({ Name = "Mode", Values = { "Easy", "Hard", "Insane" }, Default = "Easy" })
local depPower = depBasics:AddSlider({ Name = "Power", Min = 0, Max = 100, Default = 10 })
local depCode = depBasics:AddInput({ Name = "Secret code", Placeholder = "type: open" })
local depKey = depBasics:AddKeyPicker({ Name = "Mode key", Default = "F", Mode = "Toggle" })

local depBox = depBasics:AddDependencyBox({ Dependencies = { { depAuto, true }, { depMode, { "Hard", "Insane" } } } })
depBox:AddDivider({ Text = "Auto farm is on and the mode is Hard / Insane" })
depBox:AddToggle({ Name = "Farm bosses" })
local depNested = depBox:AddDependencyBox({ Dependencies = { { depPower, { Min = 50 } } } }) -- boxes nest
depNested:AddButton({ Text = "Power is 50 or more", Func = function() report("power button") end })

depBasics:AddLabel({ Text = "The code is \"open\" (ignoring case)", DependsOn = { depCode, "open", Match = "IgnoreCase" } })
depBasics:AddToggle({ Name = "The key is in Hold mode", DependsOn = { depKey, { Mode = "Hold" } } })
depBasics:AddButton({ Text = "Auto farm is off", DependsOn = { depAuto, false } })

-- Labels: Tab:AddLabel({}) ------------------------------------------
local intro = labels:AddLabel({
	Text = '[<font color="rgb(73, 230, 133)">Lucent</font>] every text component supports <b>Rich Text</b> by default!',
})
labels:AddLabel({ Text = "Not wrapped: long text stays on one line and is cut off with an ellipsis at the end", Wrap = false, Size = 12 })
local secret = labels:AddLabel({ Text = "This label starts hidden", Size = 14, Visible = false })

local introTexts = {
	'<b>Bold</b>, <i>italic</i>, <u>underline</u> and <font color="rgb(255,120,160)">colors</font>',
	'[<font color="rgb(73, 230, 133)">Lucent</font>] every text component supports <b>Rich Text</b> by default!',
}
local introIndex = 1
row(labels, "SetText: swap the rich text", function()
	introIndex = introIndex % #introTexts + 1
	intro:SetText(introTexts[introIndex])
end)
local sizes = cycle({ 18, 22, 14 })
row(labels, "SetSize: cycle 18 / 22 / 14", function()
	intro:SetSize(sizes())
end)
local wrapped = labels:AddLabel({ Text = "SetWrap: this longer line wraps onto more lines until wrapping is switched off", Size = 13 })
row(labels, "SetWrap: type out / retract the overflow", function()
	wrapped:SetWrap(not wrapped.Wrapped)
end)
row(labels, "SetVisible: show / hide the hidden label", function()
	secret:SetVisible(not secret.Visible)
end)
row(labels, "Add a label, then destroy it 2s later", function()
	local temporary = labels:AddLabel({ Text = "<i>Temporary label</i> - gone in 2 seconds" })
	task.delay(2, function()
		temporary:SetVisible(false) -- fades out, then its space is released
		task.wait(0.4)
		temporary:Destroy()
	end)
end)

-- Notifications: Lucent:Notify({}) --------------------------------------------------------------------------------------------
local notifyBasics = notifications:AddSubTab({ Name = "Send" })
local notifySettings = notifications:AddSubTab({ Name = "Settings" })

local sent = 0
local persistent -- the notification the buttons below update
notifyBasics:AddButton({
	Text = "Notify (default priority)",
	Func = function()
		sent += 1
		Lucent:Notify({
			Title = "New Message",
			Subtitle = "You received a new message from a friend. (#" .. sent .. ")",
			Icon = "rbxassetid://132228700346004",
			SoundId = "129482258880613",
			Duration = 10,
			Callback = function(reason)
				report("notification closed: " .. reason)
			end,
		})
	end,
})
notifyBasics:AddButton({ Text = "Urgent (stays until closed)", Func = function()
	Lucent:Notify({ Title = "Something broke", Subtitle = "This one has to be closed by hand.", SoundId = "129482258880613", Priority = "Urgent", Persist = true, Source = "Demo" })
end })
notifyBasics:AddButton({ Text = "Warning (closable)", Func = function()
	Lucent:Notify({ Title = "Careful", Subtitle = "A closable warning: a close button, or a click (see Settings).", SoundId = "129482258880613", Priority = "Warning", Closable = true, TitleColor = Color3.fromRGB(255, 226, 170) })
end })
notifyBasics:AddButton({ Text = "Low", Func = function()
	Lucent:Notify({ Title = "FYI", Subtitle = "Low priority, blue.", SoundId = "129482258880613", Priority = "Low", Duration = 4 })
end })
notifyBasics:AddButton({ Text = "Send 8 at once (the cap queues them)", Func = function()
	for index = 1, 8 do
		Lucent:Notify({ Title = "Queued #" .. index, Subtitle = "Urgent ones jump the queue, none is dropped.", Priority = index == 8 and "Urgent" or "Low", SoundId = "129482258880613", Duration = 3 })
	end
end })

notifyBasics:AddDivider({ Text = "Persistent", Margin = 4 })
notifyBasics:AddButton({ Text = "Start a progress notification", Func = function()
	if persistent and not persistent.Closed then
		persistent:Close()
	end
	persistent = Lucent:Notify({ Title = "Downloading", Subtitle = "0%", Persist = true, SoundId = "129482258880613", Priority = "Low", Source = "Updater" })
	task.spawn(function()
		local mine = persistent
		for percent = 10, 100, 10 do
			task.wait(0.4)
			if mine.Closed then
				return
			end
			mine:SetSubtitle(percent .. "%")
		end
		mine:SetTitle("Download finished")
		task.wait(1.5)
		mine:Close()
	end)
end })
notifyBasics:AddButton({ Text = "Dismiss it", Func = function()
	if persistent then
		persistent:Dismiss()
	end
end })

notifySettings:AddDropdown({
	Name = "Side",
	Values = { "TopLeft", "TopRight", "BottomLeft", "BottomRight" },
	Default = Lucent:GetNotifySide(),
	AllowNone = false,
	Callback = function(value)
		Lucent:SetNotifySide(value)
	end,
})
notifySettings:AddSlider({
	Name = "Cap (0 = no cap)",
	Min = 0,
	Max = 10,
	Default = Lucent:GetNotifyCap() == math.huge and 0 or Lucent:GetNotifyCap(),
	Rounding = 0,
	Callback = function(value)
		Lucent:SetNotifyCap(value)
	end,
})
notifySettings:AddDropdown({
	Name = "Close method",
	Values = { "Button", "Click" },
	Default = Lucent:GetNotifyCloseMethod(),
	AllowNone = false,
	Callback = function(value)
		Lucent:SetNotifyCloseMethod(value)
	end,
})
notifySettings:AddButton({ Text = "Clear every notification", Func = function()
	Lucent:ClearNotifications()
end })

-- Dialogs: window:AddDialog({}) ------------------------------------------------------------------------------------------------
dialogs:AddButton({
	Text = "Confirm / cancel",
	Func = function()
		local dialog = window:AddDialog({
			Title = "Test Dialog",
			Description = "This is a test dialog. Please confirm or cancel.",
			AutoDismiss = true,
			BackgroundDismiss = true,
			FooterButtons = {
				Cancel = {
					Title = "Cancel",
					Variant = "Ghost",
					Order = 1,
					Callback = function()
						report("dialog: canceled")
					end,
				},
				Secondary = {
					Title = "Secondary",
					Variant = "Secondary",
					Order = 2,
					Callback = function()
						report("dialog: secondary")
					end,
				},
				Delete = {
					Title = "Delete",
					Variant = "Destructive",
					Order = 3,
					Callback = function()
						report("dialog: deleted")
					end,
				},
				Confirm = {
					Title = "Confirm",
					Variant = "Primary",
					WaitTime = 3, -- 3 seconds before the button can be pressed
					Order = 4,
					Callback = function(self)
						report("dialog: confirmed")
					end,
				},
			},
		})

		-- A dialog takes the Add methods of a tab, and can change its own footer while it's open.
		dialog:AddToggle({
			Name = "Disable Secondary Button",
			Default = false,
			Callback = function(enabled)
				dialog:SetButtonDisabled("Secondary", enabled)
			end,
		})
		dialog:AddInput({
			Text = "Type something here:",
			Callback = function(value)
				report("dialog input: " .. tostring(value))
			end,
		})
		dialog:AddToggle({
			Name = "Send Delete to Right",
			Default = false,
			Callback = function(enabled)
				dialog:SetButtonOrder("Delete", enabled and 5 or 3)
			end,
		})
		dialog.Closed:Connect(function(reason, name)
			report("dialog closed: " .. reason .. (name and (" (" .. name .. ")") or ""))
		end)
	end,
})

dialogs:AddButton({
	Text = "Icon + live title",
	Func = function()
		local dialog = window:AddDialog({
			Title = "Downloading",
			Description = "Preparing the files...",
			Icon = "Download",
			AutoDismiss = false,
			FooterButtons = {
				Hide = { Title = "Hide", Variant = "Ghost", Callback = function(self)
					self:Dismiss()
				end },
			},
		})
		task.spawn(function()
			for step = 1, 3 do
				task.wait(1.5)
				if not dialog:IsOpen() then
					return
				end
				dialog:SetDescription(("Step %d of 3..."):format(step))
			end
			if dialog:IsOpen() then
				dialog:SetTitle("Done")
				dialog:SetDescription("Everything is ready.")
				dialog:AddFooterButton("Open", { Title = "Open", Variant = "Primary", Callback = function()
					report("dialog: open")
				end })
			end
		end)
	end,
})

dialogs:AddButton({
	Text = "Colored text, closes on click outside",
	Func = function()
		window:AddDialog({
			Title = "Careful",
			TitleColor = Color3.fromRGB(255, 166, 66),
			Description = "Clicking the dark background closes this dialog.",
			DescriptionColor = Color3.fromRGB(255, 214, 160),
			BackgroundDismiss = true,
		})
	end,
})

-- Settings: element:AddSettings({}) --------------------------------------------------------------------------------------------
local aimbot = elementSettings:AddToggle({ Text = "Aimbot", Default = false })
local aimbotSettings = aimbot:AddSettings({ Width = 220 })
aimbotSettings:AddSlider({ Text = "FOV", Default = 90, Min = 10, Max = 360, Rounding = 0 })
aimbotSettings:AddToggle({ Name = "Show circle", Default = true })

local teleport = elementSettings:AddButton({ Text = "Teleport", Func = function()
	report("teleport pressed")
end })
local teleportSettings = teleport:AddSettings()
teleportSettings:AddDropdown({ Text = "Target", Values = { "Spawn", "Shop", "Boss" }, Default = 1 })
teleportSettings:AddToggle({ Text = "Tween teleport", Default = true })

local nameInput = elementSettings:AddInput({ Name = "Name", Placeholder = "Type a name" })
local nameSettings = nameInput:AddSettings()
nameSettings:AddToggle({ Name = "Trim spaces", Default = true })

local modeDropdown = elementSettings:AddDropdown({ Name = "Mode", Values = { "Legit", "Rage" }, Default = 1 })
local modeSettings = modeDropdown:AddSettings()
modeSettings:AddSlider({ Name = "Smoothing", Default = 5, Min = 0, Max = 10 })

local openSettings = elementSettings:AddLabel({ Text = "A label with settings" })
openSettings:AddSettings():AddLabel({ Text = "Settings can hold labels too." })

elementSettings:AddButton({ Text = "Open / close the aimbot settings", Func = function()
	aimbotSettings:Toggle()
end })

-- Images: Tab:AddImage({}) ---------------------------------------------------------------------------------------------
local logo = images:AddImage({
	Image = "91379394635182",
	Transparency = 0,
	TintColor = Color3.new(1, 1, 1),
	RectOffset = Vector2.zero, -- the part of the picture that is shown: zero size = all of it
	RectSize = Vector2.zero,
	ScaleType = Enum.ScaleType.Fit,
	Height = 200,
	Callback = function(image)
		report("image changed: " .. image)
	end,
})

images:AddDivider({ Text = "Methods", Margin = 6 })
images:AddButton({
	Text = "SetImage (another asset)",
	Func = function()
		logo:SetImage(logo.Image:find("91379394635182") and 4155801252 or "http://www.roblox.com/asset/?id=91379394635182")
	end,
})
images:AddSlider({
	Name = "Transparency",
	Min = 0,
	Max = 1,
	Default = 0,
	Rounding = 2,
	Callback = function(value)
		logo:SetTransparency(value, false)
	end,
})
images:AddButton({
	Text = "Tint: toggle red",
	Func = function()
		logo:SetTintColor(logo.TintColor == Color3.new(1, 1, 1) and Color3.fromRGB(255, 200, 200) or Color3.new(1, 1, 1))
	end,
})
images:AddSlider({
	Name = "Height",
	Min = 40,
	Max = 320,
	Default = 200,
	Rounding = 0,
	Callback = function(value)
		logo:SetHeight(value, false)
	end,
})
images:AddDropdown({
	Name = "ScaleType",
	Values = { "Fit", "Crop", "Stretch", "Slice", "Tile" },
	Default = "Fit",
	Callback = function(value)
		logo:SetScaleType(value)
	end,
})
images:AddToggle({
	Name = "Visible",
	Default = true,
	Callback = function(value)
		logo:SetVisible(value)
	end,
})

-- Dividers: Tab:AddDivider({}) ---------------------------------
local dividerBasics = dividers:AddSubTab({ Name = "Basics" })
local dividerSpacing = dividers:AddSubTab({ Name = "Spacing" })

dividerBasics:AddLabel({ Text = "Above a plain divider", Size = 13 })
dividerBasics:AddDivider()
dividerBasics:AddLabel({ Text = "Below it. The next divider has text in the middle:", Size = 13 })
dividerBasics:AddDivider({ Text = "Section" })
dividerBasics:AddLabel({ Text = "Divider text supports RichText, like every Lucent text:", Size = 13 })
dividerBasics:AddDivider({ Text = '<font color="rgb(73, 230, 133)">Rich</font> <b>Text</b>' })
dividerBasics:AddLabel({ Text = "Text that doesn't fit is cut off with an ellipsis:", Size = 13 })
dividerBasics:AddDivider({ Text = "A very long divider title that is far too wide for this panel" })
row(dividerBasics, "Add a divider, then destroy it 2s later", function()
	local temporary = dividerBasics:AddDivider({ Text = "Temporary", Margin = 6 })
	task.delay(2, function()
		temporary:Destroy() -- removes it and its space
	end)
end)

dividerSpacing:AddLabel({ Text = "Margin = 0 (the default): only the container's own 4px gap", Size = 13 })
dividerSpacing:AddDivider({ Text = "Default" })
dividerSpacing:AddLabel({ Text = "Margin = 12: 12px more above and below", Size = 13 })
dividerSpacing:AddDivider({ Text = "Margin = 12", Margin = 12 })
dividerSpacing:AddLabel({ Text = "MarginTop = 18 and MarginBottom = 0 override Margin = 4", Size = 13 })
dividerSpacing:AddDivider({ Text = "Top 18, bottom 0", Margin = 4, MarginTop = 18, MarginBottom = 0 })
dividerSpacing:AddLabel({ Text = "Only MarginBottom = 14 (a plain line works too):", Size = 13 })
dividerSpacing:AddDivider({ MarginBottom = 14 })
dividerSpacing:AddLabel({ Text = "The end", Size = 13 })

-- Signals ------------------------------------------------------------------------------------
window.VisibleChanged:Connect(function(visible)
	report(visible and "menu shown" or "menu hidden")
end)
window.CompactChanged:Connect(function(compact)
	report(compact and "core window compact" or "core window full")
end)
window.CollapsedChanged:Connect(function(collapsed)
	report(collapsed and "core window folded" or "core window unfolded")
end)
window.TabAdded:Connect(function(tab)
	report("tab added: " .. tab.Name)
end)
window.TabRemoved:Connect(function(tab)
	report("tab removed: " .. tab.Name)
end)
Theme.Changed:Connect(function(key)
	report("theme " .. key)
end)
for _, tab in ipairs(window:GetTabs()) do
	tab.SubTabChanged:Connect(function(subTab)
		report(tab.Name .. " > " .. subTab.Name)
	end)
	tab.Opened:Connect(function()
		report(tab.Name .. " opened")
	end)
	tab.Closed:Connect(function()
		report(tab.Name .. " closed")
	end)
end