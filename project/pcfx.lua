local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}

function M.bios(p)
	if not native.slice then return nil, "Rebuild owl_native with 0-build_native.bat" end
	local message = "Add pcfx.rom to roms/nec_pcfx"
	for _, file in ipairs({p.roms .. "nec_pcfx/pcfx.rom", p.emulators .. "mednafen/firmware/pcfx.rom"}) do
		if hg.IsFile(file) then
			local ok, _, size = pcall(native.slice, file, 0, 0)
			if ok and size == 1024 * 1024 then return file end
			message = "PC-FX BIOS must be a readable 1 MiB pcfx.rom"
		end
	end
	return nil, message
end

-- Keep the prepared disc visible while the user supplies the BIOS.
function M.refresh(p, entry)
	local _, reason = M.bios(p)
	if entry.launch and entry.launch.media then
		entry.launch.status = reason or "ready"
		entry.launchable = not reason
	end
	return reason
end

function M.supports(name)
	local ext = name:lower():match("%.([%w]+)$")
	return ext == "cue" or ext == "zip"
end

local sizes = {["MODE1/2048"] = 2048, ["MODE1/2352"] = 2352, AUDIO = 2352}

-- A CUE can switch from 2048-byte data sectors to 2352-byte audio in
-- the same BIN. Only allow adjacent binary files, even for local sheets.
local function parse(sheet)
	if #sheet > 65536 or sheet:find("\0", 1, true) then return end
	local files, current, track, count = {}, nil, nil, 0
	for line in sheet:gmatch("[^\r\n]+") do
		local verb, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
		verb = verb and verb:upper()
		if verb == "FILE" then
			if current and #current.tracks == 0 then return end
			local name, kind = rest:match('^"([^"]+)"%s+(%S+)$')
			if not name then name, kind = rest:match("^(%S+)%s+(%S+)$") end
			if not paths.safe_name(name) or kind:upper() ~= "BINARY" then return end
			local ext = name:lower():match("%.([%w]+)$")
			if ext ~= "bin" and ext ~= "iso" and ext ~= "raw" then return end
			current, track = {name = name, tracks = {}}, nil
			files[#files + 1] = current
		elseif verb == "TRACK" then
			local number, mode = rest:match("^(%d+)%s+(%S+)$")
			mode = mode and mode:upper()
			if not current or not sizes[mode] or tonumber(number) ~= count + 1 or count >= 99 then return end
			track = {mode = mode, size = sizes[mode]}
			table.insert(current.tracks, track)
			count = count + 1
		elseif verb == "INDEX" then
			local index, m, s, f = rest:match("^(%d+)%s+(%d+):(%d+):(%d+)$")
			if not track or not index or #m > 3 or tonumber(s) >= 60 or tonumber(f) >= 75 then return end
			if tonumber(index) == 1 then
				if track.start then return end
				track.start = (tonumber(m) * 60 + tonumber(s)) * 75 + tonumber(f)
			end
		elseif verb and verb ~= "REM" and verb ~= "PREGAP" and verb ~= "POSTGAP" and verb ~= "FLAGS"
			and verb ~= "TITLE" and verb ~= "PERFORMER" and verb ~= "CATALOG" and verb ~= "ISRC" then
			return
		end
	end
	if not current or #current.tracks == 0 then return end
	return files
end

local function valid(files, dir)
	local boot = false
	for _, file in ipairs(files) do
		local path = dir .. file.name
		if not hg.IsFile(path) then return false end
		local _, size = native.slice(path, 0, 0)
		local offset, previous = 0, nil
		for _, track in ipairs(file.tracks) do
			if not track.start or (previous and track.start <= previous.start) then return false end
			if previous then
				offset = offset + (track.start - previous.start) * previous.size
			else
				offset = track.start * track.size
			end
			if offset + track.size > size then return false end
			if track.mode ~= "AUDIO" then
				local data = offset + (track.size == 2352 and 16 or 0)
				if native.slice(path, data, 15) == "PC-FX:Hu_CD-ROM" then boot = true end
			end
			previous = track
		end
	end
	return boot
end

function M.valid(path)
	if not path or not hg.IsFile(path) or not path:lower():match("%.cue$") then return false end
	local _, size = native.slice(path, 0, 0)
	if size > 65536 then return false end
	local files = parse(native.read(path))
	return files and valid(files, path:match("^.*[/\\]") or "")
end

local function unpack_sheet(zip, destination, member, names)
	local prefix, name = member:match("^(.-)([^/\\]+)$")
	if not paths.safe_name(name) or name:match("^%._") then return end
	local sheet = native.zip(zip, member)
	local files = parse(sheet)
	if not files then return end
	for _, file in ipairs(files) do
		file.member = names[(prefix .. file.name):lower()]
		if not file.member then return end
	end
	for _, file in ipairs(files) do
		native.zip(zip, file.member, destination .. "/" .. file.name)
	end
	if not valid(files, destination .. "/") then return end
	local output = destination .. "/" .. name
	native.write(output, sheet)
	return output
end

function M.prepare(file, destination)
	if not native.slice then return nil, "Rebuild owl_native with 0-build_native.bat" end
	if file:lower():match("%.zip$") then
		local names, sheets = {}, {}
		for _, member in ipairs(native.zip(file)) do
			local lower = member:lower()
			names[lower] = member
			if lower:match("%.cue$") then table.insert(sheets, member) end
		end
		table.sort(sheets)
		for _, member in ipairs(sheets) do
			local cue = unpack_sheet(file, destination, member, names)
			if cue then return cue end
		end
	elseif M.valid(file) then
		return file
	end
	return nil, "Invalid PC-FX disc or missing CUE tracks"
end

return M
