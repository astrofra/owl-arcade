local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}

local packed = {zip = true, ["7z"] = true, rar = true, tgz = true}

local function extension(name)
	return name:lower():match("%.([%w]+)$") or ""
end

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

local systems = {
	gen = {name = "Mega Drive", decode = megadrive, raw = ".bin",
		extensions = {bin = true, gen = true, md = true, smd = true, rom = true}},
	sms = {name = "Master System", decode = master_system, raw = ".sms",
		extensions = {bin = true, sms = true, rom = true}}
}

function M.supports(mode, name)
	local ext = extension(name)
	if name:lower() == "readme.md" then return false end
	return systems[mode].extensions[ext] or packed[ext] or name:lower():match("%.tar%.gz$") ~= nil
end

local function save(destination, name, data, bytes, raw)
	if data ~= bytes or raw == ".sms" then name = name:gsub("%.[%w]+$", raw) end
	local output = destination .. "/" .. name
	native.write(output, bytes)
	return output
end

local function priority(mode, path)
	local lower = path:lower()
	if mode == "sms" then
		if extension(lower) ~= "sms" then return 5 end
		if lower:find("(normal)", 1, true) then return 0 end
		if lower:find("(3d)", 1, true) then return 4 end
	end
	-- Overdrive includes patches for other emulators alongside the hardware ROM.
	if lower:find("hardware", 1, true) or lower:find("blastem", 1, true) then return 0 end
	if lower:find("emulator", 1, true) or lower:find("source", 1, true) then return 3 end
	return lower:find("50hz", 1, true) and 1 or 2
end

local function archive_reader(file)
	if extension(file) == "zip" then
		return native.zip(file), function(member) return native.zip(file, member) end
	end
	-- Windows bsdtar streams the chosen member to stdout. Archive paths are
	-- never passed to a shell or used as output paths.
	local dir = paths.absolute(native.env("SystemRoot") .. "/System32")
	local tar = dir .. "/tar.exe"
	if not hg.IsFile(tar) then return nil, "Windows tar.exe required for this archive" end
	local names = {}
	for name in native.capture({tar, "-tf", file}, dir):gmatch("[^\r\n]+") do
		if not name:find("[*?%[%]]") then names[#names + 1] = name end
	end
	return names, function(member)
		return native.capture({tar, "-xOf", file, "--", member}, dir, true)
	end
end

function M.prepare(mode, file, destination)
	local system = systems[mode]
	local ext = extension(file)
	if system.extensions[ext] then
		local original = native.read(file)
		local bytes = system.decode(original, ext)
		if not bytes then return nil, "Invalid " .. system.name .. " cartridge" end
		if bytes == original and (mode ~= "sms" or ext == "sms") then return file end
		return save(destination, file:match("[^/\\]+$"), original, bytes, system.raw)
	end
	if not M.supports(mode, file) then return nil, "Unsupported " .. system.name .. " archive" end
	local names, read = archive_reader(file)
	if not names then return nil, read end
	local candidates = {}
	for _, path in ipairs(names) do
		local name = path:match("[^/\\]+$")
		if paths.safe_name(name) and system.extensions[extension(name)] and not name:match("^%._") then
			candidates[#candidates + 1] = {path = path, name = name, score = priority(mode, path)}
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score < b.score end
		return a.path < b.path
	end)
	for _, item in ipairs(candidates) do
		local ok, data = pcall(read, item.path)
		local bytes = ok and system.decode(data, extension(item.name))
		if bytes then return save(destination, item.name, data, bytes, system.raw) end
	end
	return nil, "No " .. system.name .. " cartridge in archive"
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
