-- Overlay: remembers which floating list (a dropdown's) is open, so elements underneath ignore clicks meanwhile.
--
--   Overlay.Set(owner) / Overlay.Clear(owner)   -- called by the list that opens / closes
--   Overlay.IsOpen()                            -- true while any list is open
--   Overlay.Owner                               -- the list that is open, or nil
local _import = ...

local Overlay = { Owner = nil }

function Overlay.Set(owner)
	Overlay.Owner = owner
end

function Overlay.Clear(owner)
	if Overlay.Owner == owner then
		Overlay.Owner = nil
	end
end

function Overlay.IsOpen()
	return Overlay.Owner ~= nil
end

return Overlay
