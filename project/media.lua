local native = require("owl_native")
local paths = require("paths")
local arcade = require("arcade")
local sega = require("sega")
local cartridge = require("cartridge")
local apple2 = require("apple2")
local c64 = require("c64")
local dreamcast = require("dreamcast")
local pcfx = require("pcfx")
local M = {}
M.no_emulator = "Downloaded. No emulator configured."

-- Exact Pouët names. Use production IDs for missing or ambiguous categories.
M.platforms = {
	amstrad_cpc = {name = "Amstrad CPC", extensions = {dsk = true, cpr = true}},
	apple_2 = {name = "Apple II"},
	mame = {name = "Arcade (MAME)", ids = arcade.rules},
	atari_800_xl = {name = "Atari XL/XE"},
	atari_vcs_2600 = {name = "Atari VCS", cartridge = require("vcs")},
	commodore_64 = {name = "Commodore 64"},
	amiga = {name = "Amiga OCS/ECS", extensions = {adf = true, adz = true, ipf = true, dms = true}},
	commodore_amiga_cd32 = {name = "Amiga CD32", disc = true, ids = {
		["58436"] = true, ["68766"] = true, ["75945"] = true, ["88948"] = true
	}},
	nec_pcfx = {name = "NEC PC-FX", disc = true, ids = {["92977"] = true}},
	nintendo_nes = {name = "NES/Famicom", cartridge = require("nes")},
	snk_neo_geo_mvs = {name = "SNK Neo Geo MVS", ids = {
		["59253"] = true, ["66697"] = true, ["93289"] = true
	}},
	sega_dreamcast = {name = "Dreamcast", disc = true},
	sega_master_system = {name = "SEGA Master System", cartridge = sega.sms},
	sega_megadrive = {name = "SEGA Genesis/Mega Drive", cartridge = sega.gen},
	sharp_x68000 = {name = "Sharp X68000", ids = {
		["94992"] = true, ["94996"] = true, ["105713"] = true
	}},
	sinclair_zx_spectrum_128k = {name = "ZX Spectrum"},
	nintendo_snes = {name = "SNES/Super Famicom", cartridge = require("snes")},
	-- Pouët groups Z80 TRS-80 releases with incompatible CoCo and Dragon titles.
	tandy_trs_80 = {name = "Tandy TRS-80 III", ids = {
		["51828"] = true, ["52333"] = true, ["52334"] = true, ["52335"] = true,
		["63822"] = true, ["84384"] = true, ["85003"] = true, ["88307"] = true,
		["88308"] = true, ["94852"] = true, ["95781"] = true, ["96223"] = true, ["96224"] = true
	}}
}

function M.ext(name)
	return name:lower():match("%.([%w]+)$") or ""
end

-- Only list or count an import once it has usable media for the emulator.
function M.requires_media(key)
	return key == "apple_2" or key == "commodore_64" or key == "sega_dreamcast"
		or key == "nec_pcfx" or M.platforms[key].cartridge ~= nil
end

function M.prepared(key, entry)
	if key == "nec_pcfx" then return entry.launch and entry.launch.media ~= nil end
	return entry.launchable
end

-- Pouët supplies ISO dates, MAME may supply incomplete years like "198?".
function M.year(value)
	local text = tostring(value or "")
	local year = tonumber(text:match("^(%d%d%d%d)%-") or text:match("^%d%d%d%d$"))
	if year and year >= 1900 and year < 2100 then return tostring(year) end
end

-- Pouët reserves 97, 98 and 99 for disqualified, inapplicable and unshown entries.
function M.placing(value)
	local n = math.tointeger(value)
	if n and n > 0 and (n < 97 or n > 99) then return n end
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
	elseif key == "apple_2" then
		return apple2.prepare(archive, destination)
	elseif key == "commodore_64" then
		return c64.prepare(archive, destination)
	elseif key == "sega_dreamcast" then
		return dreamcast.prepare(archive, destination, id)
	elseif key == "nec_pcfx" then
		return pcfx.prepare(archive, destination)
	elseif M.platforms[key].cartridge then
		return cartridge.prepare(M.platforms[key].cartridge, archive, destination)
	end
	local extensions = M.platforms[key].extensions
	if not extensions then return nil, M.no_emulator end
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
