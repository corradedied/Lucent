--[[
	Lucent quality benchmark

	Measures what Lucent:SetQuality("Low") saves on THIS computer: it builds one window with a few hundred elements, toggles
	between High and Low several times and prints the averages.

	Optional settings, before the call:
		shared.LucentBench = { Rounds = 6, Seconds = 3.5, Elements = 100 }
	Elements = how many of each kind (toggle, slider, button, input) are added, so 100 builds 400 elements.

	Read the results like this:
	- Frame time / FPS only change when the frame is waiting for the GPU. A fast computer that is limited by something else
	  (the CPU, a frame limiter) shows no difference, however many layers were removed.
	- GPU ms (Stats.PerformanceStats.GPU) is the number that changes first, and the one that matters on a low-end device.
	- Visible objects is not a measurement, it's a count: how many GuiObjects are drawn in each mode.
]]

local DEV = shared.LucentDev -- keep what was set (a folder name, true, or nil = download)
local settings = type(shared.LucentBench) == "table" and shared.LucentBench or {}
local ROUNDS = settings.Rounds or 6
local SECONDS = settings.Seconds or 3.5
local ELEMENTS = settings.Elements or 100

local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local loader = assert(
	loadstring(
		(DEV and readfile((type(DEV) == "string" and DEV or "lucent") .. "/src/init.lua"))
			or game:HttpGet("https://raw.githubusercontent.com/corradedied/Lucent/main/src/init.lua"),
		"=Lucent"
	)
)
local Lucent = loader()

local window = Lucent:CreateNavigation({ Title = "Quality benchmark", Subtitle = "do not touch", Quality = "High", Search = false })
local tab = window:CreateTab({ Name = "Benchmark", Open = true })
for i = 1, ELEMENTS do
	tab:AddToggle({ Name = "Toggle " .. i })
	tab:AddSlider({ Name = "Slider " .. i, Min = 0, Max = 10, Default = 3 })
	tab:AddButton({ Text = "Button " .. i, Callback = function() end })
	tab:AddInput({ Name = "Input " .. i })
end
task.wait(1.5)

local function visibleObjects()
	local count = 0
	for _, object in ipairs(window.Gui:GetDescendants()) do
		if object:IsA("GuiObject") and object.Visible then
			count += 1
		end
	end
	return count
end

-- Average frame time, GPU and CPU time (ms) over a number of seconds.
local function measure(seconds)
	local total, frames, gpu, cpu, reads = 0, 0, 0, 0, 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		total += dt
		frames += 1
	end)
	local started = os.clock()
	while os.clock() - started < seconds do
		task.wait(0.25)
		local okGpu, gpuValue = pcall(function() return Stats.PerformanceStats.GPU:GetValue() end)
		local okCpu, cpuValue = pcall(function() return Stats.PerformanceStats.CPU:GetValue() end)
		if okGpu and okCpu then
			gpu += gpuValue
			cpu += cpuValue
			reads += 1
		end
	end
	connection:Disconnect()
	return {
		fps = frames / total,
		frameMs = total / frames * 1000,
		gpuMs = reads > 0 and gpu / reads or 0,
		cpuMs = reads > 0 and cpu / reads or 0,
	}
end

local runs = { High = {}, Low = {} }
local objects = {}
for round = 1, ROUNDS do
	for _, quality in ipairs(round % 2 == 1 and { "High", "Low" } or { "Low", "High" }) do
		Lucent:SetQuality(quality)
		task.wait(1.2) -- let the fades finish
		objects[quality] = visibleObjects()
		table.insert(runs[quality], measure(SECONDS))
	end
end

local function average(list, key)
	local sum = 0
	for _, run in ipairs(list) do
		sum += run[key]
	end
	return sum / #list
end

local function percent(high, low)
	if high == 0 then
		return "-"
	end
	return ("%+.1f%%"):format((low - high) / high * 100)
end

local rows = {
	{ "FPS", "fps", "%.1f" },
	{ "Frame time (ms)", "frameMs", "%.2f" },
	{ "GPU time (ms)", "gpuMs", "%.2f" },
	{ "CPU time (ms)", "cpuMs", "%.2f" },
}
print(("Lucent quality benchmark: %d elements, %d rounds of %.1fs, %s"):format(ELEMENTS * 4, ROUNDS, SECONDS, tostring(workspace.CurrentCamera.ViewportSize)))
print(("%-18s %10s %10s %9s"):format("", "High", "Low", "Change"))
for _, row in ipairs(rows) do
	local high, low = average(runs.High, row[2]), average(runs.Low, row[2])
	print(("%-18s %10s %10s %9s"):format(row[1], row[3]:format(high), row[3]:format(low), percent(high, low)))
end
print(("%-18s %10d %10d %9s"):format("Visible objects", objects.High, objects.Low, percent(objects.High, objects.Low)))

Lucent:Destroy()
