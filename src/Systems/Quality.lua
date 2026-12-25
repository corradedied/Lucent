-- Quality: one toggle for how much work the effects may cost.
--
--   Quality.Set("Low")        "High" (default) or "Low"; any capitalization
--   Quality.Get()             -> "High" | "Low"
--   Quality.IsLow()           -> boolean
--   Quality.Changed:Connect(function(level) end)
--
-- "Low" disables what costs the most frame time and keeps everything that you use:
--   the real-time background blur, the glass layers (sheen, tint, specular and rim) of the panels and
--   the rows, the shadows, the particles, the hover and click animations of the glass, and the extra layers and the spinning search effect.
-- Everything works the same in both - "Low" just looks flatter.
local import = ...
local Signal = import("Systems/Signal")

local Quality = {}

Quality.Levels = { "High", "Low" }
Quality.Default = "High"
Quality.Changed = Signal.new()

local current = Quality.Default

-- "low" / "LOW" / "Low" -> "Low"- nil for anything that isn't a level.
local function normalize(level)
	if type(level) ~= "string" then
		return nil
	end
	local lowered = string.lower(level)
	for _, name in ipairs(Quality.Levels) do
		if string.lower(name) == lowered then
			return name
		end
	end
	return nil
end

function Quality.Get()
	return current
end

function Quality.IsLow()
	return current == "Low"
end

function Quality.Set(level)
	local name = normalize(level)
	if not name then
		error(('Lucent: unknown quality %s (use "High" or "Low")'):format(typeof(level) == "string" and ("%q"):format(level) or typeof(level)), 0)
	end
	if name == current then
		return
	end
	current = name
	Quality.Changed:Fire(name)
end

Quality.Normalize = normalize

return Quality
