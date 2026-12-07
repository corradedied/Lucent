-- Builder: the Add methods shared by tabs/sub-tabs and dependency boxes.
-- Builder.Mixin(class, containerFn) adds all Add components of a tab to the class.
-- containerFn(self) returns the Instance the elements are parented to.
-- Every element config (and the Label and Divider table forms) may contain DependsOn = { element, condition } or a list of
-- those, which wraps the element in a DependencyBox of its own. See Elements/DependencyBox.
local import = ...
local Label = import("Elements/Label")
local Divider = import("Elements/Divider")
local Button = import("Elements/Button")
local Toggle = import("Elements/Toggle")
local Input = import("Elements/Input")
local Slider = import("Elements/Slider")
local Dropdown = import("Elements/Dropdown")
local KeyPicker = import("Elements/KeyPicker")
local Colorpicker = import("Elements/Colorpicker")
local Image = import("Elements/Image")

local Builder = {}

local function loadBox()
	return import("Elements/DependencyBox") -- later than the others: the box itself uses the Builder
end

-- Calls build(parent) with the container, or with the content of a new box when config.DependsOn is set.
local function place(self, containerFn, config, build)
	local container = containerFn(self)
	if type(config) == "table" and config.DependsOn ~= nil then
		local box = loadBox().new(container, { Dependencies = config.DependsOn, Own = true })
		local ok, result = pcall(build, box.Content)
		if not ok then
			box:Destroy()
			error(result, 0)
		end
		if type(result) == "table" then
			result.DependencyBox = box
		end
		box:_track(result)
		if self._track then
			self:_track(box) -- inside another box: it hides and shows this one too
		end
		return result
	end
	local result = build(container)
	if self._track then
		self:_track(result)
	end
	return result
end

function Builder.Mixin(class, containerFn)
	-- Label
	function class:AddLabel(text, wrap, size, visible)
		return place(self, containerFn, text, function(parent)
			return Label.new(parent, text, wrap, size, visible)
		end)
	end

	-- Divider
	function class:AddDivider(text, margin, marginTop, marginBottom)
		return place(self, containerFn, text, function(parent)
			return Divider.new(parent, text, margin, marginTop, marginBottom)
		end)
	end

	-- Button
	function class:AddButton(config)
		return place(self, containerFn, config, function(parent)
			return Button.new(parent, config)
		end)
	end

	-- Toggle
	function class:AddToggle(config)
		return place(self, containerFn, config, function(parent)
			return Toggle.new(parent, config)
		end)
	end

	-- Input
	function class:AddInput(config)
		return place(self, containerFn, config, function(parent)
			return Input.new(parent, config)
		end)
	end

	-- Slider
	function class:AddSlider(config)
		return place(self, containerFn, config, function(parent)
			return Slider.new(parent, config)
		end)
	end

	-- Dropdown
	function class:AddDropdown(config)
		return place(self, containerFn, config, function(parent)
			return Dropdown.new(parent, config)
		end)
	end

	-- Adds a KeyPicker on a label row of its own. To attach a keybind to a toggle, button or
	-- label instead, call :AddKeyPicker(config) on that element. See Elements/KeyPicker.
	function class:AddKeyPicker(config)
		config = config or {}
		return place(self, containerFn, config, function(parent)
			local name = config.Name
			if name == nil then
				name = config.Text
			end
			local label = Label.new(parent, name ~= nil and tostring(name) or "KeyPicker")
			return KeyPicker.Standalone(label, config)
		end)
	end

	-- Adds a Colorpicker on a label row of its own. To attach one to a toggle or label instead,
	-- call :AddColorpicker(config) on that element. See Elements/Colorpicker.
	function class:AddColorpicker(config)
		config = config or {}
		return place(self, containerFn, config, function(parent)
			local name = config.Name
			if name == nil then
				name = config.Text
			end
			if name == nil then
				name = config.Title
			end
			local label = Label.new(parent, name ~= nil and tostring(name) or "Colorpicker")
			return Colorpicker.Standalone(label, config)
		end)
	end

	-- Image
	function class:AddImage(config)
		return place(self, containerFn, config, function(parent)
			return Image.new(parent, config)
		end)
	end

	-- Adds a DependencyBox
	function class:AddDependencyBox(config)
		local box = loadBox().new(containerFn(self), config)
		if self._track then
			self:_track(box)
		end
		return box
	end
end

return Builder
