-- Files: bridge between executor workspace files / URLs and Roblox content ids.
--   Files.GetAsset(path)  -> content id via getcustomasset (nil when unsupported or missing)
--   Files.Download(url, path) -> writes the file, returns its content id (yields)
--   Files.FromUrl(url)    -> content, pending (pending() downloads + caches; yields)
--   Files.Repo(name)      -> content, pending for a file in the repository's assets/ folder
local import = ...
local Config = import("Systems/Config")

local Files = {}

local function normalize(path)
	return (tostring(path):gsub("\\", "/"))
end

local function getter()
	if typeof(getcustomasset) == "function" then
		return getcustomasset
	end
	if typeof(getsynasset) == "function" then
		return getsynasset
	end
	return nil
end

function Files.IsSupported()
	return getter() ~= nil
end

function Files.Exists(path)
	if typeof(isfile) ~= "function" then
		return false
	end
	local ok, result = pcall(isfile, normalize(path))
	return ok and result == true
end

-- Turns a workspace file into something an ImageLabel can show.
function Files.GetAsset(path)
	local resolve = getter()
	path = normalize(path)
	if not resolve or not Files.Exists(path) then
		return nil
	end
	local ok, result = pcall(resolve, path)
	if ok and type(result) == "string" and result ~= "" then
		return result
	end
	return nil
end

local function ensureFolder(path)
	if typeof(makefolder) ~= "function" or typeof(isfolder) ~= "function" then
		return
	end
	local built = ""
	for part in normalize(path):gmatch("[^/]+") do
		built = (built == "") and part or (built .. "/" .. part)
		if not isfolder(built) then
			pcall(makefolder, built)
		end
	end
end

local function looksValid(body)
	if type(body) ~= "string" or #body == 0 then
		return false
	end
	-- GitHub resolves missing files with "404: Not Found"; CDNs resolve with HTML.
	local head = body:sub(1, 15)
	return not (head:match("^404") or head:match("^%s*<"))
end

-- Downloads url into the workspace at destination and returns the content id (yields).
function Files.Download(url, destination)
	if typeof(writefile) ~= "function" then
		return nil
	end

	local body
	pcall(function()
		body = game:HttpGet(url)
	end)

	if not looksValid(body) then
		body = nil
		local send = (typeof(request) == "function" and request)
			or (typeof(http_request) == "function" and http_request)
		if send then
			local ok, response = pcall(send, { Url = url, Method = "GET" })
			if ok and type(response) == "table" and response.StatusCode == 200 and looksValid(response.Body) then
				body = response.Body
			end
		end
	end

	if not body then
		return nil
	end

	destination = normalize(destination)
	ensureFolder(destination:match("^(.*)/[^/]*$") or "")
	if not pcall(writefile, destination, body) then
		return nil
	end
	return Files.GetAsset(destination)
end

local function hash(text)
	local value = 5381
	for index = 1, #text do
		value = (value * 33 + text:byte(index)) % 4294967296
	end
	return string.format("%08x", value)
end

local function cachePathFor(url)
	local bare = url:gsub("[?#].*$", "")
	local extension = bare:match("%.(%w+)$")
	if not extension or #extension > 4 then
		extension = "png"
	end
	return Config.CacheFolder() .. "/" .. hash(url) .. "." .. extension:lower()
end

function Files.FromUrl(url)
	if not Files.IsSupported() or typeof(writefile) ~= "function" then
		return nil, nil
	end
	local path = cachePathFor(url)
	local content = Files.GetAsset(path)
	if content then
		return content, nil
	end
	return nil, function()
		return Files.Download(url, path)
	end
end

function Files.Repo(name)
	if not Files.IsSupported() then
		return nil, nil
	end

	local root = Config.AssetsPath()
	if root then
		local content = Files.GetAsset(root .. "/" .. name)
		if content then
			return content, nil
		end
	end

	local cached = Config.CacheFolder() .. "/" .. name
	local content = Files.GetAsset(cached)
	if content then
		return content, nil
	end

	return nil, function()
		return Files.Download(Config.AssetsUrl() .. name, cached)
	end
end

return Files
