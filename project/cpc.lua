local hg = require("harfang")
local native = require("owl_native")
local M = {}

-- AMSDOS uses 32-byte CP/M directory records with attributes in bit 7.
local function field(data)
	local name = data:gsub(".", function(c)
		return string.char(c:byte() & 0x7f)
	end)
	if not name:find("[^ A-Z0-9#$&'%-@^_]") then
		return name:match("^%s*(.-)%s*$")
	end
end

function M.directory(data)
	local names, seen = {}, {}
	local extended = data:match("^EXTENDED CPC DSK File")
	if #data < 256 or not (extended or data:match("^MV %- CPCEMU Disk%-File")) then
		return names
	end
	local offset = 257
	local tracks, sides, size = string.unpack("<BBI2", data, 49)
	for track = 1, math.min(8, tracks * math.max(1, sides)) do
		local bytes = extended and data:byte(52 + track) * 256 or size
		for pos = offset + 256, math.min(offset + bytes - 32, #data - 31), 32 do
			if data:byte(pos) < 16 then
				local name = field(data:sub(pos + 1, pos + 8))
				local ext = field(data:sub(pos + 9, pos + 11))
				local blocks = data:byte(pos + 15) > 0 or data:sub(pos + 16, pos + 31):find("[^\0\229]")
				if name and name ~= "" and ext and blocks then
					local filename = name .. "." .. ext
					if not seen[filename] then
						names[#names + 1] = filename
						seen[filename] = true
					end
				end
			end
		end
		offset = offset + bytes
	end
	return names
end

local function inspect(caprice, disk)
	local tools = caprice .. "/tools/"
	local commands = {
		{tools .. "cpcxfs/cpcxfsw.exe", disk, "-d"},
		{tools .. "samdisk/SAMdisk.exe", "list", disk}
	}
	for i, command in ipairs(commands) do
		if hg.IsFile(command[1]) then
			local ok, output = pcall(native.capture, command, caprice)
			local files = {}
			if ok and i == 1 then
				local rows = output:match("%-%-%-%-%-%-+[^\n]*\n(.*)") or ""
				for row in rows:gmatch("[^\r\n]+") do
					if row:find("|") and not row:find("Bytes") then
						for column in row:gmatch("[^|]+") do
							local name = column:match("^%s*%S+%s+(%S+)%s")
							if name then
								files[#files + 1] = name
							end
						end
					end
				end
			elseif ok then
				for line in output:gmatch("[^\r\n]+") do
					local base, ext = line:match("^%s*(%w+)%s*%.(%w*)")
					if base and not line:find("free%s*$") then
						files[#files + 1] = base .. "." .. ext
					end
				end
			end
			if #files > 0 then
				return files
			end
		end
	end
	return M.directory(native.read(disk))
end

function M.autocmd(files, selected)
	local best, high = "|cpm", -1
	for _, name in ipairs(files) do
		name = name:upper()
		local base = name:match("^([^%.]+)")
		if base and field(base) then
			local score = name:match("%.BIN$") and -1 or 0
			if name:match("%.BAS$") or name:match("%.$") then
				score = score + 1
			end
			if selected:upper():find(base:gsub(" ", ""), 1, true) then
				score = score + 1
			end
			if score > high then
				high = score
				best = 'run"' .. base
			end
		end
	end
	return best
end

function M.loader(caprice, disk, selected)
	return M.autocmd(inspect(caprice, disk), selected)
end

return M
