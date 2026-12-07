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

-- Closes whatever floating list or dialog is open (every owner has a _closeMenu method). The window calls it when the menu
-- is hidden, so nothing is left in the game.
function Overlay.Close()
	local owner = Overlay.Owner
	if owner and type(owner._closeMenu) == "function" then
		local ok, err = pcall(owner._closeMenu, owner)
		if not ok then
			warn("[Lucent] could not close an open menu: " .. tostring(err))
		end
	end
end

return Overlay
