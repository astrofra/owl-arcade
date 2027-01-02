local hg = require("harfang")
local native = require("owl_native")
local M = {}

-- BlastEm 1.0.0 can crash when opening an SMD file directly. Skip the copier
-- header and interleave each block's two byte lanes into a raw cartridge.
local function decode_smd(bytes)
	if bytes:byte(3) ~= 0 or #bytes < 512 + 0x4000 or (#bytes - 512) % 0x4000 ~= 0 then return end
	if bytes:byte(2) ~= 3 and bytes:byte(2) ~= 0 then return end
	local blocks, words = {}, {}
	for start = 513, #bytes, 0x4000 do
		for i = 0, 0x1fff do
			words[i + 1] = string.char(bytes:byte(start + 0x2000 + i), bytes:byte(start + i))
		end
		blocks[#blocks + 1] = table.concat(words)
	end
	return table.concat(blocks)
end

-- A .bin can be a data file and a .md can be a README. Also accept small
-- homebrew without a Sega header when the 68000 reset vector points into ROM.
local function megadrive(bytes)
	if #bytes < 10 or #bytes > 32 * 1024 * 1024 then return end
	if bytes:sub(4, 10) == "\0\0\0\0\0\xaa\xbb" then
		bytes = decode_smd(bytes)
		if not bytes then return end
	end
	if bytes:sub(1, 14) == "SEGADISCSYSTEM" or bytes:sub(257, 264) == "SEGA 32X" then return end
	if #bytes >= 512 and bytes:sub(257, 260) == "SEGA" then return bytes end
	local reset = string.unpack(">I4", bytes, 5)
	if reset >= 8 and reset % 2 == 0 and reset < #bytes then return bytes end
end

-- Gearsystem requires a whole number of KiB. Pad small intros on a copy
-- and leave the program at address zero.
local function align_sms(bytes)
	if #bytes % 1024 == 0 then return bytes end
	local size = math.max(0x8000, ((#bytes + 1023) // 1024) * 1024)
	return bytes .. string.rep("\xff", size - #bytes)
end

-- Prefer explicit SMS filenames. Some homebrew has no header, or reports
-- a Game Gear region even in the Master System build.
local function master_system(bytes, ext)
	if #bytes < 10 or #bytes > 8 * 1024 * 1024 then return end
	for _, prefix in ipairs({0, 512}) do
		for _, offset in ipairs({0x7ff0, 0x3ff0, 0x1ff0}) do
			local base = prefix + offset
			if #bytes >= base + 16 and bytes:sub(base + 1, base + 8) == "TMR SEGA" then
				local region = bytes:byte(base + 16) >> 4
				if ext == "sms" or region == 3 or region == 4 then
					return align_sms(bytes:sub(prefix + 1))
				end
				return
			end
		end
	end
	-- A generic BIN/ROM needs a header. Allow compact .sms intros starting
	-- with DI, JP, JR or LD SP, including the 255-byte Rise and Sine.
	if ext ~= "sms" or bytes:sub(257, 260) == "SEGA" then return end
	local op = bytes:byte()
	if op == 0xf3 or op == 0xc3 or op == 0x18 or op == 0x31 then return align_sms(bytes) end
end

local function priority(path)
	local lower = path:lower()
	-- Overdrive includes patches for other emulators alongside the hardware ROM.
	if lower:find("hardware", 1, true) or lower:find("blastem", 1, true) then return 0 end
	if lower:find("emulator", 1, true) or lower:find("source", 1, true) then return 3 end
	return lower:find("50hz", 1, true) and 1 or 2
end

M.gen = {
	name = "Mega Drive", decode = megadrive, raw = ".bin", priority = priority,
	extensions = {bin = true, gen = true, md = true, smd = true, rom = true}
}

M.sms = {
	name = "Master System", decode = master_system, raw = ".sms", normalize = true,
	extensions = {bin = true, sms = true, rom = true}
}

function M.sms.priority(path, ext)
	if ext ~= "sms" then return 5 end
	local lower = path:lower()
	if lower:find("(normal)", 1, true) then return 0 end
	if lower:find("(3d)", 1, true) then return 4 end
	return priority(path)
end

-- Gearsystem reads versioned portable settings beside the executable.
-- Several PAL-only demos have no region metadata. Preserve later user changes.
function M.configure_sms(dir)
	local path = dir .. "/config.ini"
	if not hg.IsFile(path) then
		native.write(path, [[
[General]
Version = 10

[Emulator]
System = 1
Region = 2
ShowNotifications = false
]])
	end
end

-- BlastEm -f toggles the setting. Follow its configuration search order.
function M.blastem_fullscreen(dir, appdata)
	local files = {dir .. "/blastem.cfg", dir .. "/default.cfg"}
	if appdata then table.insert(files, 1, appdata .. "/blastem/blastem.cfg") end
	for _, file in ipairs(files) do
		if hg.IsFile(file) then
			for line in native.read(file):gmatch("[^\r\n]+") do
				local value = line:match("^%s*fullscreen%s+(%w+)")
				if value then return value == "on" end
			end
			return false
		end
	end
	return false
end

return M
