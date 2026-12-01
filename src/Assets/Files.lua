-- Files: the executor workspace as the library sees it - reading, writing and downloading files, and
-- turning them into content ids that an ImageLabel can show.
--   Files.Exists / Read / Write / Delete(path)
--   Files.GetAsset(path)       -> content/source id via getcustomasset (nil when unsupported or the file is missing)
--   Files.Fetch(url)           -> the response body, or nil (yields)
--   Files.Download(url, path)  -> downloads into the workspace, returns the content id (yields)
--   Files.FromUrl(url)         -> content, pending: the icon cache (pending() downloads + caches; yields)
-- The library's own images are not handled here: see Assets/Bundled.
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

function Files.Read(path)
	if typeof(readfile) ~= "function" then
		return nil
	end
	local ok, result = pcall(readfile, normalize(path))
	return ok and result or nil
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

-- Writes body to path, creating the folders in between. Returns whether it worked.
function Files.Write(path, body)
	if typeof(writefile) ~= "function" then
		return false
	end
	path = normalize(path)
	ensureFolder(path:match("^(.*)/[^/]*$") or "")
	return pcall(writefile, path, body)
end

function Files.Delete(path)
	if typeof(delfile) == "function" and Files.Exists(path) then
		pcall(delfile, normalize(path))
	end
end

-- getcustomasset registers the file with the engine on every call, so the answer is saved.
local contentIds = {}

-- Turns a workspace file into something an ImageLabel can show.
function Files.GetAsset(path)
	local resolve = getter()
	path = normalize(path)
	if not resolve or not Files.Exists(path) then
		return nil
	end
	if contentIds[path] then
		return contentIds[path]
	end
	local ok, result = pcall(resolve, path)
	if ok and type(result) == "string" and result ~= "" then
		contentIds[path] = result
		return result
	end
	return nil
end

local function looksValid(body)
	if type(body) ~= "string" or #body == 0 then
		return false
	end
	-- GitHub resolves missing files with "404: Not Found"; CDNs resolve with HTML.
	local head = body:sub(1, 15)
	return not (head:match("^404") or head:match("^%s*<"))
end

-- HttpGet first; request / http_request as a backup when that fails or returns an error page.
function Files.Fetch(url)
	local body
	pcall(function()
		body = game:HttpGet(url)
	end)
	if looksValid(body) then
		return body
	end

	local send = (typeof(request) == "function" and request) or (typeof(http_request) == "function" and http_request)
	if send then
		local ok, response = pcall(send, { Url = url, Method = "GET" })
		if ok and type(response) == "table" and response.StatusCode == 200 and looksValid(response.Body) then
			return response.Body
		end
	end
	return nil
end

-- Downloads url into the workspace at destination and returns the content id (yields).
function Files.Download(url, destination)
	local body = Files.Fetch(url)
	if not body or not Files.Write(destination, body) then
		return nil
	end
	contentIds[normalize(destination)] = nil -- the file just changed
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

-- The icon cache for https:// icons: downloaded once into Config.CacheFolder(), then loaded locally.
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

return Files
