-- Textures: static images from assets/ that decorate the UI (soft shadows and glows).
-- lucent_glow.png is a white, blurred rounded rectangle meant to be 9-sliced and tinted with ImageColor3:
-- black for drop shadows, the accent color for glows.
local import = ...
local Bundled = import("Assets/Bundled")

local Textures = {}

Textures.GlowSlice = Rect.new(56, 56, 72, 72)
Textures.Core = 32 -- pixels of blur falloff around the solid core, at SliceScale 1

-- Sets label.Image to the bundled assets/<name> as soon as its available. Returns true when it was set right away.
-- onFail (optional) runs when the image cannot be used: the executor has no getcustomasset or the download failed.
function Textures.Apply(label, name, onFail)
	local content, pending = Bundled.Get(name)
	if content then
		label.Image = content
		return true
	end
	if pending then
		task.spawn(function()
			local downloaded = pending()
			if downloaded then
				pcall(function()
					label.Image = downloaded
				end)
			elseif onFail then
				onFail()
			end
		end)
	elseif onFail then
		onFail()
	end
	return false
end

-- A hidden (fully transparent) glow image. The solid core sits Textures.Core * scale pixels inside
-- the image edge, so size it 2 * Core * scale larger than the object it surrounds.
function Textures.NewGlow(parent, scale)
	local image = Instance.new("ImageLabel")
	image.Name = "Glow"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.ImageTransparency = 1
	image.ScaleType = Enum.ScaleType.Slice
	image.SliceCenter = Textures.GlowSlice
	image.SliceScale = scale
	image.Active = false
	Textures.Apply(image, "lucent_glow.png")
	image.Parent = parent
	return image
end

return Textures
