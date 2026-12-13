-- Icons: resolves developer-supplied icons into something renderable and verifies that it loads.
--
-- An icon can be:
--   number / numeric string -> rbxassetid://<id>
--   "rbxassetid://", "rbxasset://", "rbxthumb://", roblox.com/asset URLs -> used as-is
-- (this includes whatever getcustomasset() returned)
--   "folder/file.png" -> workspace file, converted with getcustomasset
--   "home", "moon", "chevron-right", "lucide:settings" -> a Lucide icon, through Molto (see Assets/Lucide)
--   "lucent:x", "lucent:check", ... -> the icons of Lucent's own interface (Icons.Builtin), hosted as asset ids
--   "https://.../icon.png" -> downloaded once into the cache folder, then getcustomasset
--   a name added with Icons.Register -> whatever it was registered as
--   { Image = <any of the above>, RectOffset = Vector2, RectSize = Vector2, Tint = boolean }
--                                       (sprite sheets, per-icon tint override)
--   nil / unusable -> lettered badge
-- A name that is registered (Icons.Register) or a file in the workspace takes priority over a Lucide icon of the same name.
--
-- Images that fail to load (wrong id, Decal id, missing file...) swap to the lettered badge
-- instead of leaving an empty slot.
local import = ...
local Theme = import("Systems/Theme")
local Animation = import("Systems/Animation")
local Services = import("Systems/Services")
local Files = import("Assets/Files")
local Bundled = import("Assets/Bundled")
local Lucide = import("Assets/Lucide")

local Icons = {}

Icons.Lucide = Lucide -- Icons.Lucide.Fetch(name), .List(), .IsLoaded(), ... (Assets/Lucide)
Icons.Logo = "lucent:logo" -- the built-in Lucent mark (assets/lucent_logo.png)

-- The icons Lucent uses on its own interface, as "lucent:<name>". They are Lucide images that live on Roblox, so they need no
-- download, no Molto and no getcustomasset: the close button, the check marks and the gear are there on any executor, offline too.
-- ("lucent:x" etc. also work as an Icon source of your own.)
Icons.Builtin = {
	["x"] = "rbxassetid://10747384394",
	["check"] = "rbxassetid://10709790644",
	["chevron-right"] = "rbxassetid://10709791437",
	["settings"] = "rbxassetid://10734950309",
	["square-plus"] = "rbxassetid://10734924219",
	["search"] = "rbxassetid://10734943674",
}

-- Fetches Lucide icons (by name) in the background, so they show up right away when they are used later.
function Icons.Prefetch(names)
	if names then
		Lucide.Prefetch(names)
	end
end

local registry = {}

-- Names the resolver reads before it looks at the registry, so a registration under one of them can never be used.
local function unusableName(name)
	local lower = name:lower()
	if name:match("^%s*%d+%s*$") then
		return "a name made only of digits is always read as an asset id"
	elseif lower:match("^%s*lucent:") then
		return '"lucent:" names belong to Lucent\'s own icons (Icons.Builtin)'
	elseif lower:match("^%s*[%a]+://") or lower:match("^%s*https?:") then
		return "a name that looks like a link or an asset path is used as that link or path"
	end
	return nil
end

-- A registry key is the name without spaces, in lower case.
local function keyOf(name: string): string
	local trimmed = string.gsub(name, "^%s*(.-)%s*$", "%1")
	return string.lower(trimmed)
end

-- name: the text an icon source can use. source: anything an Icon option takes (an asset id, a link, a file, a Lucide name, etc.)
-- A name that can never be reached (see unusableName) is not registered.
function Icons.Register(name, source)
	assert(type(name) == "string" and name:match("%S"), "Lucent: Icons.Register expects a name (a non-empty string) as its first argument")
	local kind = type(source)
	assert(
		kind == "string" or kind == "number" or kind == "table",
		"Lucent: Icons.Register expects an icon source (an asset id, a link, a file, a Lucide name or a { Image = ... } table) as its second argument"
	)
	local problem = unusableName(name)
	if problem then
		warn(("Lucent: Icons.Register ignored %q: %s."):format(name, problem))
		return false
	end
	registry[keyOf(name)] = source
	return true
end

function Icons.Unregister(name)
	if type(name) == "string" then
		registry[keyOf(name)] = nil
	end
end

function Icons.Has(name)
	return type(name) == "string" and registry[keyOf(name)] ~= nil
end

local PREFIXES = { "rbxassetid://", "rbxasset://", "rbxthumb://", "rbxgameasset://" }

local function hasPrefix(text)
	for _, prefix in ipairs(PREFIXES) do
		if text:sub(1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Returns a spec { Image, Pending, Quiet, RectOffset, RectSize, Tint } or nil.
-- Pending is a yielding function that produces Image (downloads) and optionally a table with more of the spec (RectOffset, RectSize);
-- callers run it in a thread. Quiet: show nothing while waiting for it instead of the badge.
function Icons.Resolve(icon, depth)
	depth = depth or 0
	if depth > 4 then
		return nil
	end

	local kind = typeof(icon)

	if kind == "number" then
		if icon <= 0 then
			return nil
		end
		return { Image = "rbxassetid://" .. math.floor(icon) }
	end

	if kind == "table" then
		local spec = Icons.Resolve(icon.Image or icon.Id or icon.Asset or icon.Source or icon[1], depth + 1)
		if not spec then
			return nil
		end
		spec = table.clone(spec)
		if icon.RectOffset ~= nil then
			spec.RectOffset = icon.RectOffset
		end
		if icon.RectSize ~= nil then
			spec.RectSize = icon.RectSize
		end
		if icon.Tint ~= nil then
			spec.Tint = icon.Tint
		end
		return spec
	end

	if kind ~= "string" then
		return nil
	end

	local text = icon:match("^%s*(.-)%s*$")
	if text == "" then
		return nil
	end

	if text:match("^%d+$") then
		if tonumber(text) <= 0 then
			return nil
		end
		return { Image = "rbxassetid://" .. text }
	end

	local lower = text:lower()

	if lower == Icons.Logo then
		local content, pending = Bundled.Get("lucent_logo.png")
		if content or pending then
			return { Image = content, Pending = pending, Tint = false }
		end
		return nil
	end

	local builtin = lower:match("^lucent:(.+)$")
	if builtin then
		local id = Icons.Builtin[builtin]
		return id and { Image = id } or nil
	end

	if hasPrefix(lower) then
		return { Image = text }
	end

	if lower:match("^https?://") then
		if lower:match("roblox%.com/asset") then
			return { Image = text }
		end
		local content, pending = Files.FromUrl(text)
		if content or pending then
			return { Image = content, Pending = pending }
		end
		return nil
	end

	local registered = registry[lower]
	if registered ~= nil then
		return Icons.Resolve(registered, depth + 1)
	end

	local content = Files.GetAsset(text)
	if content then
		return { Image = content }
	end

	local name = Lucide.Normalize(text)
	if name then
		local spec = Lucide.Get(name)
		if spec then
			return table.clone(spec)
		end
		if not Lucide.IsMissing(name) and not Lucide.HasFailed() then
			return {
				Quiet = true,
				Pending = function()
					local fetched = Lucide.Fetch(name)
					if fetched then
						return fetched.Image, fetched
					end
					return nil
				end,
			}
		end
	end

	return nil
end

-- Waits for the image to fetch. Returns false when the engine reports a failure.
local function verify(label)
	local status
	pcall(function()
		Services.ContentProvider:PreloadAsync({ label }, function(_, fetchStatus)
			status = fetchStatus
		end)
	end)
	return status ~= Enum.AssetFetchStatus.Failure and status ~= Enum.AssetFetchStatus.TimedOut
end

local Icon = {}
Icon.__index = Icon

-- properties: Icon, Name (fallback letter), Size, Color, Position, AnchorPoint,
--             Tint (default true), Fallback ("letter" | "dot" | "none")
function Icons.new(parent, properties)
	local self = setmetatable({}, Icon)
	self._size = properties.Size or Theme.Layout.IconSize
	self._color = properties.Color or Theme.Get("Text")
	self._tintDefault = properties.Tint ~= false
	self._fallbackStyle = properties.Fallback or "letter"
	self._name = properties.Name
	self._token = 0
	self._tinted = true
	self._transparency = 0

	local root = Instance.new("Frame")
	root.Name = "Icon"
	root.Size = UDim2.fromOffset(self._size, self._size)
	root.AnchorPoint = properties.AnchorPoint or Vector2.zero
	root.Position = properties.Position or UDim2.fromOffset(0, 0)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = parent

	self.Root = root
	self:Set(properties.Icon, properties.Name)
	return self
end

function Icon:_drop()
	if self._content then
		self._content:Destroy()
	end
	self._content, self._image, self._letter, self._outline, self._dot = nil, nil, nil, nil, nil
end

function Icon:_showFallback()
	self:_drop()

	local badge = Instance.new("Frame")
	badge.Name = "Fallback"
	badge.Size = UDim2.fromScale(1, 1)
	badge.BackgroundTransparency = 1
	badge.BorderSizePixel = 0
	badge.Parent = self.Root
	self._content = badge

	if self._fallbackStyle == "dot" then
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromOffset(10, 10)
		dot.BackgroundColor3 = self._color
		dot.BackgroundTransparency = self._transparency
		dot.BorderSizePixel = 0
		dot.Parent = badge

		local dotCorner = Instance.new("UICorner")
		dotCorner.CornerRadius = UDim.new(1, 0)
		dotCorner.Parent = dot

		self._dot = dot
		return
	end

	if self._fallbackStyle == "none" then
		return
	end

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = badge

	local outline = Instance.new("UIStroke")
	outline.Thickness = 1.5
	outline.Color = self._color
	outline.Transparency = self._transparency
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = badge

	local letter = Instance.new("TextLabel")
	letter.Size = UDim2.fromScale(1, 1)
	letter.BackgroundTransparency = 1
	letter.FontFace = Theme.Get("FontBold")
	letter.Text = string.upper(string.sub(tostring(self._name or "?"), 1, 1))
	letter.TextSize = math.floor(self._size * 0.62)
	letter.TextColor3 = self._color
	letter.TextTransparency = self._transparency
	letter.Parent = badge

	self._letter, self._outline = letter, outline
end

function Icon:_showImage(spec, token)
	-- The previous content keeps showing until the new image has loaded, then they cross-fade.
	local previous = self._content
	self._content, self._image, self._letter, self._outline, self._dot = nil, nil, nil, nil, nil

	local label = Instance.new("ImageLabel")
	label.Name = "Image"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Image = spec.Image
	label.ImageTransparency = 1
	label.ScaleType = Enum.ScaleType.Fit
	label.ImageColor3 = self._tinted and self._color or Color3.new(1, 1, 1)
	if spec.RectOffset then
		label.ImageRectOffset = spec.RectOffset
	end
	if spec.RectSize then
		label.ImageRectSize = spec.RectSize
	end
	label.Parent = self.Root

	self._content, self._image = label, label

	task.spawn(function()
		local loaded = verify(label)
		if token ~= self._token then
			if previous then
				previous:Destroy()
			end
			return
		end
		if not loaded then
			if previous then
				previous:Destroy()
			end
			self:_showFallback()
			return
		end

		Animation.To(label, "Smooth", { ImageTransparency = self._transparency })
		if previous then
			if previous:IsA("ImageLabel") then
				Animation.To(previous, "Smooth", { ImageTransparency = 1 }).Completed:Once(function()
					previous:Destroy()
				end)
			else
				previous:Destroy()
			end
		end
	end)
end

-- icon: any source listed at the top of this file. name: fallback letter. tint: optional
-- override of the default (true tints the image with the current icon color).
function Icon:Set(icon, name, tint)
	if name ~= nil then
		self._name = name
	end
	if tint ~= nil then
		self._tintDefault = tint
	end

	self._token += 1
	local token = self._token

	local spec = Icons.Resolve(icon)
	if not spec then
		self._tinted = true
		self:_showFallback()
		return
	end

	if spec.Tint ~= nil then
		self._tinted = spec.Tint
	else
		self._tinted = self._tintDefault
	end

	if spec.Image then
		self:_showImage(spec, token)
		return
	end

	-- Needs a download first: show the badge now (a Quiet one waits without), swap when the file arrives.
	if not spec.Quiet then
		self:_showFallback()
	end -- a Quiet one leaves what is there until the icon arrives
	if spec.Pending then
		task.spawn(function()
			local content, extra = spec.Pending()
			if token ~= self._token then
				return
			end
			if content then
				local resolved = table.clone(spec)
				resolved.Image, resolved.Pending = content, nil
				if type(extra) == "table" then
					resolved.RectOffset = extra.RectOffset or resolved.RectOffset
					resolved.RectSize = extra.RectSize or resolved.RectSize
				end
				self:_showImage(resolved, token)
			elseif spec.Quiet then
				self:_showFallback() -- it could not be used: the badge after all
			end
		end)
	end
end

function Icon:SetColor(color, preset)
	self._color = color
	local info = preset or "Fast"
	if self._image then
		if self._tinted then
			Animation.To(self._image, info, { ImageColor3 = color })
		end
	elseif self._letter then
		Animation.To(self._letter, info, { TextColor3 = color })
		Animation.To(self._outline, info, { Color = color })
	elseif self._dot then
		Animation.To(self._dot, info, { BackgroundColor3 = color })
	end
end

-- Transparency applies to the image and to the fallbacks such as the letter badge and the dot, and to the ones that appear later.
function Icon:SetTransparency(value, preset)
	self._transparency = math.clamp(tonumber(value) or 0, 0, 1)
	local goal = self._transparency
	local function apply(object, property)
		if not object then
			return
		end
		if preset == "Instant" then
			Animation.Snap(object, { [property] = goal })
		else
			Animation.To(object, preset or "Fast", { [property] = goal })
		end
	end
	apply(self._image, "ImageTransparency")
	apply(self._letter, "TextTransparency")
	apply(self._outline, "Transparency")
	apply(self._dot, "BackgroundTransparency")
end

-- Changes the fallback letter's source name (doesn't reload the image).
function Icon:SetName(name)
	self._name = name
	if self._letter then
		self._letter.Text = string.upper(string.sub(tostring(name or "?"), 1, 1))
	end
end

-- Animates the icon between tinted, taking the icon color and untinted, taking its own colors.
function Icon:SetTint(tint)
	self._tintDefault = tint and true or false
	self._tinted = self._tintDefault
	if self._image then
		Animation.To(self._image, "Smooth", {
			ImageColor3 = self._tinted and self._color or Color3.new(1, 1, 1),
		})
	end
end

function Icon:SetSize(size, animate)
	self._size = size
	local goal = UDim2.fromOffset(size, size)
	if animate == false then
		self.Root.Size = goal
	else
		Animation.To(self.Root, "Glide", { Size = goal })
	end
	if self._letter then
		self._letter.TextSize = math.floor(size * 0.62)
	end
end

-- True while the badge is shown (no icon given, still downloading, or the image failed).
function Icon:IsFallback()
	return self._image == nil
end

function Icon:Destroy()
	self._token += 1
	self.Root:Destroy()
end

return Icons
