local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local commands = require("commands")
local M = {}

function M.machines()
	return {
		{name = "Amstrad CPC 464", scene = "amstrad_cpc_464", folder = "amstrad_cpc", launcher = true},
		{name = "Apple //e", scene = "apple_2_e", folder = "apple_2"},
		{name = "Arcade", scene = "arcade", folder = "mame", launcher = true},
		{name = "Atari 800 XL", scene = "atari_800_xl"},
		{name = "Atari VCS 2600", scene = "atari_vcs_2600"},
		{name = "Commodore 64", scene = "commodore_64"},
		{name = "Commodore Amiga", scene = "commodore_amiga_500", folder = "amiga", launcher = true},
		{name = "Commodore Amiga CD32", scene = "commodore_amiga_cd32"},
		{name = "Nec PC/FX", scene = "nec_pcfx"},
		{name = "Nintendo NES", scene = "nintendo_nes"},
		{name = "Sega Dreamcast", scene = "sega_dreamcast"},
		{name = "Sega Master System", scene = "sega_master_system"},
		{name = "Sega Mega Drive", scene = "sega_megadrive"},
		{name = "Sharp X68000", scene = "sharp_x68000"},
		{name = "Sinclair ZX Spectrum 128K", scene = "sinclair_zx_spectrum_128k"},
		{name = "Super Nintendo", scene = "nintendo_snes"},
		{name = "Tandy TRS-80 III", scene = "tandy_trs_80", folder = "tandy_trs_80"}
	}
end

function M.preflight(p, machines)
	local errors, warnings = {}, {}
	for _, asset in ipairs({
		"background.scn", "core/shader/font.fsb", "core/shader/font.vsb", "core/shader/openpbr.hps",
		"core/shader/openpbr_var-0_pipe-forward-cfg-0.fsb", "core/shader/splash.fsb", "core/shader/splash.vsb",
		"core/shader/library.fsb", "core/shader/library.vsb", "fonts/ROBOTO-MEDIUMITALIC.TTF",
		"core/shader/fade.fsb", "core/shader/fade.vsb",
		"fonts/ROBOTO-THIN.TTF", "fonts/ROBOTO-MEDIUM.TTF", "fonts/ROBOTO-BLACK.TTF", "fonts/ROBOTO-LIGHT.TTF"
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
	optional(p.emulators .. "mame/mame.exe")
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
	local files = paths.files(p.roms .. key)
	if key == "mame" and #files > 0 then
		if not hg.IsFile(p.xml) then
			return entries
		end
		local ok, titles = pcall(native.mame_titles, p.xml)
		if not ok then
			print("MAME XML", titles)
			return entries
		end
		for _, file in ipairs(files) do
			local title = titles[file:lower():gsub("%.[^.]+$", "")]
			if title then
				table.insert(entries, {title = title, filename = {file}})
			end
		end
	else
		for _, file in ipairs(files) do
			local last = entries[#entries]
			if key == "amiga" and last and same_set(last.filename[1], file) then
				table.insert(last.filename, file)
			else
				table.insert(entries, {title = M.title(file), filename = {file}})
			end
		end
	end
	return entries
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
				if path and hg.IsFile(path) and type(entry.title) == "string" then
					table.insert(entries, entry)
					counts[key] = counts[key] + 1
				end
			end
		end
		local sort_keys = {}
		for _, entry in ipairs(entries) do
			sort_keys[entry] = sort_key(entry.title)
		end
		table.sort(entries, function(a, b)
			if sort_keys[a] == sort_keys[b] then
				return a.filename[1] < b.filename[1]
			end
			return sort_keys[a] < sort_keys[b]
		end)
		machine.entries = entries
		print(("%s: %d titles"):format(machine.name, #entries))
	end
	return counts
end

function M.wrap(index, length)
	return length == 0 and 1 or (index - 1) % length + 1
end

return M
