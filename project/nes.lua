local M = {
	name = "Nintendo NES", raw = ".nes", normalize = true,
	extensions = {nes = true, bin = true, rom = true}
}

-- NES 2.0 uses a 12-bit bank count or an exponent and odd multiplier.
local function size(low, high, bank)
	if high == 15 then return 2 ^ (low >> 2) * (2 * (low & 3) + 1) end
	return ((high << 8) | low) * bank
end

function M.decode(bytes)
	if #bytes < 16 or #bytes > 32 * 1024 * 1024 or bytes:sub(1, 4) ~= "NES\x1a" then return end
	local prg, chr, flags, format, _, counts = bytes:byte(5, 10)
	if format & 0x0c ~= 0x08 then counts = 0 end
	local trainer = flags & 4 ~= 0 and 512 or 0
	local program = size(prg, counts & 15, 16384)
	local graphics = size(chr, counts >> 4, 8192)
	if program > 0 and #bytes >= 16 + trainer + program + graphics then return bytes end
end

function M.priority(path, ext)
	local name = path:lower()
	local score = ext == "nes" and 0 or 10
	-- Some archives also contain builds for specific flash carts and mappers.
	if name:match("%f[%w]n8%f[%W]") or name:find("vrc6", 1, true) then score = score + 3 end
	if name:find("final", 1, true) then score = score - 1 end
	return score
end

-- These releases target a PAL NES but leave the original iNES TV byte at zero.
local pal = {
	["26485"] = true, -- Quantum Disco Brothers
	["31326"] = true, -- Kojiki
	["34193"] = true, -- Mom, my ears are bleeding!
	["89070"] = true, -- Look Mum No Asic!
	["91816"] = true  -- 2A07: A Space Odyssey
}

function M.mode(file, prod_id)
	local name = file:match("[^/\\]+$"):lower()
	for _, mode in ipairs({"pal", "ntsc", "dendy"}) do
		if name:match("%f[%w]" .. mode .. "%f[%W]") then return mode end
	end
	if name:find("60hz", 1, true) then return "ntsc" end
	if name:find("50hz", 1, true) or name:find("(e)", 1, true) or pal[tostring(prod_id)] then return "pal" end
	return "auto"
end

function M.arguments(exe, file, prod_id)
	local mode = M.mode(file, prod_id)
	local args = {exe, "--portable", "--fullscreen", "yes", "--fullscreen-window", "no",
		"--txt-on-screen", "no", "--mode", mode}
	-- 2A07 relies on PAL composite chroma blending. Keep other titles unfiltered.
	if tostring(prod_id) == "91816" and mode == "pal" then
		args[#args + 1] = "--filter"
		args[#args + 1] = "palcrtlmp"
	end
	args[#args + 1] = file
	return args
end

return M
