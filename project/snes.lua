local M = {
	name = "Super Nintendo", raw = ".sfc", normalize = true,
	extensions = {sfc = true, smc = true, fig = true, swc = true, dem = true, bin = true, rom = true}
}

-- Homebrew often has a blank title or an invalid checksum. Check for an
-- executable reset vector in a LoROM, HiROM or extended mapping instead.
local function valid(bytes, prefix, generic)
	for _, bank in ipairs({0, 0x8000, 0x400000, 0x408000}) do
		local base = prefix + bank
		if #bytes >= base + 0x8000 then
			local reset = string.unpack("<I2", bytes, base + 0x7ffd)
			if reset >= 0x8000 and reset < 0xffff then
				local op = bytes:byte(base + reset - 0x8000 + 1)
				local mode = bytes:byte(base + 0x7fd6) & 0xef
				local snes_map = mode == 0x20 or mode == 0x21 or mode == 0x22
					or mode == 0x23 or mode == 0x25
				if op ~= 0 and op ~= 0xff and (not generic or snes_map) then return true end
			end
		end
	end
end

function M.decode(bytes, ext)
	if #bytes < 0x8000 or #bytes > 16 * 1024 * 1024 + 512 then return end
	local generic = ext == "bin" or ext == "rom"
	-- Older copiers also wrote images in 8 KiB units, e.g. Raider Bros.
	if #bytes % 0x2000 == 512 and valid(bytes, 512, generic) then
		return bytes:sub(513)
	end
	if valid(bytes, 0, generic) then return bytes end
end

local function region(path)
	local name = path:match("[^/\\]+$"):upper():gsub("SNES", " ")
	if name:match("%f[%w]NTSC%f[%W]") or name:find("60HZ", 1, true) then return "NTSC" end
	if name:match("%f[%w]PAL%f[%W]") or name:find("50HZ", 1, true) then return "PAL" end
end

function M.priority(path, ext)
	local lower = path:lower()
	local score = (ext == "sfc" or ext == "smc") and 0 or 10
	if lower:find("/.build/", 1, true) or lower:find("/src/", 1, true) then score = score + 5 end
	if lower:find("final", 1, true) then score = score - 2 end
	if region(path) == "PAL" then score = score - 1 end
	return score
end

-- bsnes accepts a single "region;path" argument. Untagged ROMs use Auto.
function M.argument(file)
	local timing = region(file)
	if timing then return timing .. ";" .. file end
	return file
end

return M
