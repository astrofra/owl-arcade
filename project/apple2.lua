local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}

local formats = {dsk = true, ["do"] = true, po = true, nib = true, woz = true}

local function ext(file)
	return file:lower():match("%.([%w]+)$") or ""
end

function M.supports(file)
	local kind = ext(file)
	return formats[kind] or kind == "zip" or kind == "bxy"
end

local function disk_number(name)
	local stem = name:lower():gsub("%.[%w]+$", "")
	for _, marker in ipairs({"disk", "disc", "d"}) do
		local base, number = stem:match("^(.-)%f[%a]" .. marker .. "[%s_%-]*([12])%)?$")
		if number then return base, number end
	end
end

function M.pair(first, second)
	if not formats[ext(first)] or ext(first) ~= ext(second) then return false end
	local a, one = disk_number(first)
	local b, two = disk_number(second)
	return one == "1" and two == "2" and a == b
end

local function valid(data, kind)
	if kind == "woz" then
		-- 5.25-inch WOZ1/WOZ2. A zero checksum means the writer omitted it.
		if #data < 256 or not data:match("^WOZ[12]\xff\n\r\n") or data:sub(13, 16) ~= "INFO"
			or data:byte(22) ~= 1 then return false end
		local crc = string.unpack("<I4", data, 9)
		return crc == 0 or crc == native.crc32(data:sub(13))
	elseif kind == "nib" then
		return #data == 35 * 6656 or #data == 35 * 6384
	end
	-- Disk II images contain 16 sectors of 256 bytes per track.
	return formats[kind] and #data >= 35 * 4096 and #data <= 40 * 4096 and #data % 4096 == 0
end

-- Pouët 57395 ships a Binary II wrapper around a ShrinkIt archive. Only this
-- exact release has the uncompressed 128-byte SQUARES.SYSTEM at offset $05AD.
local function squares(data)
	if #data ~= 1664 or native.crc32(data) ~= 0x800755ee then return end
	local payload = data:sub(0x5ae, 0x62d)
	-- Disk II loads one sector at $0800 and enters at $0801. Stop drive 1,
	-- copy the program from $0820 to its ProDOS address, then jump to $2000.
	local boot = "\x01\x2c\xe8\xc0\xa2\x7f\xbd\x20\x08\x9d\x00\x20\xca\x10\xf7\x4c\x00\x20"
	return boot .. string.rep("\0", 32 - #boot) .. payload .. string.rep("\0", 143360 - 160)
end

local function score(name)
	local _, number = disk_number(name)
	if number == "1" then return 0 end
	if number == "2" then return 4 end
	if name:find("trackload", 1, true) or name:match("%f[%a]pal%f[%A]") then return 3 end
	return 1
end

-- Return a primary image, an error message or nil, and an optional second disk.
function M.prepare(file, destination)
	local kind = ext(file)
	if kind == "bxy" then
		local disk = squares(native.read(file))
		if not disk then return nil, "Unsupported Binary II archive" end
		local output = destination .. "/squares.dsk"
		native.write(output, disk)
		return output
	elseif kind ~= "zip" then
		if formats[kind] and valid(native.read(file), kind) then return file end
		return nil, "Invalid Apple II floppy image"
	end
	local candidates = {}
	for _, path in ipairs(native.zip(file)) do
		local name = path:match("[^/\\]+$")
		if paths.safe_name(name) and formats[ext(name)] and not name:match("^%._")
			and not path:find("__MACOSX", 1, true) then
			candidates[#candidates + 1] = {path = path, name = name, score = score(name:lower())}
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score < b.score end
		return a.path < b.path
	end)
	local first, member
	for _, candidate in ipairs(candidates) do
		if not first or M.pair(member, candidate.path) then
			local ok, data = pcall(native.zip, file, candidate.path)
			if ok and valid(data, ext(candidate.name)) then
				local output = destination .. "/" .. candidate.name
				native.write(output, data)
				if first then return first, nil, output end
				first, member = output, candidate.path
			end
		end
	end
	if first then return first end
	return nil, "No Apple II floppy image in archive"
end

-- DOS 3.3 releases that stop at a prompt. Only replace the startup line on a
-- working copy matching the exact Pouët ID and disk CRC. Keep selection menus.
-- Values are CRC32, offset of the Applesoft startup file and DOS command.
local startup = {
	["106200"] = {0x75dffd86, 0x14000, "BRUN HECTIC"},
	["85862"]  = {0xb7d2d6d7, 0x1b100, "BRUN DSRSHAPE"},
	["88602"]  = {0x3535fb63, 0x12e00, "BRUN TERRA NOVA"},
	["90924"]  = {0x8b31bd24, 0x1b100, "BRUN DSR"},
	["89048"]  = {0x5d445355, 0x12e00, "BRUN OLDSKOOL"},
	["91963"]  = {0xac61332f, 0x14000, "RUN PLANET.BAS"},
	["88273"]  = {0x93c1d08d, 0x1b100, "BRUN A2_INSIDE"},
	["85046"]  = {0x6fed294f, 0x12e00, "BRUN HL"},
	["96019"]  = {0xe289fbfc, 0x14000, "BRUN SPIRAL_32"},
	["85680"]  = {0xefe3016f, 0x1b100, "BRUN SEASONS"},
	["94423"]  = {0x80e06704, 0x14000, "BRUN MIDLINE"},
	["88987"]  = {0x8707dbd5, 0x1b100, "BRUN XDRAW128"},
	["91579"]  = {0x193e6acf, 0x1b100, "BRUN DSR_SCROLL"},
	["87668"]  = {0xe1081819, 0x12e00, "BRUN HR"},
	["85705"]  = {0xb93ca657, 0x12e00, "BRUN HR"}
}

-- Applesoft line containing PRINT : PRINT "<Ctrl-D>command", followed by
-- the end-of-program marker. The link points to the byte after the line.
local function dos_line(address, number, command)
	local body = '\xba:\xba"\x04' .. command .. '"\0'
	return string.pack("<I2I2", address + 4 + #body, number) .. body .. "\0\0"
end

local function autostart(data, id)
	local rule = startup[id]
	local offset, patch
	if rule and native.crc32(data) == rule[1] then
		local line = dos_line(0x801, 10, rule[3])
		offset, patch = rule[2], string.pack("<I2", #line) .. line
	elseif id == "54410" and native.crc32(data) == 0x10076aa3 then
		-- Apple-Vision uses Integer BASIC. Retain the System Master loader,
		-- replacing its final END once INTBASIC is in the language card.
		offset, patch = 0x13bd7, dos_line(0xbd6, 240, "RUN APPLEVISION")
	else
		return data
	end
	return data:sub(1, offset) .. patch .. data:sub(offset + #patch + 1)
end

-- AppleWin can write to mounted disks. Keep the originals and prior writes
-- separate, even when two downloads are both named MASTER.DSK.
local function mount(dir, file, prod_id)
	local data = autostart(native.read(file), tostring(prod_id))
	local path = ("%s/%08x.%s"):format(dir, native.crc32(data), ext(file))
	if not hg.IsFile(path) then native.write(path, data) end
	return path
end

function M.arguments(p, exe, file, second, prod_id)
	local dir = p.cache .. "apple_2"
	local first, message, other = M.prepare(file, dir)
	if not first then error(message, 0) end
	if second then
		local disk, reason = M.prepare(second, dir)
		if not disk then error(reason, 0) end
		other = disk
	end
	local name = first:match("[^/\\]+$"):lower()
	-- Oldskool Fort et Vert requests PAL composite in its readme.
	local pal = tostring(prod_id) == "89048" or name:match("%f[%a]pal%f[%A]") or name:find("50hz", 1, true)
	return {exe, "-f", "-noreg", "-no-printscreen-key", "-no-hook-system-key",
		"-conf", p.home .. "/applewin.ini", "-model", "apple2ee", "-aux", "ext80",
		"-video-mode=composite-monitor", pal and "-50hz" or "-60hz", "-s7", "empty",
		"-d2", other and mount(dir .. "/drives", other) or "", "-d1", mount(dir .. "/drives", first, prod_id)}
end

return M
