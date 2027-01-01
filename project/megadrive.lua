local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}

local cartridges = {bin = true, gen = true, md = true, smd = true, rom = true}
local packed = {zip = true, ["7z"] = true, rar = true, tgz = true}

local function extension(name)
	return name:lower():match("%.([%w]+)$") or ""
end

function M.supports(name)
	local ext = extension(name)
	if name:lower() == "readme.md" then return false end
	return cartridges[ext] or packed[ext] or name:lower():match("%.tar%.gz$") ~= nil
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
local function cartridge(bytes)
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

local function save(destination, name, data, bytes)
	if data ~= bytes then name = name:gsub("%.[%w]+$", ".bin") end
	local output = destination .. "/" .. name
	native.write(output, bytes)
	return output
end

local function priority(path)
	local lower = path:lower()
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

function M.prepare(file, destination)
	if cartridges[extension(file)] then
		local original = native.read(file)
		local bytes = cartridge(original)
		if not bytes then return nil, "Invalid Mega Drive cartridge" end
		if bytes == original then return file end
		return save(destination, file:match("[^/\\]+$"), original, bytes)
	end
	if not M.supports(file) then return nil, "Unsupported Mega Drive archive" end
	local names, read = archive_reader(file)
	if not names then return nil, read end
	local candidates = {}
	for _, path in ipairs(names) do
		local name = path:match("[^/\\]+$")
		if paths.safe_name(name) and cartridges[extension(name)] and not name:match("^%._") then
			candidates[#candidates + 1] = {path = path, name = name, score = priority(path)}
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score < b.score end
		return a.path < b.path
	end)
	for _, item in ipairs(candidates) do
		local ok, data = pcall(read, item.path)
		local bytes = ok and cartridge(data)
		if bytes then return save(destination, item.name, data, bytes) end
	end
	return nil, "No Mega Drive cartridge in archive"
end

-- BlastEm -f toggles the setting. Follow its configuration search order.
function M.fullscreen(dir, appdata)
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
