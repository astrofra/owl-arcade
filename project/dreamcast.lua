local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local archive_reader = require("archive_reader")
local M = {}

local images = {cdi = 1, chd = 2, elf = 3}
local function ext(file)
	return file:lower():match("%.([%w]+)$") or ""
end

function M.supports(file)
	local kind = ext(file)
	return images[kind] ~= nil or kind == "gdi" or kind == "cue" or kind == "zip" or kind == "tgz"
		or file:lower():match("%.tar%.gz$") ~= nil or file:lower():match("%.tar%.bz2$") ~= nil
end

-- Flycast's HLE loader starts every SH-4 executable at 0x8c010000.
local base = 0x8c010000
local function valid_elf(file)
	local h, size = native.slice(file, 0, 52)
	if not h or size > 16 * 1024 * 1024 or h:sub(1, 7) ~= "\127ELF\1\1\1" then return false end
	local kind, machine, version, entry, offset, sections = string.unpack("<I2I2I4I4I4I4", h, 17)
	local stride, count, shsize, shnum, strings = string.unpack("<I2I2I2I2I2", h, 43)
	if shsize ~= 40 or strings >= shnum or sections + shsize * shnum > size then return false end
	if kind ~= 2 or machine ~= 42 or version ~= 1 or entry ~= base or stride ~= 32 or count > 128 then return false end
	local headers = native.slice(file, offset, count * stride)
	if not headers then return false end
	local code = false
	for i = 1, #headers, stride do
		local t, start, addr, _, bytes, mem = string.unpack("<I4I4I4I4I4I4", headers, i)
		if t == 1 then
			if start + bytes > size or bytes > mem or addr < 0x8c000000 or addr + mem > 0x8d000000 then return false end
			if addr <= base and addr + bytes > base then code = true end
		end
	end
	return code
end

-- BIN has no identifying header. Only wrap these known standalone intros.
-- Require both the Pouet ID and original CRC to avoid CD tracks and other ports.
local raw = {
	["7050"] = 0xc15466c5, ["8973"] = 0xc0cd5f07,
	["16251"] = 0x8d42d441, ["16250"] = 0x46861750, ["7405"] = 0xff5765c9,
	["16252"] = 0x77d55279
}

local function executable(bytes)
	if #bytes <= 256 then
		-- The five position-independent Outbreak intros draw straight into
		-- 0xa5000000 and expect the loader to have enabled 640x480 RGB565.
		-- Three SH-4 mov.l pairs and stores, then bra over the literal pool.
		local setup = string.pack("<I2I2I2 I2I2I2 I2I2I2 I2I2I2",
			0xd005, 0xd106, 0x2012, 0xd006, 0xd106, 0x2012,
			0xd006, 0xd107, 0x2012, 0xa00d, 0x0009, 0x0009)
		local registers = string.pack("<I4I4 I4I4 I4I4",
			0xa05f805c, (1 << 20) | (479 << 10) | 319, -- FB_R_SIZE
			0xa05f80e8, 0,                             -- VO_CONTROL
			0xa05f8044, 0x00800005)                    -- FB_R_CTRL
		bytes = setup .. registers .. bytes
	end
	local header = "\127ELF\1\1\1" .. string.rep("\0", 9) ..
		string.pack("<I2I2I4I4I4I4I4I2I2I2I2I2I2", 2, 42, 1, base, 52, 84, 9, 52, 32, 1, 40, 1, 0)
	-- Flycast's libelf requires at least the null section.
	return header .. string.pack("<I4I4I4I4I4I4I4I4", 1, 124, base, base, #bytes, #bytes, 7, 4) ..
		string.rep("\0", 40) .. bytes
end

-- Only accept local descriptors referencing adjacent tracks. ZIP member paths
-- are never used as track destinations.
local function tracks(file, kind)
	local _, size = native.slice(file, 0, 0)
	if size >= (kind == "gdi" and 16384 or 65536) then return false end
	local folder = file:match("^(.*[/\\])") or ""
	local count, expected, data = 0, nil, false
	for line in native.read(file):gmatch("[^\r\n]+") do
		local name
		if kind == "gdi" then
			if not expected then
				expected = tonumber(line:match("^%s*(%d+)%s*$"))
				if not expected or expected < 3 or expected > 99 then return false end
			else
				name = line:match("^%s*%d+%s+%d+%s+[04]%s+%d+%s+(.+)%s+%d+%s*$")
				if not name then return false end
				name = name:gsub('^"([^"]+)"$', "%1")
			end
		elseif line:match("^%s*FILE%s") then
			name = line:match('^%s*FILE%s+"([^"]+)"%s+BINARY%s*$') or line:match("^%s*FILE%s+(%S+)%s+BINARY%s*$")
			if not name then return false end
		elseif line:match("^%s*TRACK%s+%d+%s+MODE[12]/") then
			data = true
		end
		if name then
			if not paths.safe_name(name) or not hg.IsFile(folder .. name) then return false end
			count = count + 1
		end
	end
	return count == expected or (data and count > 0)
end

local function valid(file, kind)
	if kind == "elf" then return valid_elf(file) end
	if kind == "gdi" or kind == "cue" then return tracks(file, kind) end
	if kind == "chd" then
		local head, size = native.slice(file, 0, 16)
		if not head or head:sub(1, 8) ~= "MComprHD" then return false end
		local length, version = string.unpack(">I4I4", head, 9)
		return length == ({[3] = 120, [4] = 108, [5] = 124})[version] and size > length
	end
	local footer, size = native.slice(file, -8, 8)
	if not footer then return false end
	local version, offset = string.unpack("<I4I4", footer)
	if version == 0x80000006 then offset = size - offset
	elseif version ~= 0x80000004 and version ~= 0x80000005 then return false end
	if offset < 2352 or offset > size - 12 then return false end
	local sessions = string.unpack("<I2", (native.slice(file, offset, 2)))
	return sessions > 0 and sessions <= 255
end

-- These two releases ship their own disc mastering inputs. Flycast adds
-- 11400 sectors at REM SESSION 02. Preserve the original track positions.
local function multisession(destination, audio, data, mode, third)
	native.write(destination .. "/track01.raw", audio)
	native.write(destination .. "/track02.bin", data)
	local cue = 'REM SESSION 01\nFILE "track01.raw" BINARY\n  TRACK 01 AUDIO\n    INDEX 01 00:00:00\n' ..
		'REM SESSION 02\nFILE "track02.bin" BINARY\n  TRACK 02 ' .. mode .. '\n    INDEX 01 00:00:00\n'
	if third then
		native.write(destination .. "/track03.raw", third .. string.rep("\0", -#third % 2352))
		cue = cue .. 'FILE "track03.raw" BINARY\n  TRACK 03 AUDIO\n    INDEX 01 00:00:00\n'
	end
	local image = destination .. "/disc.cue"
	native.write(image, cue)
	return image
end

local function master(id, read)
	if id == "63845" then
		-- Aona. The second session in the raw MDF begins at sector 9158.
		local disc = read("Paradise-Reality-Aona/Paradise_Reality_aona.mdf")
		if native.crc32(disc) == 0x89fafe51 then
			return disc:sub(1, 9158 * 2352), disc:sub(9158 * 2352 + 1), "MODE2/2352"
		end
	elseif id == "54656" then
		-- Wobble. Follow the supplied Makefile and replace the ISO system area.
		local dir = "CRTC - Wobble/"
		local boot, iso = read(dir .. "IP.BIN"), read(dir .. "tmp.iso")
		local wav = read(dir .. "soundtrack.wav")
		local length = #wav >= 44 and string.unpack("<I4", wav, 41)
		if #boot == 32768 and boot:sub(1, 15) == "SEGA SEGAKATANA" and iso:sub(32770, 32774) == "CD001"
			and wav:sub(9, 16) == "WAVEfmt " and wav:sub(37, 40) == "data"
			and length and length > 0 and length <= #wav - 44 then
			-- The root at ISO sector 23 references LBA 11725, including two link sectors.
			if string.unpack("<I4", iso, 32768 + 159) ~= 11725 then return end
			return string.rep("\0", 302 * 2352), boot .. iso:sub(32769), "MODE1/2048", wav:sub(45, 44 + length)
		end
	end
end

local function unpack_archive(file, destination, id, nested)
	local names, read = archive_reader(file)
	if not names then return nil, read end
	if id == "54656" or id == "63845" then
		local audio, data, mode, third = master(id, read)
		if audio then return multisession(destination, audio, data, mode, third) end
	end
	local candidates = {}
	for _, path in ipairs(names) do
		local name = path:match("[^/\\]+$")
		if paths.safe_name(name) and not name:match("^%._") then
			local kind = ext(name)
			local priority = images[kind]
			if kind == "bin" and raw[id] then priority = 4 end
			if kind == "zip" and not nested and name:lower():find("dreamcast", 1, true) then priority = 5 end
			if priority then
				table.insert(candidates, {name = name, path = path, kind = kind, priority = priority})
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.priority ~= b.priority then return a.priority < b.priority end
		return a.path < b.path
	end)
	for _, item in ipairs(candidates) do
		local output = destination .. "/" .. item.name
		if item.kind == "bin" then
			local bytes = read(item.path)
			if native.crc32(bytes) == raw[id] then
				output = output:sub(1, -5) .. ".elf"
				native.write(output, executable(bytes))
				return output
			end
		elseif item.kind == "zip" then
			native.write(output, read(item.path))
			local image = unpack_archive(output, destination, id, true)
			if image then return image end
		else
			if ext(file) == "zip" then
				native.zip(file, item.path, output)
			else
				native.write(output, read(item.path))
			end
			if valid(output, item.kind) then return output end
		end
	end
	return nil, "No supported Dreamcast image or SH-4 executable"
end

function M.prepare(file, destination, id)
	if not native.slice then return nil, "Run 0-build_native.bat to enable Dreamcast media" end
	if not M.supports(file) then return nil, "Unsupported Dreamcast format" end
	local kind = ext(file)
	if images[kind] or kind == "cue" or kind == "gdi" then
		if valid(file, kind) then return file end
		return nil, "Invalid or incomplete Dreamcast media"
	end
	return unpack_archive(file, destination, tostring(id))
end

function M.arguments(exe, image, id)
	local config = "window:fullscreen=yes,config:UseReios=yes,config:DiscordPresence=no"
	if image:match("[^/\\]+$"):lower():match("%f[%a]pal%f[%A]") then
		config = config .. ",config:Dreamcast.Region=2,config:Dreamcast.Broadcast=1"
	elseif tostring(id) == "7405" then
		-- Sinus Experiment writes directly to the VGA framebuffer.
		config = config .. ",config:Dreamcast.Cable=0,config:rend.EmulateFramebuffer=yes"
	end
	return {exe, "-config", config, image}
end

return M
