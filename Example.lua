--[[
	Lucent example

	Run it from the executor:
		loadstring(readfile("Lucent/Example.lua"))()

	Lucent:CreateNavigation({...}) builds the core window and returns it: window:CreateTab, window:Hide, window:SetTitle, window.VisibleChanged, and so on.

	Right Shift (or the key you pick in the "Window" tab) toggles the menu with the animated blur.
	Tabs are split into sub-tabs (strip under each panel header). Lucent has no button/toggle components yet (they are on the roadmap), so the example builds
	its own small rows inside each tab's container - that is exactly what Tab:GetContainer() is for.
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
	Blur = true,
	BlurSize = 22,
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
	button.Font = Theme.Get("Font")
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
	return button, chipLabel
end

local function label(tab, text)
	local holder = Instance.new("TextLabel")
	holder.Size = UDim2.new(1, 0, 0, 26)
	holder.BackgroundTransparency = 1
	holder.Font = Theme.Get("Font")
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
Icons.Register("Palette", "rbxassetid://10734910430")

local iconSources = {
	{ "rbxassetid string", "rbxassetid://6031094678" },
	{ "getcustomasset() result", customAsset },
	{ "workspace file path", logoPath },
	{ "https URL (downloaded + cached)", "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/lucent_logo.png" },
	{ "table: sprite rect + no tint", { Image = logoPath, RectOffset = Vector2.new(0, 0), RectSize = Vector2.new(160, 160), Tint = false } },
	{ "invalid id (falls back to a badge)", "rbxassetid://0000000" },
}

-- 5. Tabs ------------------------------------------------------------------------------------
local appearance = window:CreateTab({ Name = "Appearance", Icon = "Palette", IconTint = false })
local windowTab = window:CreateTab({ Name = "Window", Icon = 6031094678, Open = true })
local icons = window:CreateTab({ Name = "Icons", Icon = customAsset or logoPath, IconTint = false })
local tabs = window:CreateTab({ Name = "Tabs" }) -- no icon: lettered badge
local buttons = window:CreateTab({ Name = "Buttons" })
local toggles = window:CreateTab({ Name = "Toggles" })
local inputs = window:CreateTab({ Name = "Inputs" })
local labels = window:CreateTab({ Name = "Labels" })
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
-- Enum.Font.Montserrat exists in the engine but is hidden from the API dump Luau LSP takes its types from, so the editor
-- reports it as missing. Looking it up by name avoids that (and falls back for clients that really lack it).
local montserrat = (Enum.Font:FromName("Montserrat") or Enum.Font.GothamMedium) :: Enum.Font
local fonts = cycle({
	{ montserrat, montserrat }, { Enum.Font.Code, Enum.Font.Code }, { Enum.Font.GothamMedium, Enum.Font.GothamBold },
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
local framePage = windowTab:AddSubTab({ Name = "Frame", Icon = 6031094678 })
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

-- Buttons: Tab:AddButton({ Text, Func, Icon, Safety, Tooltip, DisabledTooltip, Dangerous, Disabled, Visible }) ------
-- A configuration table. Methods: SetIcon, SetDisabled, SetVisible, AddButton, Destroy.
-- :AddButton(config) on a button puts a SubButton next to it; the row is shared equally.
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
	iconButton:SetIcon(iconToggle and "Palette" or nil)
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

-- Toggles: Tab:AddToggle({ Name, Default, Tooltip, DisabledTooltip, Checkbox, Callback, Dangerous, Disabled, Visible }) -----
-- Methods: SetState, SetName, SetDisabled, SetVisible, OnChanged, Destroy. toggle.Value is the current state.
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
toggleStates:AddButton({ Text = "SetState with callbacks", Func = function() targetToggle:SetState(not targetToggle.Value)() end })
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

-- Inputs: Tab:AddInput({ Name, Default, InputMode, ClearOnFocus, Placeholder, AllowEmpty, MaxLength, Tooltip, DisabledTooltip,
-- Callback, CallbackOnEnter, Disabled, Visible }) ------------------------------------------------------------------------
-- InputMode "Numeric" adds Minimum, Maximum and Stepper = { Step, Rounding }, shrinks the box to half the row and puts "-" and "+"
-- around it. The free half takes one chained button: input:AddButton({...}), or button:AddInput({...}) the other way round.
-- Methods: SetName, SetText, SetDisabled, SetVisible, OnChanged, AddButton, Destroy. input.Value is the current value.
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

-- Labels: Tab:AddLabel({ Text, Wrap, Size, Visible }) ------------------------------------------
-- Every label supports RichText. Settings: Text (default nil), Wrap (default true), Size (default 14),
-- Visible (default true). Methods: SetText, SetSize, SetWrap, SetVisible, Destroy.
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

-- Dividers: Tab:AddDivider({ Text, Margin, MarginTop, MarginBottom }) ---------------------------------
-- A divider only separates elements: it has no options and no callbacks, and its one method is Destroy.
-- Arguments: text (default nil = a plain line), margin (default 0, above and below), marginTop and marginBottom
-- (default margin; they take priority over it). SubTab:AddDivider takes the same arguments.
local dividerBasics = dividers:AddSubTab({ Name = "Basics" })
local dividerSpacing = dividers:AddSubTab({ Name = "Spacing" })

dividerBasics:AddLabel({ Text = "Above a plain divider", Size = 13 })
dividerBasics:AddDivider()
dividerBasics:AddLabel({ Text = "Below it. The next divider has text in the middle:", Size = 13 })
dividerBasics:AddDivider({ Text = "Section" })
dividerBasics:AddLabel({ Text = "Divider text supports RichText, like every Lucent text:", Size = 13 })
dividerBasics:AddDivider({ Text = '<font color="rgb(73, 230, 133)">Rich</font> <b>Text</b>' })
dividerBasics:AddLabel({ Text = "Text that does not fit is cut off with an ellipsis:", Size = 13 })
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