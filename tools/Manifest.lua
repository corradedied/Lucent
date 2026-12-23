--[[
	tools/Manifest.lua - writes <checkout>/manifest.json, the list of files the installer downloads.

	You usually do not run this: init.lua runs it every time the library loads with shared.LucentDev on, and only
	rewrites the file when something changed. Commit manifest.json together with your changes. To run it by hand
	(requires listfiles, readfile, writefile):

		loadstring(readfile("lucent/tools/Manifest.lua"))("lucent")

	What goes in:
	  - every .lua file under src/
	  - every image under assets/ that a module refers to by name - the banner and background art next to them in assets/
	  	is not part of the library and is never downloaded
	  - "boot": true on the files the loading panel itself is made of (Systems/LoadingUI and everything it imports,
	    plus the images those use). They're downloaded first so the panel can appear as early as possible.

	"size" is the size in bytes and "sha256" the SHA-256 of the file (Systems/Integrity), both of the file as it is in the repository (LF line
	endings). The installer checks every download against its hash and init.lua checks the installed files before running them; the size
	is also used for the progress bar.
	The "version" comes from VERSION in src/init.lua.

	Returns the manifest text.
]]
local root, version = ...
root = tostring(root or "Lucent"):gsub("\\", "/")
root = root:gsub("/+$", "")

local function lf(text)
	return (text:gsub("\r\n", "\n"))
end

local Integrity = assert(loadstring(readfile(root .. "/src/Systems/Integrity.lua"), "=Lucent/Integrity"))()

-- Every .lua file below folder, as paths relative to the checkout ("src/Core/Window.lua").
local function walk(folder, relative, found)
	for _, entry in ipairs(listfiles(folder)) do
		local name = tostring(entry):gsub("\\", "/"):match("([^/]+)/?$")
		if isfolder(entry) then
			walk(folder .. "/" .. name, relative .. "/" .. name, found)
		elseif name:match("%.lua$") then
			table.insert(found, relative .. "/" .. name)
		end
	end
	return found
end

local initSource = readfile(root .. "/src/init.lua")
version = version or initSource:match('VERSION = "([^"]+)"')
assert(version, "tools/Manifest: no VERSION found in src/init.lua")

local modules = {} -- ["Core/Window"] = { path, size, imports }
local assetNames = {} -- every image any module refers to
local paths = walk(root .. "/src", "src", {})
table.sort(paths)

for _, path in ipairs(paths) do
	local text = readfile(root .. "/" .. path)
	local imports, images = {}, {}
	for dependency in text:gmatch('import%("([^"]+)"%)') do
		table.insert(imports, dependency)
	end
	for image in text:gmatch('"(lucent_[%w_]+%.png)"') do
		images[image] = true
		assetNames[image] = true
	end
	local normalized = lf(text)
	modules[path:match("^src/(.+)%.lua$")] = {
		path = path,
		size = #normalized,
		sha256 = Integrity.Sha256(normalized),
		imports = imports,
		images = images,
	}
end

-- The boot set: what the installer and the loading panel need before they can show anything.
local boot, bootImages = {}, {}
local function visit(name)
	local module = modules[name]
	if not module or boot[name] then
		return
	end
	boot[name] = true
	for image in pairs(module.images) do
		bootImages[image] = true
	end
	for _, dependency in ipairs(module.imports) do
		visit(dependency)
	end
end
visit("Systems/Config") -- the installer sets it before the panel exists
visit("Systems/LoadingUI")

local bootFiles, otherFiles = {}, {}
local function add(list, path, size, sha256, isBoot)
	table.insert(list, { path = path, size = size, sha256 = sha256, boot = isBoot })
end

local names = {}
for name in pairs(modules) do
	table.insert(names, name)
end
table.sort(names)
for _, name in ipairs(names) do
	local module = modules[name]
	add(boot[name] and bootFiles or otherFiles, module.path, module.size, module.sha256, boot[name] == true)
end

local images = {}
for image in pairs(assetNames) do
	table.insert(images, image)
end
table.sort(images)
for _, image in ipairs(images) do
	local path = "assets/" .. image
	if isfile(root .. "/" .. path) then
		local bytes = readfile(root .. "/" .. path)
		add(bootImages[image] and bootFiles or otherFiles, path, #bytes, Integrity.Sha256(bytes), bootImages[image] == true)
	else
		warn(("tools/Manifest: %s is used by a module but %s/%s doesn't exist"):format(image, root, path))
	end
end

local lines = { "{", ('\t"version": "%s",'):format(version), '\t"files": [' }
local all = {}
for _, file in ipairs(bootFiles) do
	table.insert(all, file)
end
for _, file in ipairs(otherFiles) do
	table.insert(all, file)
end
for index, file in ipairs(all) do
	table.insert(
		lines,
		('\t\t{ "path": "%s", "size": %d, "sha256": "%s"%s }%s'):format(
			file.path,
			file.size,
			file.sha256,
			file.boot and ', "boot": true' or "",
			index < #all and "," or ""
		)
	)
end
table.insert(lines, "\t]")
table.insert(lines, "}")
local manifest = table.concat(lines, "\n") .. "\n"

local target = root .. "/manifest.json"
local existing = isfile(target) and readfile(target) or nil
if not existing or lf(existing) ~= manifest then
	writefile(target, manifest)
end
return manifest
