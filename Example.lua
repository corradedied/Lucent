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
		SurfaceTransparency = 0.2,
		BackdropTransparency = 0.7,
	},
}

if isfile("Lucent/src/init.lua") then
	config.LocalPath = "Lucent/src" -- loads src/ and assets/ from the executor workspace
end
env.LucentConfig = config

local Lucent = loadstring(
	(config.LocalPath and readfile("Lucent/src/init.lua"))
		or game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"),
	"=Lucent"
)()

local Theme = Lucent.Theme
local Icons = Lucent.Icons
local Animation = Lucent.Animation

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

-- A clickable row inside a tab's panel (Tab:GetContainer() is the panel's content frame).
local function row(tab, text, callback)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 30)
	button.BackgroundColor3 = Theme.Get("Highlight")
	button.BackgroundTransparency = 1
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

	button.MouseEnter:Connect(function()
		Animation.To(button, "Fast", { BackgroundTransparency = Theme.Get("HoverTransparency") })
	end)
	button.MouseLeave:Connect(function()
		Animation.To(button, "Fast", { BackgroundTransparency = 1 })
	end)
	button.Activated:Connect(function()
		callback(button)
	end)
	return button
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

local iconSources = {
	{ "rbxassetid string", "rbxassetid://6031094678" },
	{ "getcustomasset() result", customAsset },
	{ "workspace file path", logoPath },
	{ "https URL (downloaded + cached)", "https://raw.githubusercontent.com/corradedied/Lucent/main/assets/logo.png" },
	{ "table: sprite rect + no tint", { Image = logoPath, RectOffset = Vector2.new(0, 0), RectSize = Vector2.new(160, 160), Tint = false } },
	{ "invalid id (falls back to a badge)", "rbxassetid://0000000" },
}

-- 4. Tabs ------------------------------------------------------------------------------------
local appearance = Lucent:CreateTab({ Name = "Appearance", Icon = "gem", IconTint = false })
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
local transparencies = cycle({ 0.05, 0.22, 0.4, 0.6 })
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
row(menuPage, "Cycle toggle key", function(button)
	local key = keys()
	Lucent:SetToggleKey(key)
	button.Text = "Toggle key: " .. key.Name
end)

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
	icons:SetIcon(icons.Icon, not icons.IconTint)
	iconStatus.Text = "IconTint = " .. tostring(icons.IconTint)
end)

-- Tabs: the Tab / Window tab API + signals -----------------------------------------------------
lastEvent = label(tabs, "Last event: -")
local extra = 0
local added = {}

row(tabs, "Add a tab", function()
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
row(tabs, "Rename Appearance <-> Look", function()
	local tab = Lucent:GetTab("Appearance") or Lucent:GetTab("Look")
	tab:SetName(tab.Name == "Appearance" and "Look" or "Appearance")
end)

-- Signals ------------------------------------------------------------------------------------
Lucent.VisibleChanged:Connect(function(visible)
	report(visible and "menu shown" or "menu hidden")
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
