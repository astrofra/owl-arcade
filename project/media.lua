local native = require("owl_native")
local paths = require("paths")
local arcade = require("arcade")
local megadrive = require("megadrive")
local M = {}

M.platforms = {
	mame = {name = "Arcade (MAME)"},
	sega_megadrive = {name = "SEGA Genesis/Mega Drive"},
	amiga = {name = "Amiga OCS/ECS", extensions = {adf = true, adz = true, ipf = true, dms = true}},
	amstrad_cpc = {name = "Amstrad CPC", extensions = {dsk = true, cpr = true}}
}

function M.ext(name)
	return name:lower():match("%.([%w]+)$") or ""
end

-- Pouët supplies ISO dates, MAME may supply incomplete years like "198?".
function M.year(value)
	local text = tostring(value or "")
	local year = tonumber(text:match("^(%d%d%d%d)%-") or text:match("^%d%d%d%d$"))
	if year and year >= 1900 and year < 2100 then return tostring(year) end
end

local function priority(name)
	local score = 0
	name = name:lower()
	if name:match("dis[ck] 1") or name:find("dsk1") then
		score = score - 10
	end
	if name:find("side a") or name:find("face a") then
		score = score - 5
	elseif name:find("side b") or name:find("face b") then
		score = score + 5
	end
	if name:find("loader") or name:find("boot") then
		score = score - 3
	end
	return score
end

-- Extract bytes into a controlled directory, never using a ZIP path as a destination.
function M.prepare(key, archive, destination, id)
	if key == "mame" then
		return arcade.prepare(archive, destination, id)
	elseif key == "sega_megadrive" then
		return megadrive.prepare(archive, destination)
	end
	local extensions = M.platforms[key].extensions
	local ext = M.ext(archive)
	if extensions[ext] then
		return archive
	end
	if ext ~= "zip" then
		return nil, "unsupported archive type: " .. ext
	end
	local candidates = {}
	for _, member in ipairs(native.zip(archive)) do
		local name = member:match("[^/\\]+$")
		if paths.safe_name(name) and extensions[M.ext(name)] then
			candidates[#candidates + 1] = {member = member, name = name, score = priority(name)}
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.name:lower() < b.name:lower()
	end)
	local best = candidates[1]
	if not best then
		return nil, "zip does not contain launchable media"
	end
	local output = destination .. "/" .. best.name
	native.write(output, native.zip(archive, best.member))
	return output
end

return M
