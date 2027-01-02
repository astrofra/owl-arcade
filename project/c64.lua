local native = require("owl_native")
local paths = require("paths")
local M = {directory = "vice/SDL2VICE-3.11-win64"}

local drives = {d64 = "1541", g64 = "1541", d71 = "1571", d81 = "1581"}
local sectors = {d64 = {683, 768, 802}, d71 = {1366}, d81 = {3200}}
local priority = {d64 = 1, g64 = 2, d71 = 3, d81 = 4, crt = 5, prg = 6, t64 = 7, tap = 8}
local function ext(file)
	return file:lower():match("%.([%w]+)$") or ""
end

local function valid(kind, data)
	if sectors[kind] then
		for _, count in ipairs(sectors[kind]) do
			-- A disk may include an extra error byte per sector.
			if #data == count * 256 or #data == count * 257 then return true end
		end
	elseif kind == "g64" then
		return #data > 12 and data:sub(1, 8) == "GCR-1541"
	elseif kind == "crt" then
		return #data > 80 and data:sub(1, 16) == "C64 CARTRIDGE   " and data:sub(65, 68) == "CHIP"
	elseif kind == "prg" and #data > 2 then
		local address = string.unpack("<I2", data)
		return address > 0 and address + #data - 2 <= 65536
	elseif kind == "t64" then
		return #data > 96 and data:match("^C64[S%- ]") and string.unpack("<I2", data, 37) > 0
	elseif kind == "tap" then
		return #data > 20 and data:sub(1, 12) == "C64-TAPE-RAW" and string.unpack("<I4", data, 17) == #data - 20
	elseif kind == "reu" then
		return #data >= 128 * 1024 and #data <= 16 * 1024 * 1024 and (#data & (#data - 1)) == 0
	end
	return false
end

local function order(file)
	return (file:lower():gsub("%d+", function(n)
		n = n:gsub("^0+", "")
		return ("%04d%s"):format(#n, n)
	end))
end

-- Loose disks are grouped only when the name explicitly identifies a side.
function M.local_sets(files)
	local sets, groups, reu = {}, {}, {}
	table.sort(files, function(a, b) return order(a) < order(b) end)
	for _, file in ipairs(files) do
		local kind = ext(file)
		local stem = file:lower():gsub("%.[^.]+$", "")
		if kind == "reu" then
			reu[stem] = file
		elseif priority[kind] or kind == "zip" then
			local base = drives[kind] and (stem:match("^(.-)[%s_%-%.%(]+side[%s_%-]*%d*[a-z0-9]%)?$")
				or stem:match("^(.-)[%s_%-%.%(]+dis[ck][%s_%-]*%d*[a-z0-9]%)?$")
				or stem:match("^(.-)[%s_%-%.%(]+s%d+%)?$"))
			local key = base and base .. "." .. kind
			if key and groups[key] then
				table.insert(groups[key], file)
			else
				sets[#sets + 1] = {file}
				if key then groups[key] = sets[#sets] end
			end
		end
	end
	for _, set in ipairs(sets) do
		if ext(set[1]) == "prg" then set[2] = reu[set[1]:lower():sub(1, -5)] end
	end
	return sets
end

-- Select one release folder. Some ZIPs also contain old revisions, sources
-- or AppleDouble metadata. A disk set may use different stems for each side.
local function select_members(file)
	local candidates = {}
	for _, member in ipairs(native.zip(file)) do
		local path = member:gsub("\\", "/")
		local dir, name = path:match("^(.-)([^/]+)$")
		local kind = ext(path)
		if (priority[kind] or kind == "reu") and paths.media_path("", path)
			and not path:find("__MACOSX/") and not name:match("^%._") then
			local _, depth = dir:gsub("/", "")
			candidates[#candidates + 1] = {member = member, name = name, dir = dir, depth = depth,
				kind = kind, rank = priority[kind] or 9, sort = order(name)}
		end
	end
	table.sort(candidates, function(a, b)
		if a.depth ~= b.depth then return a.depth < b.depth end
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.sort < b.sort
	end)
	local first, selected = candidates[1], {}
	if not first or first.kind == "reu" then return nil, "No C64 media in ZIP" end
	for _, item in ipairs(candidates) do
		if item.dir == first.dir then
			if item == first or (drives[first.kind] and item.kind == first.kind) then
				-- B-Unsigned includes an alternate audio delay for older emulators.
				if not item.sort:find(".emu.synclag.", 1, true) or #selected == 0 then
					selected[#selected + 1] = item
				end
			elseif first.kind == "prg" and item.kind == "reu" then
				selected[#selected + 1] = item
				break
			end
		end
	end
	if #selected > 16 then return nil, "Too many C64 disk images" end
	return selected
end

function M.prepare(file, destination)
	local kind = ext(file)
	if kind ~= "zip" then
		if priority[kind] and valid(kind, native.read(file)) then return file end
		return nil, "Invalid or unsupported C64 media"
	end
	local members, message = select_members(file)
	if not members then return nil, message end
	local files = {}
	for i, item in ipairs(members) do
		local data = native.zip(file, item.member)
		if not valid(item.kind, data) then return nil, "Invalid C64 media: " .. item.name end
		files[i] = destination .. "/" .. item.name
		native.write(files[i], data)
	end
	return files
end

function M.arguments(p, exe, files)
	local root = p.cache .. "commodore_64/"
	if ext(files[1]) == "zip" then
		local media, message = M.prepare(files[1], root .. "unpacked")
		if not media then error(message, 0) end
		files = media
	end
	-- VICE may write to mounted disks, flash cartridges and REU images.
	-- Use short working names and recreate the original state on each launch.
	local kind, drive = ext(files[1]), drives[ext(files[1])]
	local config = root .. "vice.ini"
	native.write(config, "[C64]\n")
	local args = {exe, "-config", config, "-default", "-logfile", root .. "vice.log", "+saveres",
		"+confirmonexit", "-model", "c64c", "-VICIIfull", "+VICIIshowstatusbar",
		"-drive8type", drive or "1541", "-drive8truedrive", "-autostart-handle-tde",
		"-autostart-warp", "-autostartprgmode", "1"}
	local mounted = {}
	for i, file in ipairs(files) do
		local format = ext(file)
		local expansion = kind == "prg" and i == 2 and format == "reu"
		if not priority[kind] or (i > 1 and not expansion and (not drive or kind ~= format)) then
			error("Invalid C64 media set", 0)
		end
		local data = native.read(file)
		if not valid(format, data) then error("Invalid C64 media: " .. file, 0) end
		mounted[i] = root .. ("media%02d.%s"):format(i, format)
		native.write(mounted[i], data)
		if expansion then
			for _, value in ipairs({"-reusize", tostring(#data // 1024), "-reuimage", mounted[i], "+reuimagerw", "-reu"}) do
				args[#args + 1] = value
			end
		end
	end
	if drive and #mounted > 1 then
		-- SDL2VICE on Windows resolves relative names again from the executable
		-- directory when flipping, even if it loaded the list in another directory.
		local list = root .. "disks.vfl"
		native.write(list, "; Vice fliplist file\n;UNIT 8\n" .. table.concat(mounted, "\n") .. "\n")
		args[#args + 1], args[#args + 2] = "-flipname", list
	end
	args[#args + 1], args[#args + 2] = kind == "crt" and "-cartcrt" or "-autostart", mounted[1]
	return args
end

return M
