-- Notifier: shows the notifications (Elements/Notification). It owns everything they share:
--   - it's own ScreenGui, so notifications appear whether the menu is open or not
--   - the screen corner they stack in (Notifier.SetSide) and the queue: at most Notifier.Cap of them are on screen, the rest wait
--     and are shown as places are freed - the most important first, then in the order they were sent. Nothing is ever dropped
--   - the priorities: names with numbers, the lower the number the more important. A priority colors its notification (urgent is
--     red, warning orange, low blue - see the Notify theme keys) and moves it forward in the queue
--   - reporting errors: notifications for what goes wrong in Lucent or in the script (Notifier.SetErrorReporting)
--
--   - how a Closable notification is closed (Notifier.SetCloseMethod): a close "Button" or a "Click" anywhere on it
--
local import = ...
local Theme = import("Systems/Theme")
local Container = import("Systems/Container")
local Services = import("Systems/Services")
local Notification = import("Elements/Notification")

local Notifier = {}

Notifier.WIDTH = 320
local MARGIN = 16 -- from the screen edge
local TOP_GAP = 8 -- the top corners start this far below Roblox's own top bar
Notifier.GAP = 8 -- every slot between two notifications is this much taller
local GAP = Notifier.GAP
local SLIDE = Notifier.WIDTH + MARGIN + 24

Notifier.DefaultPriorities = { Urgent = 0, Warning = 1, Low = 2 }
Notifier.DefaultSide = "BottomRight"
Notifier.DefaultCap = 5
Notifier.DefaultCloseMethod = "Button"

local SIDES = {
	TopLeft = { Top = true, Left = true },
	TopRight = { Top = true, Left = false },
	BottomLeft = { Top = false, Left = true },
	BottomRight = { Top = false, Left = false },
}

-- the color of a priority comes from its name when it says what it is, otherwise from it's importantance
local COLOR_OF_NAME = {
	urgent = "NotifyUrgent", critical = "NotifyUrgent", error = "NotifyUrgent", fatal = "NotifyUrgent", danger = "NotifyUrgent",
	warning = "NotifyWarning", warn = "NotifyWarning", medium = "NotifyWarning",
	low = "NotifyLow", info = "NotifyLow", debug = "NotifyLow", notice = "NotifyLow",
}

Notifier.Side = Notifier.DefaultSide
Notifier.Cap = Notifier.DefaultCap
Notifier.CloseMethod = Notifier.DefaultCloseMethod
Notifier.Holder = nil -- the list the notifications are in; made with the first one

local gui, layout = nil, nil
local active = {} -- shown (and not closing), oldest first
local queue = {} -- waiting, in the order they will be shown
local nextOrder = 0
local levels = {} -- { { Name, Value } } by value
local byName = {} -- [lower case name] = level
local warnedNames = {}

-- Priorities ---------------------------------------------------------------------------------------------------------------

local function setLevels(priorities)
	table.clear(levels)
	table.clear(byName)
	for name, value in pairs(priorities) do
		local level = { Name = name, Value = value }
		table.insert(levels, level)
		byName[name:lower()] = level
	end
	table.sort(levels, function(a, b)
		if a.Value ~= b.Value then
			return a.Value < b.Value
		end
		return a.Name < b.Name
	end)
end
setLevels(Notifier.DefaultPriorities)

local function lerpColor(position)
	local urgent, warning, low = Theme.Get("NotifyUrgent"), Theme.Get("NotifyWarning"), Theme.Get("NotifyLow")
	if position <= 0.5 then
		return urgent:Lerp(warning, position * 2)
	end
	return warning:Lerp(low, (position - 0.5) * 2)
end

local function colorOf(name, value)
	local key = name and COLOR_OF_NAME[name:lower()]
	if key then
		return Theme.Get(key)
	end
	local first, last = levels[1].Value, levels[#levels].Value
	if first == last then
		return Theme.Get("NotifyLow")
	end
	return lerpColor(math.clamp((value - first) / (last - first), 0, 1))
end

-- Turns what was given as Priority (a name, a number or nil) into { Name, Value, Color }.
function Notifier:ResolvePriority(input)
	local level
	if type(input) == "string" then
		level = byName[input:lower()]
		if not level and not warnedNames[input] then
			warnedNames[input] = true
			warn(("Lucent: unknown notification priority %q (the priorities are %s)"):format(input, Notifier.DescribePriorities()))
		end
	elseif type(input) == "number" then
		for _, candidate in ipairs(levels) do
			if candidate.Value == input then
				level = candidate
				break
			end
		end
		if not level then
			return { Name = nil, Value = input, Color = colorOf(nil, input) }
		end
	end
	level = level or levels[#levels] -- if no priority, use the least important one
	return { Name = level.Name, Value = level.Value, Color = colorOf(level.Name, level.Value) }
end

function Notifier.DescribePriorities()
	local parts = {}
	for _, level in ipairs(levels) do
		table.insert(parts, ("%s = %s"):format(level.Name, tostring(level.Value)))
	end
	return table.concat(parts, ", ")
end

local function validatePriorities(priorities)
	assert(
		type(priorities) == "table",
		"Lucent: the notification priorities must be a table of names and numbers, e.g. { Urgent = 0, Warning = 1, Low = 2 }"
	)
	local clean, count = {}, 0
	for name, value in pairs(priorities) do
		assert(type(name) == "string" and name ~= "", "Lucent: a notification priority needs a name, e.g. Urgent = 0")
		assert(type(value) == "number", ("Lucent: the notification priority %q must be a number (lower = more important)"):format(name))
		clean[name] = value
		count += 1
	end
	assert(count > 0, "Lucent: the notification priorities need at least one priority")
	return clean
end

-- Replaces the priorities, e.g. { Urgent = 0, Warning = 1, Low = 2 }. Notifications already on screen or waiting follow.
function Notifier.SetPriorities(priorities)
	setLevels(validatePriorities(priorities))
	for _, note in ipairs(active) do
		note:_refreshPriority()
	end
	for _, note in ipairs(queue) do
		note:_refreshPriority()
	end
	Notifier._sortQueue()
	Notifier._pump()
end

function Notifier.GetPriorities()
	local copy = {}
	for _, level in ipairs(levels) do
		copy[level.Name] = level.Value
	end
	return copy
end

-- A level by name, or the fallback: "Urgent" / "Warning" may be called differently in a custom table.
-- Used for what the library reports itself.
function Notifier.LevelNamed(name, rank)
	local level = byName[name:lower()] or levels[math.min(rank, #levels)]
	return level.Name
end

-- Where they're ------------------------------------------------------------------------------------------------------------

local function normalizeSide(side)
	if type(side) ~= "string" then
		return nil
	end
	local key = side:lower():gsub("[%s_%-]", "")
	for name in pairs(SIDES) do
		if name:lower() == key then
			return name
		end
	end
	return nil
end

local function applySide()
	if not gui then
		return
	end
	local side = SIDES[Notifier.Side]
	local topInset = math.max(Services.GuiService:GetGuiInset().Y, 36) + TOP_GAP
	local x = side.Left and 0 or 1
	local direction = side.Left and 1 or -1
	local holder = Notifier.Holder
	if side.Top then
		holder.AnchorPoint = Vector2.new(x, 0)
		holder.Position = UDim2.new(x, direction * MARGIN, 0, topInset)
		holder.Size = UDim2.new(1, -2 * MARGIN, 1, -(topInset + MARGIN))
		layout.VerticalAlignment = Enum.VerticalAlignment.Top
	else
		holder.AnchorPoint = Vector2.new(x, 1)
		holder.Position = UDim2.new(x, direction * MARGIN, 1, -(MARGIN - GAP)) -- the newest has the gap below it
		holder.Size = UDim2.new(1, -2 * MARGIN, 1, -(topInset + MARGIN))
		layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	end
	layout.HorizontalAlignment = side.Left and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right
	for _, note in ipairs(active) do
		if note._slot then
			note._slot.LayoutOrder = Notifier:_orderOf(note)
		end
	end
end

-- Newest closest to the screen edge: at the top the newest is first in the list, at the bottom it's last.
function Notifier:_orderOf(note)
	if SIDES[Notifier.Side].Top then
		return -note._order
	end
	return note._order
end

-- Which way a notification slides in from (and out to).
function Notifier:_slideOffset()
	return SIDES[Notifier.Side].Left and -SLIDE or SLIDE
end

-- Moves every notification to another corner: "TopLeft", "TopRight", "BottomLeft" or "BottomRight".
function Notifier.SetSide(side)
	local name = normalizeSide(side)
	assert(
		name,
		'Lucent: a notification side must be "TopLeft", "TopRight", "BottomLeft" or "BottomRight"'
	)
	Notifier.Side = name
	applySide()
end

function Notifier.GetSide()
	return Notifier.Side
end

-- The most notifications on screen at once (default 5). The rest wait in the queue.
function Notifier.SetCap(cap)
	if cap == nil then
		cap = Notifier.DefaultCap
	end
	if cap == false or cap == 0 or cap == math.huge then
		Notifier.Cap = math.huge
	else
		assert(type(cap) == "number" and cap >= 1, "Lucent: the notification cap must be a number of at least 1 (or 0 / false for no cap)")
		Notifier.Cap = math.floor(cap)
	end
	Notifier._pump()
end

function Notifier.GetCap()
	return Notifier.Cap
end

-- How a Closable notification is closed: "Button" (default) shows a close button; "Click" has no button and a click anywhere
-- on the notification closes it.
function Notifier.SetCloseMethod(method)
	local name = type(method) == "string" and method:lower() or nil
	if name == "button" then
		name = "Button"
	elseif name == "click" then
		name = "Click"
	else
		error('Lucent: a notification CloseMethod must be "Button" or "Click"', 0)
	end
	Notifier.CloseMethod = name
	for _, note in ipairs(active) do
		note:_applyCloseMethod(name)
	end
end

function Notifier.GetCloseMethod()
	return Notifier.CloseMethod
end

-- Showing --------------------------------------------------------------------------------------------------------------------

local function ensureGui()
	if gui and gui.Parent then
		return
	end
	gui = Container.Create()
	gui.Name = gui.Name -- random, like the window's
	local holder = Instance.new("Frame")
	holder.Name = "Notifications"
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.Parent = gui
	Notifier.Holder = holder

	layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Parent = holder

	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(Notifier.WIDTH, math.huge)
	limit.Parent = holder

	applySide()
end

function Notifier._sortQueue()
	table.sort(queue, function(a, b)
		if a.Priority ~= b.Priority then
			return a.Priority < b.Priority
		end
		return a._order < b._order
	end)
end

function Notifier._pump()
	while #queue > 0 and #active < Notifier.Cap do
		local note = table.remove(queue, 1)
		ensureGui()
		table.insert(active, note)
		local ok, err = pcall(note._show, note)
		if not ok then
			-- a toast that cannot be built must not remain in its place
			table.remove(active, table.find(active, note) or #active)
			note.Closed, note.State = true, "Closed"
			warn("[Lucent] could not show a notification: " .. tostring(err))
		end
	end
end

-- Called by a closable notification: it exits the lists and the next one takes it's place.
function Notifier:_removed(note)
	local index = table.find(active, note)
	if index then
		table.remove(active, index)
	end
	index = table.find(queue, note)
	if index then
		table.remove(queue, index)
	end
	Notifier._pump()
end

-- Sends a notification: Notifier.Notify({ Title = ..., Subtitle = ... }). See Elements/Notification for the settings.
function Notifier.Notify(config)
	local note = Notification.new(Notifier, config)
	nextOrder += 1
	note._order = nextOrder
	table.insert(queue, note)
	Notifier._sortQueue()
	Notifier._pump()
	return note
end

-- Closes every notification including any ones that are waiting. instant = true removes them without the animation.
function Notifier.Clear(instant)
	for _, note in ipairs(table.clone(queue)) do
		note:_close("Cleared", false)
	end
	for _, note in ipairs(table.clone(active)) do
		note:_close("Cleared", instant ~= true)
	end
end

function Notifier.GetActive()
	return table.clone(active)
end

function Notifier.GetQueued()
	return table.clone(queue)
end

-- Errors -----------------------------------------------------------------------------------------------------------------------

local recent = {} -- [text] = time it was last reported
local burst = { start = 0, count = 0 }
local MAX_BURST = 4 -- error notifications per two seconds. A script that errors every frame must not flood the screen
local connections = {}
local reporting = false

local function firstLine(text)
	local line = tostring(text):match("^[^\r\n]*") or ""
	if #line > 300 then
		line = line:sub(1, 297) .. "..."
	end
	return line
end

local function isLucent(text)
	return text:find("Lucent/", 1, true) ~= nil or text:find("[Lucent]", 1, true) ~= nil or text:find("Lucent:", 1, true) ~= nil
end

-- title / text: what is shown. urgent: an error (red, stays until it's closed). false = a warning.
local function report(title, text, urgent, source)
	local now = os.clock()
	if recent[text] and now - recent[text] < 3 then
		return
	end
	recent[text] = now
	if now - burst.start > 2 then
		burst.start, burst.count = now, 0
	end
	burst.count += 1
	if burst.count > MAX_BURST then
		return
	end
	for key, time in pairs(recent) do
		if now - time > 30 then
			recent[key] = nil
		end
	end
	Notifier.Notify({
		Title = title,
		Subtitle = text,
		Priority = urgent and Notifier.LevelNamed("Urgent", 1) or Notifier.LevelNamed("Warning", 2),
		Persist = urgent,
		Duration = 8,
		Source = source or "Lucent",
	})
end

-- Enables/disables notifications for problems: Urgent ones for errors in the script and in Lucent, Warning ones for what Lucent warns about.
function Notifier.SetErrorReporting(enabled)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
	reporting = enabled == true
	if not reporting then
		return
	end

	table.insert(connections, Services.LogService.MessageOut:Connect(function(message, kind)
		if kind ~= Enum.MessageType.MessageError and kind ~= Enum.MessageType.MessageWarning then
			return
		end
		if not isLucent(message) then
			return
		end
		local line = firstLine(message)
		if kind == Enum.MessageType.MessageError then
			report("Lucent error", line, true)
		else
			report("Lucent warning", line, false)
		end
	end))

	-- script errors have no Script: they come from the executor
	table.insert(connections, Services.ScriptContext.Error:Connect(function(message, _trace, script)
		if script == nil then
			report("Script error", firstLine(message), true, "Script")
		end
	end))
end

-- Every warn() inside Lucent's modules ends up here: the output of some executors never reaches LogService, so the warnings cannot only be picked up from there.
function Notifier.OnWarning(...)
	if not reporting then
		return
	end
	local parts = {}
	for index = 1, select("#", ...) do
		parts[index] = tostring((select(index, ...)))
	end
	report("Lucent warning", firstLine(table.concat(parts, " ")), false)
end

-- Called by the loader when something couldn't be loaded or compiled. Always shown: without Lucent, there is no window to say so.
function Notifier.ReportLoadFailure(path, message)
	local text = firstLine(("%s: %s"):format(path, tostring(message)))
	pcall(function()
		burst.count = 0
		Notifier.Notify({
			Title = "Lucent failed to load",
			Subtitle = text,
			Priority = Notifier.LevelNamed("Urgent", 1),
			Persist = true,
			Source = "Lucent",
		})
	end)
end

-- Options -------------------------------------------------------------------------------------------------------------------------

-- The Notifications table of CreateNavigation
local CONFIG_KEYS = { Side = true, Cap = true, Priority = true, CloseMethod = true, OnError = true }

function Notifier.Configure(config)
	if config ~= nil and type(config) ~= "table" then
		warn("Lucent: CreateNavigation ignored Notifications: it must be a table, e.g. Notifications = { Side = \"TopRight\", Cap = 3 }")
		config = nil
	end
	config = config or {}
	for key in pairs(config) do
		if not CONFIG_KEYS[key] then
			warn(("Lucent: CreateNavigation ignored unknown Notifications option %q"):format(tostring(key)))
		end
	end
	local function apply(label, fn, value)
		local ok, err = pcall(fn, value)
		if not ok then
			warn(("Lucent: CreateNavigation ignored Notifications.%s: %s"):format(label, tostring(err)))
		end
	end
	if config.Priority ~= nil then
		apply("Priority", Notifier.SetPriorities, config.Priority)
	end
	if config.Side ~= nil then
		apply("Side", Notifier.SetSide, config.Side)
	end
	if config.Cap ~= nil then
		apply("Cap", Notifier.SetCap, config.Cap)
	end
	if config.CloseMethod ~= nil then
		apply("CloseMethod", Notifier.SetCloseMethod, config.CloseMethod)
	end
	Notifier.SetErrorReporting(config.OnError == true)
end

-- Removes every notification at once and the screen gui. The library calls it when it's destroyed.
function Notifier.Destroy()
	Notifier.SetErrorReporting(false)
	Notifier.Clear(true)
	if gui then
		gui:Destroy()
		gui, layout, Notifier.Holder = nil, nil, nil
	end
	Notifier.Side = Notifier.DefaultSide
	Notifier.Cap = Notifier.DefaultCap
	Notifier.CloseMethod = Notifier.DefaultCloseMethod
	setLevels(Notifier.DefaultPriorities)
end

return Notifier
