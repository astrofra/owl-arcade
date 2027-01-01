local native = require("owl_native")
local paths = require("paths")
local M = {}

-- Wild also contains unrelated releases. Map only known Pouët IDs to MAME sets.
-- Filenames and CRC32 values from MAME's taito/arkanoid.cpp (-listroms).
M.rules = {
	["94113"] = {
		title = "Cruisin 5", member = "roms/arkcrsn5.zip", set = "cruisin5",
		roms = {
			["ic81-v.3f"] = 0x41ed7668, ["ic82-w.5f"] = 0x77e310cc,
			["1-ic33.2c"] = 0x7fb9dafc, ["2-ic34.3c"] = 0x05229af9, ["3-ic35.5c"] = 0xa4c1a25f
		},
		-- The release omits the original board's three colour PROMs.
		proms = {
			["ic73.11e"] = 0x0af8b289, ["ic74.12e"] = 0xabb002fb, ["ic75.13e"] = 0xa7c6c277
		}
	}
}

local function valid_set(file, rule)
	for name, crc in pairs(rule.roms) do
		local ok, bytes = pcall(native.zip, file, name)
		if not ok or #bytes ~= 32768 or native.crc32(bytes) ~= crc then return false end
	end
	return true
end

function M.prepare(archive, destination, id)
	local rule = assert(M.rules[id], "unknown arcade production")
	local output = destination .. "/" .. rule.set .. ".zip"
	local found, bytes = pcall(native.zip, archive, rule.member)
	if not found then return nil, "missing " .. rule.member end
	local staging = destination .. "/.pending.zip"
	native.write(staging, bytes)
	local valid = valid_set(staging, rule)
	os.remove(staging)
	if not valid then return nil, "invalid " .. rule.set .. " ROMs" end
	native.write(output, bytes)
	return output
end

local function prom(crc, read, ...)
	local ok, bytes = pcall(read, ...)
	if ok and #bytes == 512 and native.crc32(bytes) == crc then return bytes end
end

function M.stored(root, entry)
	local rule = M.rules[tostring(entry.id)]
	local relative = type(entry.filename) == "table" and entry.filename[1]
	local file = paths.media_path(root, relative)
	if rule and file and relative:match("^_pouet/" .. entry.id .. "%-[%w%-]+/media/" .. rule.set .. "%.zip$")
		and valid_set(file, rule) then
		return file, rule
	end
end

local function complete(root, entry)
	local file, rule = M.stored(root, entry)
	if not file then return "Invalid arcade set. Resume the download." end
	-- MAME searches the loose set directory alongside the ZIP. Never rewrite a
	-- user's game archive or copy unrelated game ROMs into the demo.
	local folder = file:sub(1, -5) .. "/"
	local pending = {}
	for name, crc in pairs(rule.proms) do
		if not prom(crc, native.read, folder .. name) and not prom(crc, native.zip, file, crc) then
			-- Merged sets and older MAME versions use different filenames.
			local bytes = prom(crc, native.zip, root .. "/" .. rule.set .. ".zip", crc)
				or prom(crc, native.zip, root .. "/arkanoid.zip", crc)
			if not bytes then return "Add arkanoid.zip or cruisin5.zip to roms/mame" end
			pending[name] = bytes
		end
	end
	for name, bytes in pairs(pending) do native.write(folder .. name, bytes) end
end

function M.refresh(p, entry)
	local ok, reason = pcall(complete, p.roms .. "mame", entry)
	if not ok then
		print("Preparing MAME set", reason)
		reason = "Cannot prepare arcade ROMs in roms/mame"
	end
	entry.launchable = not reason
	entry.launch = {media = entry.filename[1], status = reason or "ready"}
	return reason
end

return M
