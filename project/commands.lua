local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local arcade = require("arcade")
local sega = require("sega")
local snes = require("snes")
local nes = require("nes")
local vcs = require("vcs")
local apple2 = require("apple2")
local c64 = require("c64")
local dreamcast = require("dreamcast")
local pcfx = require("pcfx")
local cpc = require("cpc")
local M = {}

function M.kickstart(p)
	local roms = p.emulators .. "winuae/roms/"
	local expected = roms .. "firmware.file"
	if hg.IsFile(expected) then
		return expected
	end
	local best
	for _, name in ipairs(paths.files(roms)) do
		local lower = name:lower()
		if lower:match("%.rom$") and (lower:match("^kick13") or
			(lower:find("kickstart") and (lower:find("1%.3") or lower:find("34%.?0*5")))) then
			if not best or #name < #best then
				best = name
			end
		end
	end
	return best and (roms .. best) or expected
end

local function required(file)
	if not file or not hg.IsFile(file) then
		error("Missing file: " .. (file or "invalid media path"), 0)
	end
	return file
end

local amiga_settings = {
	"gfx_fullscreen_amiga=fullwindow", "gfx_fullscreen_picasso=fullwindow",
	"chipset=ecs_agnus", "chipmem_size=2", "bogomem_size=4",
	"cpu_speed=real", "cpu_multiplier=4", "cpu_cycle_exact=true", "cpu_memory_cycle_exact=true",
	"blitter_cycle_exact=true", "cycle_exact=true"
}

function M.build(p, key, files, prod_id)
	if not files or not files[1] then
		error("No media selected", 0)
	end
	local roms = p.roms .. key
	local disk = required(paths.media_path(roms, files[1]))
	if key == "amiga" then
		local dir = p.emulators .. "winuae"
		local args = {required(dir .. "/winuae64.exe"), "-G", "-r", required(M.kickstart(p))}
		for _, setting in ipairs(amiga_settings) do
			table.insert(args, "-s")
			table.insert(args, setting)
		end
		for i = 1, math.min(4, #files) do
			table.insert(args, "-" .. (i - 1))
			table.insert(args, required(paths.media_path(roms, files[i])))
		end
		return args, dir
	elseif key == "apple_2" then
		local dir = p.emulators .. "applewin"
		local exe = required(dir .. "/AppleWin-x64.exe")
		local second = files[2] and required(paths.media_path(roms, files[2]))
		return apple2.arguments(p, exe, disk, second, prod_id), dir
	elseif key == "commodore_64" then
		local dir = p.emulators .. c64.directory
		local exe = required(dir .. "/x64sc.exe")
		local images = {disk}
		for i = 2, #files do images[i] = required(paths.media_path(roms, files[i])) end
		return c64.arguments(p, exe, images), dir
	elseif key == "nec_pcfx" then
		local dir = p.emulators .. "mednafen"
		local exe = required(dir .. "/mednafen.exe")
		local bios, reason = pcfx.bios(p)
		if not bios then error(reason, 0) end
		local cue, message = pcfx.prepare(disk, p.cache .. key)
		if not cue then error(message, 0) end
		return {exe, "-force_module", "pcfx", "-pcfx.bios", bios, "-video.fs", "1",
			"-pcfx.stretch", "aspect", cue}, dir
	elseif key == "sega_dreamcast" then
		local dir = p.emulators .. "flycast"
		local exe = required(dir .. "/flycast.exe")
		local image, message = dreamcast.prepare(disk, p.cache .. key, prod_id)
		if not image then error(message, 0) end
		return dreamcast.arguments(exe, image, prod_id), dir
	elseif media.platforms[key] and media.platforms[key].cartridge then
		local rom, message = media.prepare(key, disk, p.cache .. key)
		if not rom then error(message, 0) end
		if key == "atari_vcs_2600" then
			local dir = p.emulators .. "stella"
			local exe = required(dir .. "/Stella.exe")
			required(dir .. "/SDL2.dll")
			return vcs.arguments(p, exe, rom), dir
		elseif key == "nintendo_nes" then
			local dir = p.emulators .. "punes"
			local exe = required(dir .. "/punes64.exe")
			return nes.arguments(exe, rom, prod_id), dir
		elseif key == "nintendo_snes" then
			local dir = p.emulators .. "bsnes"
			local exe = required(dir .. "/bsnes.exe")
			local profile = p.home .. "/bsnes.bml"
			if not hg.IsFile(profile) then
				native.write(profile, native.read(required(dir .. "/settings.bml")))
			end
			return {exe, "--fullscreen", "--settings=" .. profile, snes.argument(rom)}, dir
		elseif key == "sega_master_system" then
			local dir = p.emulators .. "gearsystem"
			local exe = required(dir .. "/Gearsystem.exe")
			required(dir .. "/SDL3.dll")
			sega.configure_sms(dir)
			return {exe, "--portable", "--fullscreen", rom}, dir
		end
		local dir = p.emulators .. "blastem"
		local args = {required(dir .. "/blastem.exe"), "-m", "gen"}
		if not sega.blastem_fullscreen(dir, native.env("LOCALAPPDATA")) then
			args[#args + 1] = "-f"
		end
		args[#args + 1] = rom
		return args, dir
	elseif key == "mame" then
		local dir = p.emulators .. "mame"
		local folder, name = disk:match("^(.*)/([^/]+)$")
		return {required(dir .. "/mame.exe"), "-rompath", folder, "-nowindow", "-noswitchres",
			name:gsub("%.[^.]+$", ""):lower()}, dir
	elseif key == "amstrad_cpc" then
		local dir = p.emulators .. "caprice"
		local exe = required(dir .. "/cap32.exe")
		local prepared, message = media.prepare(key, disk, p.cache .. "cpc")
		if not prepared then
			error(message, 0)
		end
		local plus = media.ext(prepared) == "cpr"
		local cfg = dir .. (plus and "/cap32_6128plus.cfg" or "/cap32.cfg")
		if plus and not hg.IsFile(cfg) then
			local base = native.read(required(dir .. "/cap32.cfg"))
			local updated, count = base:gsub("(\nmodel=)%d+", "%13", 1)
			if count ~= 1 then
				error("Missing Caprice32 Plus configuration", 0)
			end
			cfg = p.cache .. "cap32_6128plus.cfg"
			native.write(cfg, updated)
		end
		local args = {exe, "--cfg_file=" .. required(cfg)}
		if not plus then
			args[3] = "--autocmd"
			args[4] = cpc.loader(dir, prepared, files[1])
		end
		table.insert(args, "--override=video.scr_window=0")
		table.insert(args, prepared)
		return args, dir
	end
	error("No launcher for this machine", 0)
end

function M.unavailable(p, machine, entry)
	if not machine.launcher then
		return "No launcher for this machine"
	elseif not entry then
		return "No media selected"
	elseif machine.folder == "mame" and entry.source == "pouet" then
		return arcade.refresh(p, entry)
	elseif machine.folder == "nec_pcfx" then
		return pcfx.refresh(p, entry)
	elseif machine.folder == "commodore_64" and not hg.IsFile(p.emulators .. c64.directory .. "/x64sc.exe") then
		return "Install VICE via Setup or bin/emulators/vice/install.ps1"
	elseif entry.launchable == false then
		return entry.launch and entry.launch.status or "Media not prepared"
	end
end

function M.start(p, machine, entry)
	local reason = M.unavailable(p, machine, entry)
	if reason then
		return nil, reason
	end
	local ok, result = pcall(function()
		local args, dir = M.build(p, machine.folder, entry.filename, entry.id)
		print("Launching", args[1], args[#args])
		return native.spawn_emulator(args, dir)
	end)
	if ok then
		return result
	end
	return nil, result
end

return M
