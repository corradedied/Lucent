-- Fuzzy: the matching of the global search (Systems/Search).
--
--   local query = Fuzzy.Compile("aim bot")            -- split into tokens, nil when empty
--   local text = Fuzzy.Prepare("Silent <b>Aim</b>")    -- strips rich text, finds the words
--   local score, marks = Fuzzy.Score(query, { Name = text, Path = Fuzzy.Prepare("Combat Aimbot") })
--   Fuzzy.Highlight(text, marks, "68C4FF")             -- the name as rich text with the matches emphasised
--
-- Every token of the query must match somewhere (the name, the tab/sub-tab it's in, its keywords). A token matches as:
--   the whole text > the start of the text > the start of a word > anywhere > its letters in order ("abot" in "Aimbot")
--   > a word with a typo or a swapped pair of letters ("aimbto").
-- Higher scores are better. marks is the character positions of the name that matched, for highlighting.
local _import = ...

local Fuzzy = {}

local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }

local function explode(text)
	local chars = {}
	local ok = pcall(function()
		for _, code in utf8.codes(text) do
			chars[#chars + 1] = utf8.char(code)
		end
	end)
	if not ok then
		chars = {}
		for index = 1, #text do
			chars[index] = string.sub(text, index, index)
		end
	end
	return chars
end

local function isWordChar(char)
	return #char > 1 or string.match(char, "^%w$") ~= nil
end

-- Return plain text from a RichText string.
function Fuzzy.Strip(text)
	text = string.gsub(tostring(text or ""), "<[^>]*>", "")
	text = string.gsub(text, "&(%a+);", function(name)
		return ENTITIES[name]
	end)
	return text
end

-- Splits a text into characters, lowercase characters, word starts and words.
function Fuzzy.Prepare(text)
	text = Fuzzy.Strip(text)
	local chars = explode(text)
	local lower, starts, wordOf, words = {}, {}, {}, {}
	local current = nil
	for index, char in ipairs(chars) do
		lower[index] = string.lower(char)
		if isWordChar(char) then
			local previous = chars[index - 1]
			local newWord = current == nil
			if not newWord and previous and string.match(previous, "^%l$") and string.match(char, "^%u$") then
				newWord = true
			end
			if newWord then
				current = { First = index, Last = index }
				words[#words + 1] = current
			else
				current.Last = index
			end
			starts[index] = newWord
			wordOf[index] = #words
		else
			current = nil
			starts[index] = false
			wordOf[index] = 0
		end
	end
	return { Text = text, Chars = chars, Lower = lower, Starts = starts, WordOf = wordOf, Words = words }
end

-- Splits a query into lowercase tokens (at most 6). nil when nothing to search for.
function Fuzzy.Compile(query)
	query = string.lower(Fuzzy.Strip(query))
	local tokens = {}
	for word in string.gmatch(query, "%S+") do
		tokens[#tokens + 1] = explode(word)
		if #tokens >= 6 then
			break
		end
	end
	if #tokens == 0 then
		return nil
	end
	return { Tokens = tokens, Raw = query }
end

local function equalAt(token, lower, at)
	for index = 1, #token do
		if lower[at + index - 1] ~= token[index] then
			return false
		end
	end
	return true
end

local function span(from, to)
	local positions = {}
	for index = from, to do
		positions[#positions + 1] = index
	end
	return positions
end

-- Optimal string alignment distance (an edit is an insert, a delete, a change, or a swap of two nearby).
local function distance(a, b, from, to, limit)
	local lengthA, lengthB = #a, to - from + 1
	if math.abs(lengthA - lengthB) > limit then
		return limit + 1
	end
	local rows = {}
	for i = 0, lengthA do
		rows[i] = { [0] = i }
	end
	for j = 0, lengthB do
		rows[0][j] = j
	end
	for i = 1, lengthA do
		for j = 1, lengthB do
			local cost = a[i] == b[from + j - 1] and 0 or 1
			local best = math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + cost)
			if i > 1 and j > 1 and a[i] == b[from + j - 2] and a[i - 1] == b[from + j - 1] then
				best = math.min(best, rows[i - 2][j - 2] + 1)
			end
			rows[i][j] = best
		end
	end
	return rows[lengthA][lengthB]
end

-- One token against one text: score, positions (or nil when it doesn't match).
function Fuzzy.Token(token, prepared)
	local lower = prepared.Lower
	local length, size = #lower, #token
	if size == 0 or length == 0 or size > length + 2 then
		return nil
	end

	if size <= length then
		if size == length and equalAt(token, lower, 1) then
			return 1000, span(1, length)
		end
		if equalAt(token, lower, 1) then
			return 850 - (length - size) * 0.6, span(1, size)
		end

		-- anywhere in the text. a match on the start of a word takes priority over one in the middle of it
		local best, bestStart = nil, nil
		for start = 2, length - size + 1 do
			if lower[start] == token[1] and equalAt(token, lower, start) then
				local score = prepared.Starts[start] and (700 - (prepared.WordOf[start] - 1) * 8) or 520
				score -= start * 0.8
				if not best or score > best then
					best, bestStart = score, start
				end
			end
		end
		if best then
			return best, span(bestStart, bestStart + size - 1)
		end

		-- the letters in order, as close together as they can be: "abot" in "Aimbot"
		if size >= 2 then
			local found, index = {}, 1
			for position = 1, length do
				if lower[position] == token[index] then
					found[index] = position
					index += 1
					if index > size then
						break
					end
				end
			end
			if index > size then
				-- search backwards from the last letter: the tightest window that still contains every letter
				local tight, back, position = {}, size, found[size]
				while back >= 1 do
					if lower[position] == token[back] then
						tight[back] = position
						back -= 1
					end
					position -= 1
				end
				local width = tight[size] - tight[1] + 1
				if width <= size * 2 + 4 then
					local score = 260 - (width - size) * 6
					for k = 1, size do
						if prepared.Starts[tight[k]] then
							score += 16
						end
						if k > 1 and tight[k] == tight[k - 1] + 1 then
							score += 12
						end
					end
					if tight[1] == 1 then
						score += 24
					end
					return math.clamp(score, 60, 480), tight
				end
			end
		end
	end

	-- a typo: close to a whole word, or to the start of a longer one
	if size >= 4 then
		local allowed = size >= 7 and 2 or 1
		local best, bestWord, bestEnd = nil, nil, nil
		for number, word in ipairs(prepared.Words) do
			local wordLength = word.Last - word.First + 1
			-- the first letter is rarely the typo, which keeps short words from matching everything
			if size >= 6 or lower[word.First] == token[1] then
				local d = distance(token, lower, word.First, word.Last, allowed)
				local last = word.Last
				if wordLength > size then
					local prefix = distance(token, lower, word.First, word.First + size - 1, allowed)
					if prefix < d then
						d, last = prefix, word.First + size - 1
					end
				end
				if d <= allowed then
					local score = 330 - d * 70 - (number - 1) * 6
					if not best or score > best then
						best, bestWord, bestEnd = score, word.First, last
					end
				end
			end
		end
		if best then
			return best, span(bestWord, bestEnd)
		end
	end
	return nil
end

-- compiled: Fuzzy.Compile(...). fields: { Name = prepared, Path = prepared?, Keywords = prepared? }
-- Returns the score and the set of matching name positions, or nil when a token matches nowhere.
function Fuzzy.Score(compiled, fields)
	local name = fields.Name
	local total = 0
	local marks = {}
	for _, token in ipairs(compiled.Tokens) do
		local best, bestPositions = nil, nil
		local score, positions = Fuzzy.Token(token, name)
		if score then
			best, bestPositions = score, positions
		end
		if fields.Keywords then
			local other = Fuzzy.Token(token, fields.Keywords)
			if other and (not best or other * 0.7 > best) then
				best, bestPositions = other * 0.7, nil
			end
		end
		if fields.Path then
			local other = Fuzzy.Token(token, fields.Path)
			if other and (not best or other * 0.45 > best) then
				best, bestPositions = other * 0.45, nil
			end
		end
		if not best then
			return nil
		end
		total += best
		if bestPositions then
			for _, position in ipairs(bestPositions) do
				marks[position] = true
			end
		end
	end
	local score = total / #compiled.Tokens - #name.Lower * 0.12
	return score, marks
end

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

function Fuzzy.Escape(text)
	return (string.gsub(text, "[&<>\"']", ESCAPES))
end

-- The name as rich text: the matched characters in the given color in bold. color is a hex string.
function Fuzzy.Highlight(prepared, marks, color)
	if not marks or next(marks) == nil then
		return Fuzzy.Escape(prepared.Text)
	end
	local parts, inside = {}, false
	for index, char in ipairs(prepared.Chars) do
		local marked = marks[index] == true
		if marked and not inside then
			parts[#parts + 1] = '<font color="#' .. color .. '"><b>'
			inside = true
		elseif not marked and inside then
			parts[#parts + 1] = "</b></font>"
			inside = false
		end
		parts[#parts + 1] = Fuzzy.Escape(char)
	end
	if inside then
		parts[#parts + 1] = "</b></font>"
	end
	return table.concat(parts)
end

return Fuzzy
