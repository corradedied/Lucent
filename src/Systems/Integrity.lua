-- Integrity: SHA-256, to check that a file or a download is exactly the one Lucent expects before any of it is run.
--
--   Integrity.Sha256(text)         -> the hash as 64 lowercase hex characters
--   Integrity.Matches(text, hash)  -> whether text hashes to hash (case-insensitive; a malformed hash never matches)
--   Integrity.IsFast()             -> true when powered by crypt.hash  (about 100 times faster than the Luau fallback)
--
-- Hash the bytes that are going to run. crypt.hash is used when it's available and passes the test; otherwise a plain Luau SHA-256
-- (bit32, string.unpack) does it, so the result never depends on what the executor has available.
local _import = ...

local Integrity = {}

local band, bxor, bnot, rshift, rrotate = bit32.band, bit32.bxor, bit32.bnot, bit32.rshift, bit32.rrotate
local unpack, pack, rep, format = string.unpack, string.pack, string.rep, string.format

local K = {
	0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
	0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
	0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
	0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
	0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
	0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
	0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
	0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local BLOCK = ">" .. rep("I4", 16)

local function luau(text)
	local length = #text
	-- padding: 0x80, zeros up to 56 mod 64, then the length in bits as 64 bits
	local padding = rep("\0", (55 - length) % 64)
	local tail = "\128" .. padding .. pack(">I8", length * 8)
	local h0, h1, h2, h3, h4, h5, h6, h7 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19

	local w = table.create(64, 0)
	local function block(data, position)
		w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], w[12], w[13], w[14], w[15], w[16] = unpack(BLOCK, data, position)
		for i = 17, 64 do
			local a, b = w[i - 15], w[i - 2]
			local s0 = bxor(rrotate(a, 7), rrotate(a, 18), rshift(a, 3))
			local s1 = bxor(rrotate(b, 17), rrotate(b, 19), rshift(b, 10))
			w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % 4294967296
		end
		local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
		for i = 1, 64 do
			local s1 = bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
			local ch = bxor(band(e, f), band(bnot(e), g))
			local temp1 = (h + s1 + ch + K[i] + w[i]) % 4294967296
			local s0 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
			local maj = bxor(band(a, b), band(a, c), band(b, c))
			local temp2 = (s0 + maj) % 4294967296
			h, g, f, e, d, c, b, a = g, f, e, (d + temp1) % 4294967296, c, b, a, (temp1 + temp2) % 4294967296
		end
		h0, h1, h2, h3 = (h0 + a) % 4294967296, (h1 + b) % 4294967296, (h2 + c) % 4294967296, (h3 + d) % 4294967296
		h4, h5, h6, h7 = (h4 + e) % 4294967296, (h5 + f) % 4294967296, (h6 + g) % 4294967296, (h7 + h) % 4294967296
	end

	local whole = length - length % 64
	for position = 1, whole, 64 do
		block(text, position)
	end
	local rest = text:sub(whole + 1) .. tail
	for position = 1, #rest, 64 do
		block(rest, position)
	end
	return format("%08x%08x%08x%08x%08x%08x%08x%08x", h0, h1, h2, h3, h4, h5, h6, h7)
end

local ABC = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
local native = nil -- the executor's hash function once it passed the test value, false when it has none or failed
local function nativeHash()
	if native == nil then
		native = false
		local ok, hash = pcall(function()
			return typeof(crypt) == "table" and typeof(crypt.hash) == "function" and crypt.hash or nil
		end)
		if ok and hash then
			local tested, value = pcall(hash, "abc", "sha256")
			if tested and type(value) == "string" and value:lower() == ABC then
				native = hash
			end
		end
	end
	return native
end

Integrity.Sha256Luau = luau -- the fallback on its own (the tests compare it with the executor's)

function Integrity.IsFast()
	return nativeHash() ~= false
end

function Integrity.Sha256(text)
	assert(type(text) == "string", "Lucent: Integrity.Sha256 expects a string")
	local hash = nativeHash()
	if hash then
		local ok, value = pcall(hash, text, "sha256")
		if ok and type(value) == "string" and #value == 64 then
			return value:lower()
		end
	end
	return luau(text)
end

function Integrity.Matches(text, hash)
	if type(text) ~= "string" or type(hash) ~= "string" or #hash ~= 64 then
		return false
	end
	return Integrity.Sha256(text) == hash:lower()
end

return Integrity
