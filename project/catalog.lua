local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local commands = require("commands")
local cartridge = require("cartridge")
local apple2 = require("apple2")
local c64 = require("c64")
local dreamcast = require("dreamcast")
local pcfx = require("pcfx")
local M = {}

-- Chassis measurements and projection method in documentation/lineup.md.
-- Scale is physical / mesh. Floor coordinates are in metres.
local cabinet_spot = hg.Vec3(0.39, 0, -0.34)

function M.machines()
	local machines = {
		{
			name = "Amstrad CPC 464", scene = "amstrad_cpc_464", folder = "amstrad_cpc", launcher = true,
			width_mm = 580, mesh_mm = 735.8, scale = 0.788258,
			x = -0.056, z = 0.330
		},
		{
			name = "Apple //e", scene = "apple_2_e", folder = "apple_2", launcher = true,
			width_mm = 384.3, mesh_mm = 487.9, scale = 0.787661,
			x = -0.027, z = 0.055
		},
		{
			name = "Arcade", scene = "arcade", folder = "mame", launcher = true,
			height_mm = 1752.6, mesh_mm = 690.7, scale = 2.537426,
			x = 0.426, z = -0.684, display_scale = 0.245, spot_offset = cabinet_spot
		},
		{
			name = "Atari 800 XL", scene = "atari_800_xl",
			width_mm = 376, mesh_mm = 376, scale = 1.000000,
			x = -0.012, z = 0.181
		},
		{
			name = "Atari VCS 2600", scene = "atari_vcs_2600", launcher = true,
			width_mm = 346.1, mesh_mm = 344.7, scale = 1.004062,
			x = 0.038, z = -0.155,
			tv = {node = "tv_vintage", scale = 0.8565, console_z = 0.14}
		},
		{
			name = "Commodore 64", scene = "commodore_64", launcher = true,
			width_mm = 404, mesh_mm = 404, scale = 1.000000,
			x = -0.017, z = 0.006
		},
		{
			name = "Commodore Amiga", scene = "commodore_amiga_500", folder = "amiga", launcher = true,
			width_mm = 474, mesh_mm = 461.8, scale = 1.026418,
			x = -0.049, z = 0.463
		},
		{
			name = "Commodore Amiga CD32", scene = "commodore_amiga_cd32",
			width_mm = 311, mesh_mm = 310, scale = 1.003226,
			x = -0.014, z = 0.154
		},
		{
			name = "NEC PC-FX", scene = "nec_pcfx", launcher = true,
			width_mm = 132, mesh_mm = 142.8, scale = 0.924370,
			x = 0.029, z = -0.038,
			tv = {node = "tv_medium_size", scale = 0.46, console_x = -0.15}
		},
		{
			name = "Nintendo NES", scene = "nintendo_nes", launcher = true,
			width_mm = 256, mesh_mm = 256, scale = 1.000000,
			x = -0.003, z = 0.105
		},
		{
			name = "SNK Neo Geo MVS", title = "SNK\nNeo Geo\nMVS", scene = "snk_neo_geo_mvs",
			height_mm = 1447.8, mesh_mm = 1853.1, scale = 0.781285,
			x = 0.405, z = -0.644, display_scale = 0.293, spot_offset = cabinet_spot
		},
		{
			name = "Sega Dreamcast", scene = "sega_dreamcast", launcher = true,
			width_mm = 190, mesh_mm = 190, scale = 1.000000,
			x = 0.017, z = 0.083,
			tv = {node = "tv_medium_size", scale = 1.0705}
		},
		{
			name = "Sega Master System", scene = "sega_master_system", launcher = true,
			width_mm = 365, mesh_mm = 368, scale = 0.991848,
			x = -0.031, z = 0.168,
			tv = {node = "tv_medium_size", scale = 0.902}
		},
		{
			name = "Sega Mega Drive", scene = "sega_megadrive", folder = "sega_megadrive", launcher = true,
			width_mm = 220, mesh_mm = 220, scale = 1.000000,
			x = -0.013, z = 0.200
		},
		{
			name = "Sharp X68000", scene = "sharp_x68000",
			width_mm = 155, mesh_mm = 150.1, scale = 1.032645,
			x = 0.068, z = 0.040
		},
		{
			name = "Sinclair ZX Spectrum 128K", scene = "sinclair_zx_spectrum_128k",
			width_mm = 344, mesh_mm = 342.9, scale = 1.003208,
			x = 0.006, z = 0.138,
			tv = {node = "tv_medium_size", scale = 0.963}
		},
		{
			name = "Super Nintendo", scene = "nintendo_snes", launcher = true,
			width_mm = 200, mesh_mm = 203.1, scale = 0.984737,
			x = -0.051, z = 0.053,
			tv = {node = "tv_medium_size", scale = 0.54, console_z = 0.08}
		},
		{
			name = "Tandy TRS-80 III", scene = "tandy_trs_80", folder = "tandy_trs_80",
			width_mm = 490, mesh_mm = 477.2, scale = 1.026823,
			x = -0.007, z = 0.200
		}
	}
	for _, machine in ipairs(machines) do
		-- Preserve existing library paths. New platforms use their scene ID.
		machine.folder = machine.folder or machine.scene
	end
	return machines
end

function M.preflight(p, machines)
	local errors, warnings = {}, {}
	for _, asset in ipairs({
		"background.scn", "core/shader/font.fsb", "core/shader/font.vsb", "core/shader/openpbr.hps",
		"core/shader/openpbr_var-0_pipe-forward-cfg-0.fsb", "core/shader/splash.fsb", "core/shader/splash.vsb",
		"core/shader/library.fsb", "core/shader/library.vsb", "fonts/ROBOTO-MEDIUMITALIC.TTF",
		"core/shader/fade.fsb", "core/shader/fade.vsb",
		"fonts/ROBOTO-THIN.TTF", "fonts/ROBOTO-MEDIUM.TTF", "fonts/ROBOTO-BLACK.TTF", "fonts/ROBOTO-LIGHT.TTF",
		"fonts/IBMPlexMono-SemiBold.ttf", "fonts/MaterialIcons-Regular.ttf"
	}) do
		if not hg.IsFile(p.assets .. "/" .. asset) then
			errors[#errors + 1] = "Missing compiled asset " .. asset
		end
	end
	local function optional(path)
		if not hg.IsFile(path) then
			warnings[#warnings + 1] = "Missing " .. path
		end
	end
	for _, machine in ipairs(machines) do
		if machine.folder then
			local path = p.roms .. machine.folder
			if not hg.IsDir(path) and not hg.MkTree(path) then
				errors[#errors + 1] = "Cannot create " .. path
			end
		end
		if machine.scene then
			optional(p.assets .. "/machines/" .. machine.scene .. ".scn")
		end
	end
	optional(p.xml)
	optional(p.emulators .. "applewin/AppleWin-x64.exe")
	optional(p.emulators .. "stella/Stella.exe")
	optional(p.emulators .. "stella/SDL2.dll")
	optional(p.emulators .. c64.directory .. "/x64sc.exe")
	optional(p.emulators .. "flycast/flycast.exe")
	optional(p.emulators .. "mednafen/mednafen.exe")
	optional(p.emulators .. "mame/mame.exe")
	optional(p.emulators .. "punes/punes64.exe")
	optional(p.emulators .. "punes/nes20db.xml")
	optional(p.emulators .. "blastem/blastem.exe")
	optional(p.emulators .. "bsnes/bsnes.exe")
	optional(p.emulators .. "bsnes/settings.bml")
	optional(p.emulators .. "gearsystem/Gearsystem.exe")
	optional(p.emulators .. "gearsystem/SDL3.dll")
	optional(p.emulators .. "winuae/winuae64.exe")
	optional(commands.kickstart(p))
	optional(p.emulators .. "caprice/cap32.exe")
	optional(p.emulators .. "caprice/cap32.cfg")
	return errors, warnings
end

function M.title(file)
	local title = file:gsub("%.[%w]+$", "")
	title = title:gsub("%s*%([Dd][Ii][Ss][Kk]%s+%d+%s+[Oo][Ff]%s+%d+%)$", "")
	if not title:find(" ") then
		title = title:gsub("[-_]", " "):gsub("^%l", string.upper)
	end
	return title
end

local function sort_key(title)
	return (title:lower():gsub("%d+", function(n)
		n = n:gsub("^0+", "")
		return ("%04d%s"):format(#n, n)
	end))
end

-- Compare adjacent Amiga disk names using the original edit distance threshold.
local function same_set(a, b)
	if math.abs(#a - #b) > 2 then
		return false
	end
	local row = {}
	for j = 0, #b do
		row[j] = j
	end
	for i = 1, #a do
		local previous = row[0]
		row[0] = i
		for j = 1, #b do
			local substitution = previous + (a:byte(i) == b:byte(j) and 0 or 1)
			previous, row[j] = row[j], math.min(row[j] + 1, row[j - 1] + 1, substitution)
		end
	end
	return row[#b] <= 2
end

local function local_entries(p, key)
	local entries = {}
	local mode = media.platforms[key] and media.platforms[key].cartridge
	local files = paths.files(p.roms .. key)
	if key == "commodore_64" then
		for _, set in ipairs(c64.local_sets(files)) do
			table.insert(entries, {title = M.title(set[1]), filename = set})
		end
	elseif key == "mame" and #files > 0 then
		if not hg.IsFile(p.xml) then
			return entries
		end
		local ok, titles, years = pcall(native.mame_titles, p.xml)
		if not ok then
			print("MAME XML", titles)
			return entries
		end
		for _, file in ipairs(files) do
			local id = file:lower():gsub("%.[^.]+$", "")
			local title = titles[id]
			if title then
				table.insert(entries, {title = title, year = years and years[id], filename = {file}})
			end
		end
	else
		for _, file in ipairs(files) do
			local last = entries[#entries]
			if key == "amiga" and last and same_set(last.filename[1], file) then
				table.insert(last.filename, file)
			elseif key == "apple_2" then
				if last and apple2.pair(last.filename[1], file) then
					last.filename[2] = file
				elseif apple2.supports(file) then
					table.insert(entries, {title = M.title(file), filename = {file}})
				end
			elseif key == "sega_dreamcast" or key == "nec_pcfx" then
				local disc = key == "nec_pcfx" and pcfx or dreamcast
				if disc.supports(file) then
					table.insert(entries, {title = M.title(file), filename = {file}})
				end
			elseif not mode or cartridge.supports(mode, file) then
				table.insert(entries, {title = M.title(file), filename = {file}})
			end
		end
	end
	return entries
end

-- Keep the carousel order independent of the F10 download ranking.
function M.sort(machine, mode)
	machine.sort_mode = mode
	local keys = {}
	for _, entry in ipairs(machine.entries) do
		local date = entry.released or entry.year or ""
		local votes = entry.voteup or -1
		local first, second = votes, date
		if mode == "newest" then first, second = date, votes end
		keys[entry] = {first, second, sort_key(entry.title)}
	end
	table.sort(machine.entries, function(a, b)
		local x, y = keys[a], keys[b]
		if x[1] ~= y[1] then return x[1] > y[1] end
		if x[2] ~= y[2] then return x[2] > y[2] end
		if x[3] ~= y[3] then return x[3] < y[3] end
		return a.filename[1] < b.filename[1]
	end)
	machine.default_selection = 1
	for i, entry in ipairs(machine.entries) do
		if entry.source == "pouet" then
			machine.default_selection = i
			break
		end
	end
end

function M.load(p, machines, manifest)
	local counts = {}
	for _, machine in ipairs(machines) do
		local key = machine.folder
		local entries = key and local_entries(p, key) or {}
		if media.platforms[key] then
			counts[key] = 0
			for _, entry in ipairs(manifest.platforms[key] or {}) do
				local file = type(entry.filename) == "table" and entry.filename[1]
				local path = paths.media_path(p.roms .. key, file)
				local playable = not media.requires_media(key) or media.prepared(key, entry)
				if playable and path and hg.IsFile(path) and type(entry.title) == "string" then
					table.insert(entries, entry)
					counts[key] = counts[key] + 1
				end
			end
		end
		for _, entry in ipairs(entries) do
			entry.year = media.year(entry.year)
			entry.party_place = media.placing(entry.party_place)
			entry.voteup = math.tointeger(entry.voteup)
			entry.released = media.year(entry.released) and tostring(entry.released)
		end
		machine.entries = entries
		M.sort(machine, machine.sort_mode or "votes")
		print(("%s: %d titles"):format(machine.name, #entries))
	end
	return counts
end

function M.wrap(index, length)
	return length == 0 and 1 or (index - 1) % length + 1
end

return M
