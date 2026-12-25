-- Effects: one entry point for the native Roblox effects Lucent uses. Elements go through these instead of creating UIBlur,
-- UIShadow or ParticleEmitter2D themselves, so limits, themes, fading, and Low quality are handled in one place.
--
--   Effects.Blur        Attach, new
--   Effects.Particles   Ambient
--   Effects.Depth       Apply
--   Effects.Supported() -> { Blur = boolean, Particles = boolean, Depth = boolean }
local import = ...

local Effects = {
	Blur = import("Systems/Effects/Blur"),
	Particles = import("Systems/Effects/Particles"),
	Depth = import("Systems/Effects/Depth"),
}

-- Which classes this client can create. Blur being true doesn't mean it's drawn yet, see Effects/Blur.
function Effects.Supported()
	return {
		Blur = Effects.Blur.Supported,
		Particles = Effects.Particles.Supported,
		Depth = Effects.Depth.Supported,
	}
end

return Effects
