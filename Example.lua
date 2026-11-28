--[[
	Lucent example

	Run it from the executor:
		loadstring(readfile("Lucent/Example.lua"))()

	Right Shift (or the key you pick in the "Window" tab) toggles the menu with the animated blur.
	Tabs are split into sub-tabs (strip under each panel header). Lucent has no button/toggle components yet (they are on the roadmap), so the example builds
	its own small rows inside each tab's container - that is exactly what Tab:GetContainer() is for.
]]

local env = (typeof(getgenv) == "function" and getgenv()) or _G

-- 1. Configuration: every option, set BEFORE loading ------------------------------------------
local config = {
	Title = "Lucent",
	Subtitle = "Example script",
	Logo = nil, -- nil = built-in logo, false = none, or any icon source
	LogoSize = 40,
	Position = Vector2.new(24, 72),
	Width = 240,
	Draggable = true,
	ToggleKey = Enum.KeyCode.RightShift, -- or "RightShift", or false to disable the hotkey
	Visible = true,
	Blur = true,
	BlurSize = 22,
	Theme = {
		Accent = Color3.fromRGB(104, 196, 255),
		SurfaceTransparency = 0.5, -- how much of the blurred game shows through the panels
		BackdropTransparency = 0.7,
	},
}

if isfile("Lucent/src/init.lua") then
	config.LocalPath = "lucent/src"; config.AssetsPath = "lucent/assets" -- loads src/ and assets/ from the executor workspace
end
env.LucentConfig = config

local Lucent = loadstring(
	(config.LocalPath and readfile("lucent/src/init.lua"))
		or game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"),
	"=Lucent"
)()

local Theme = Lucent.Theme
local Icons = Lucent.Icons
local Animation = Lucent.Animation
local Glass = Lucent.Glass

-- 2. Small helpers ---------------------------------------------------------------------------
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

-- 3. Icons: every kind of source --------------------------------------------------------------
local logoPath = "Lucent/assets/logo.png"
local customAsset = isfile(logoPath) and getcustomasset(logoPath) or nil -- what getcustomasset returns works as-is

Icons.Register("gem", Icons.Logo) -- your own names for any source
Icons.Register("Palette", "rbxassetid://10734910430")

local iconSources = {
	{ "rbxassetid string", "rbxassetid://6031094678" },
	{ "getcustomasset() result", customAsset },
	{ "workspace file path", logoPath },
	{ "https URL (downloaded + cached)", "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/logo.png" },
	{ "table: sprite rect + no tint", { Image = logoPath, RectOffset = Vector2.new(0, 0), RectSize = Vector2.new(160, 160), Tint = false } },
	{ "invalid id (falls back to a badge)", "rbxassetid://0000000" },
}

-- 4. Tabs ------------------------------------------------------------------------------------
local appearance = Lucent:CreateTab({ Name = "Appearance", Icon = "Palette", IconTint = false })
local window = Lucent:CreateTab({ Name = "Window", Icon = 6031094678, Open = true })
local icons = Lucent:CreateTab({ Name = "Icons", Icon = customAsset or logoPath, IconTint = false })
local tabs = Lucent:CreateTab({ Name = "Tabs" }) -- no icon: lettered badge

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
local fonts = cycle({
	{ Enum.Font.Montserrat, Enum.Font.Montserrat }, { Enum.Font.Code, Enum.Font.Code }, { Enum.Font.GothamMedium, Enum.Font.GothamBold },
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
local menuPage = window:AddSubTab({ Name = "Menu" })
local headerPage = window:AddSubTab({ Name = "Header", Icon = "gem", IconTint = false })
local framePage = window:AddSubTab({ Name = "Frame", Icon = 6031094678 })
local blurOn, draggable, subtitleOn = true, true, true
local titles = cycle({ "Prism", "Lucent", "Glass" })
local logoSizes = cycle({ 56, 28, 40 })
local blurSizes = cycle({ 36, 8, 22 })
local keys = cycle({ Enum.KeyCode.Insert, Enum.KeyCode.RightControl, Enum.KeyCode.RightShift })
local logos = cycle({ false, logoPath, Icons.Logo })

row(menuPage, "Hide for 2s (blur eases out/in)", function()
	Lucent:Hide()
	task.delay(2, function()
		Lucent:Show()
	end)
end)
row(menuPage, "Toggle background blur", function(button)
	blurOn = not blurOn
	Lucent:SetBlur(blurOn)
	button.Text = blurOn and "Toggle background blur" or "Toggle background blur (off)"
end)
row(menuPage, "Cycle blur size", function()
	Lucent:SetBlurSize(blurSizes())
end)
row(headerPage, "Cycle title", function()
	Lucent:SetTitle(titles())
end)
row(headerPage, "Toggle subtitle", function()
	subtitleOn = not subtitleOn
	Lucent:SetSubtitle(subtitleOn and "Example script" or false)
end)
row(headerPage, "Cycle logo (none / file / built-in)", function()
	Lucent:SetLogo(logos())
end)
row(headerPage, "Cycle logo size", function()
	Lucent:SetLogoSize(logoSizes())
end)
row(framePage, "Toggle dragging", function(button)
	draggable = not draggable
	Lucent:SetDraggable(draggable)
	button.Text = draggable and "Toggle dragging" or "Toggle dragging (locked)"
end)
row(framePage, "Move window to top-left", function()
	Lucent:SetPosition(Vector2.new(24, 72))
end)
local widths = cycle({ 300, 200, 240 })
local spots = cycle({ Vector2.new(300, 140), Vector2.new(60, 300), Vector2.new(24, 72) })
local logoTint = false
row(framePage, "Cycle core width (animated)", function()
	Lucent:SetWidth(widths())
end)
row(framePage, "Glide to another spot", function()
	Lucent:SetPosition(spots())
end)
row(framePage, "Snap to top-left (no animation)", function()
	Lucent:SetPosition(Vector2.new(24, 72), false) -- pass false as the last argument to skip the animation
end)
row(framePage, "Fold core window into header", function()
	Lucent:ToggleCollapsed() -- the tab list folds up under the header and unfolds again
end)
row(headerPage, "Toggle logo tint (animated)", function()
	logoTint = not logoTint
	Lucent:SetLogoTint(logoTint)
end)
local keyChip
_, keyChip = row(menuPage, "Cycle toggle key", function()
	local key = keys()
	Lucent:SetToggleKey(key)
	Animation.SetText(keyChip, string.upper(key.Name))
end, string.upper(Lucent:GetToggleKey().Name))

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
	local tab = Lucent:CreateTab({ Name = "Extra " .. extra, Icon = iconSources[1][2] })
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
		Lucent:RemoveTab(table.remove(added))
		task.wait(0.25)
	end
end)
row(tabs, "Remove the last added tab", function()
	local tab = table.remove(added)
	if tab then
		Lucent:RemoveTab(tab)
	end
end)
row(tabs, "Open every tab", function()
	for _, tab in ipairs(Lucent:GetTabs()) do
		tab:Open()
	end
end)
row(tabs, "Close every tab", function()
	for _, tab in ipairs(Lucent:GetTabs()) do
		tab:Close()
	end
end)
row(tabs, "Toggle the Window tab", function()
	Lucent:GetTab("Window"):Toggle()
end)
row(tabs, "Fold the Window panel", function()
	local panel = Lucent:GetTab("Window").Panel
	panel:SetCollapsed(not panel.Collapsed)
end)
local subCount = 0
row(tabs, "Add a sub-tab to Icons", function()
	subCount += 1
	local sub = Lucent:GetTab("Icons"):AddSubTab({ Name = "Page " .. subCount, Select = true })
	label(sub, "Page " .. subCount .. " content")
end)
row(tabs, "Remove the selected Icons sub-tab", function()
	local icons = Lucent:GetTab("Icons")
	icons:RemoveSubTab(icons:GetSelectedSubTab())
end)
row(tabs, "Select next Window sub-tab", function()
	local window = Lucent:GetTab("Window")
	local subTabs = window:GetSubTabs()
	local current = table.find(subTabs, window:GetSelectedSubTab()) or 0
	window:SelectSubTab(subTabs[current % #subTabs + 1])
end)
local panelWidths = cycle({ 320, 220, 260 })
row(tabs, "Cycle Window panel width", function()
	Lucent:GetTab("Window"):SetWidth(panelWidths())
end)
local clicks = 0
local phrases = { "Text fades between changes", "Click again", "Any label can do this", "Animation.SetText" }
row(tabs, "Animated text: click me", function(button)
	clicks += 1
	Animation.SetText(button, phrases[clicks % #phrases + 1])
end)
row(tabs, "Rename Appearance <-> Look", function()
	local tab = Lucent:GetTab("Appearance") or Lucent:GetTab("Look")
	tab:SetName(tab.Name == "Appearance" and "Look" or "Appearance")
end)

-- Signals ------------------------------------------------------------------------------------
Lucent.VisibleChanged:Connect(function(visible)
	report(visible and "menu shown" or "menu hidden")
end)
Lucent.CollapsedChanged:Connect(function(collapsed)
	report(collapsed and "core window folded" or "core window unfolded")
end)
Lucent.TabAdded:Connect(function(tab)
	report("tab added: " .. tab.Name)
end)
Lucent.TabRemoved:Connect(function(tab)
	report("tab removed: " .. tab.Name)
end)
Theme.Changed:Connect(function(key)
	report("theme " .. key)
end)
for _, tab in ipairs(Lucent:GetTabs()) do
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

return Lucent