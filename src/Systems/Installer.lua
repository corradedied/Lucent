-- Installer: downloads the library into the executor workspace so every later load reads local files instead of
-- fetching ~35 files over HTTP. init.lua runs it on the first load and again when Lucent's version changes.
--
--   - manifest.json (repository root) lists every file with its size and SHA-256 hash; the files marked "boot" are the ones the
--     loading UI itself needs, so they're downloaded first. A download whose hash is not the listed one is removed and
--     tried again, and is never installed (so a corrupted, cut-off or swapped file is never run)
--   - files download at the same time; the loading UI (Systems/LoadingUI) appears as soon as the boot files
--     exist locally and shows the percentage (by bytes), the estimated time left and the file being downloaded
--   - the manifest is written last: a missing or incomplete install is simply installed again
--
-- This file is fetched from GitHub on its own (its not needed once the install is done), so it only uses
-- Roblox and executor functions plus the modules that init.lua's import already has.
local import = ...

local Installer = {}

local WORKERS = 6 -- the amount of downloads that can be happening at once
local ATTEMPTS = 3 -- how many attempts Lucent tries when creating a library file

local function httpService()
	return game:GetService("HttpService")
end

-- HttpGet, with request / http_request as a backup
local function defaultFetch(url)
	local function valid(body)
		return type(body) == "string" and #body > 0 and not (body:sub(1, 15):match("^404") or body:sub(1, 15):match("^%s*<"))
	end

	local body
	pcall(function()
		body = game:HttpGet(url)
	end)
	if valid(body) then
		return body
	end

	local send = (typeof(request) == "function" and request) or (typeof(http_request) == "function" and http_request)
	if send then
		local ok, response = pcall(send, { Url = url, Method = "GET" })
		if ok and type(response) == "table" and response.StatusCode == 200 and valid(response.Body) then
			return response.Body
		end
	end
	return nil
end

local function ensureFolder(path)
	local built = ""
	for part in path:gmatch("[^/]+") do
		built = (built == "") and part or (built .. "/" .. part)
		if not isfolder(built) then
			pcall(makefolder, built)
		end
	end
end

local function writeFile(path, body)
	ensureFolder(path:match("^(.*)/[^/]*$") or "")
	local ok, err = pcall(writefile, path, body)
	if not ok then
		return false, tostring(err)
	end
	return true
end

-- A downloaded file must be what its extension is, so a half-loaded or error page never becomes "installed"
local function check(path, body)
	if path:match("%.lua$") then
		local chunk, message = loadstring(body)
		if not chunk then
			return false, "not valid Luau: " .. tostring(message)
		end
	elseif path:match("%.png$") then
		if body:sub(2, 4) ~= "PNG" then
			return false, "not a PNG image"
		end
	end
	return true
end

-- options:
--   Root      workspace folder to install into
--   RepoUrl   raw URL of the repository root, ending in "/"
--   Version   the version init.lua expects (the manifest has to match)
--   Update    true when an older install exists (changes the wording of the UI)
--   Fetch     optional function(url) -> body | nil (used by tools/PreviewLoading)
--   Delay     optional seconds added to every download, to preview the UI on a fast connection
function Installer.Run(options)
	local root, repoUrl, version = options.Root, options.RepoUrl, options.Version
	local fetch = options.Fetch or defaultFetch
	local delay = options.Delay or 0

	local function fetchWithRetries(url)
		for attempt = 1, ATTEMPTS do
			local body = fetch(url)
			if body then
				return body
			end
			if attempt < ATTEMPTS then
				task.wait(0.4 * attempt)
			end
		end
		return nil
	end

	-- 1. The manifest ----------------------------------------------------------------------------------
	local manifestBody = fetchWithRetries(repoUrl .. "manifest.json")
	if not manifestBody then
		error("Lucent: could not download manifest.json from " .. repoUrl .. " (is the executor online?)", 0)
	end
	local decoded, manifest = pcall(function()
		return httpService():JSONDecode(manifestBody)
	end)
	if not decoded or type(manifest) ~= "table" or type(manifest.files) ~= "table" then
		error("Lucent: manifest.json is not valid", 0)
	end
	if manifest.version ~= version then
		error(
			("Lucent: manifest.json is for version %s but this loader is %s. GitHub may still be updating - try again in a minute."):format(
				tostring(manifest.version),
				tostring(version)
			),
			0
		)
	end

	local queue, totalBytes, bootTotal = {}, 0, 0
	for _, entry in ipairs(manifest.files) do
		local item = {
			path = entry.path,
			size = math.max(tonumber(entry.size) or 0, 1),
			sha256 = entry.sha256,
			boot = entry.boot == true,
		}
		if type(item.sha256) ~= "string" or #item.sha256 ~= 64 then
			error(("Lucent: manifest.json has no checksum for %s"):format(tostring(entry.path)), 0)
		end
		table.insert(queue, item)
		totalBytes += item.size
		if item.boot then
			bootTotal += 1
		end
	end

	-- The checksum code comes first: everything after it is checked with it.
	local integritySource = fetchWithRetries(repoUrl .. "src/Systems/Integrity.lua")
	local integrityChunk = integritySource and loadstring(integritySource, "=Lucent/Integrity")
	if not integrityChunk then
		error("Lucent: could not download src/Systems/Integrity.lua from " .. repoUrl, 0)
	end
	local Integrity = integrityChunk()

	-- 2. Download at the same time ----------------------------------------------------------------------------
	local startedAt = os.clock()
	local nextIndex, completed, bootDone, doneBytes = 1, 0, 0, 0
	local failure = nil
	local inProgress = {} -- paths currently being downloaded, oldest first
	local lastDone = "" -- shown for the instant between two files

	local function download(item)
		local reason = "no response"
		for attempt = 1, ATTEMPTS do
			if delay > 0 then
				task.wait(delay)
			end
			local body = fetch(repoUrl .. item.path)
			if body then
				local valid, why = check(item.path, body)
				if valid and not Integrity.Matches(body, item.sha256) then
					valid, why = false, "does not match its checksum in manifest.json"
				end
				if valid then
					local written, err = writeFile(root .. "/" .. item.path, body)
					if written then
						return true
					end
					return false, "could not be saved: " .. err
				end
				reason = why
			end
			if attempt < ATTEMPTS then
				task.wait(0.4 * attempt)
			end
		end
		return false, reason
	end

	local function worker()
		while not failure do
			local item = queue[nextIndex]
			if not item then
				return
			end
			nextIndex += 1
			table.insert(inProgress, item.path)
			local ok, why = download(item)
			local at = table.find(inProgress, item.path)
			if at then
				table.remove(inProgress, at)
			end
			lastDone = item.path
			if not ok then
				failure = { path = item.path, reason = why }
				return
			end
			doneBytes += item.size
			completed += 1
			if item.boot then
				bootDone += 1
			end
		end
	end

	for _ = 1, math.min(WORKERS, #queue) do
		task.spawn(worker)
	end

	-- 3. The loading UI, once Lucent's modules are created -----------------------------------------
	local label = options.Update and ("Updating to " .. version) or "First-time setup"
	local ui, uiFailed = nil, false
	local function createUi()
		local ok, result = pcall(function()
			import("Systems/Config").Set({ Root = root, DataRoot = root, RepoUrl = repoUrl, Dev = false })
			return import("Systems/LoadingUI").new({ Status = label })
		end)
		if ok then
			ui = result
		else
			uiFailed = true
			warn("Lucent: the loading screen could not be shown (" .. tostring(result) .. "), installing without it")
		end
	end

	local lastEta, etaAt = nil, 0
	local total = #queue
	while completed < total and not failure do
		if not ui and not uiFailed and bootTotal > 0 and bootDone >= bootTotal then
			createUi()
		end

		if ui then
			ui:SetProgress(doneBytes / totalBytes)
			ui:SetStatus(("%s · %d/%d"):format(label, completed, total))
			ui:SetFile(inProgress[1] or lastDone)

			-- Estimate from the average speed so far; recalculated a few times a second and smoothed.
			local now = os.clock()
			local elapsed = now - startedAt
			if completed >= 3 and elapsed > 0.3 and now - etaAt >= 0.25 then
				local estimate = (totalBytes - doneBytes) / (doneBytes / elapsed)
				lastEta = lastEta and (lastEta * 0.6 + estimate * 0.4) or estimate
				etaAt = now
				ui:SetEta(lastEta)
			end
		end
		task.wait(0.05)
	end

	if failure then
		local message = ("%s %s"):format(failure.path, failure.reason)
		if ui then
			ui:Fail(message)
		end
		error("Lucent: " .. message, 0)
	end

	-- 4. Finish: remove files an older version left behind, then write the manifest last ----------------------
	local wanted = {}
	for _, item in ipairs(queue) do
		wanted[item.path] = true
	end
	local previous = isfile(root .. "/manifest.json") and select(2, pcall(function()
		return httpService():JSONDecode(readfile(root .. "/manifest.json"))
	end))
	if type(previous) == "table" and type(previous.files) == "table" and typeof(delfile) == "function" then
		for _, old in ipairs(previous.files) do
			if not wanted[old.path] and isfile(root .. "/" .. old.path) then
				pcall(delfile, root .. "/" .. old.path)
			end
		end
	end

	local saved, err = writeFile(root .. "/manifest.json", manifestBody)
	if not saved then
		if ui then
			ui:Fail("manifest.json " .. err)
		end
		error("Lucent: manifest.json could not be saved: " .. err, 0)
	end

	if ui then
		ui:SetProgress(1)
		ui:SetEta(nil)
		ui:Complete()
		task.wait(0.3) -- let the 100% be seen; the panel then fades out on its own
	end
end

return Installer
