local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local settings = require("settings")
local pouet = require("pouet")
local arcade = require("arcade")

local Menu = {}
Menu.__index = Menu
local platforms = {"both", "all", table.unpack(pouet.all)}
local singles = {
	mame = {title = arcade.rules["94113"].title, emulator = "MAME 0.277+"},
	nec_pcfx = {title = "PCNICCC-FX", emulator = "Mednafen 1.32.1"}
}

function Menu.new(p, offline)
	local self = setmetatable({p = p, offline = offline, row = 1, elapsed = 0, held = 0,
		config = settings.load(p).pouet}, Menu)
	self:refresh()
	return self
end

function Menu:refresh()
	local info = pouet.current(self.p)
	local y, m, d
	if info then y, m, d = info.filename:match("(%d%d%d%d)(%d%d)(%d%d)%.json") end
	self.date = y and (y .. "-" .. m .. "-" .. d) or "No local dump"
end

function Menu:platform_hint()
	local key = self.config.platform
	if key == "mame" then return "Place arkanoid.zip or cruisin5.zip in roms/mame." end
	if key == "atari_vcs_2600" then return "Stella   F1 Select     F2 Reset     Arrows to move     Space to fire" end
	if key == "commodore_64" then return "VICE   Alt+N for the next disk, Shift+Alt+N for the previous one." end
	if key == "nec_pcfx" then return "Place pcfx.rom in roms/nec_pcfx. Enter maps to Run." end
	if key == "all" then
		return ("Up to %d productions on each of %d machines."):format(self.config.limit, #pouet.all)
	end
	if key == "both" then return "Update the CPC and Amiga OCS/ECS libraries together." end
	if not pouet.launchers[key] then return "Download and browse only. No emulator configured." end
	return "Download and prepare compatible media for the emulator."
end

function Menu:rows()
	local cfg = self.config
	local batch = cfg.platform == "both" or cfg.platform == "all"
	local rows = {
		{"Update Pouët dump", self.date},
		{"Platform", pouet.labels[cfg.platform]},
		{"Ranking", cfg.ranking == "party" and "Party top 4" or "Most thumbs up"},
		{batch and "Productions per platform" or "Productions", tostring(cfg.limit)},
		{"Download / resume", "Enter"}
	}
	local single = singles[cfg.platform]
	if single then
		rows[3] = {"Production", single.title}
		rows[4] = {"Emulator", single.emulator}
	end
	return rows
end

function Menu:change(step)
	local cfg = self.config
	if self.row == 2 then
		for i, value in ipairs(platforms) do
			if value == cfg.platform then
				cfg.platform = platforms[(i - 1 + step) % #platforms + 1]
				break
			end
		end
	elseif singles[cfg.platform] then
		return
	elseif self.row == 3 then
		cfg.ranking = cfg.ranking == "party" and "thumbs" or "party"
	elseif self.row == 4 then
		cfg.limit = math.min(999, math.max(1, cfg.limit + step))
	else
		return
	end
	self.dirty, self.message = true, nil
end

function Menu:save()
	if not self.dirty then return end
	local ok, err = pcall(settings.save_pouet, self.p, self.config)
	if ok then
		self.dirty = false
	else
		print("Saving Pouet settings", err)
		self.message = "Cannot save owl-arcade.ini"
	end
end

function Menu:start()
	if self.offline then
		self.message = "Offline mode is enabled"
		return
	end
	self:save()
	local p, cfg = self.p, self.config
	local lua = p.installed and p.root .. "/lua.exe" or paths.absolute(arg[-1])
	local args = {lua, p.project .. "/main.lua", "--fetch", "--progress"}
	if self.row == 1 then
		args[#args + 1] = "--dump-only"
	else
		args[#args + 1] = "--resume"
		if not singles[cfg.platform] then
			args[#args + 1] = "--ranking"
			args[#args + 1] = cfg.ranking
			args[#args + 1] = "--limit"
			args[#args + 1] = tostring(cfg.limit)
		end
		if cfg.platform ~= "both" then
			args[#args + 1] = "--platform"
			args[#args + 1] = cfg.platform
		end
	end
	-- Only one job owns the library. Keep pumping the window while Lua waits for it.
	self.status = {phase = "Preparing"}
	local ok, result = pcall(function()
		native.write(p.progress, native.encode(self.status))
		return native.spawn(args, p.root, true)
	end)
	if ok then
		self.worker, self.message, self.read_delay = result, nil, 0
	else
		print("Starting Pouet download", result)
		self.message = "Cannot start download"
	end
end

function Menu:poll(dt)
	local code = native.poll(self.worker)
	self.read_delay = self.read_delay - dt
	if self.read_delay <= 0 or code then
		local ok, state = pcall(function() return native.decode(native.read(self.p.progress)) end)
		if ok then self.status = state end
		self.read_delay = 0.1
	end
	if not code then return end
	self.worker = nil
	self:refresh()
	local state = self.status
	if self.cancelling then
		self.message = "Cancelled. Saved files kept."
	elseif code ~= 0 then
		self.message = "Update failed. See last-error.log"
	elseif state.notice and self.config.platform == "mame" then
		self.message = state.notice
	elseif state.pcfx_notice and self.config.platform == "nec_pcfx" then
		self.message = state.pcfx_notice
	elseif state.total == 0 then
		self.message = not singles[self.config.platform] and self.config.ranking == "party" and "No top 4 results. Try Most thumbs up."
			or "No matching production. Update the Pouët dump."
	elseif state.done then
		self.message = ("%d / %d saved   ·   %d ready   ·   %d unavailable"):format(
			state.done, state.total, state.ready, state.failed)
		if state.notice then self.message = self.message .. "   ·   Check MAME ROMs" end
		if state.pcfx_notice then self.message = self.message .. "   ·   Check PC-FX BIOS" end
	else
		self.message = "Database up to date"
		self.row = 2
	end
	self.cancelling = nil
	return "reload"
end

function Menu:update(keyboard, dt)
	self.elapsed = self.elapsed + dt
	local back = keyboard:Pressed(hg.K_Escape) or keyboard:Pressed(hg.K_F10)
	if self.worker then
		if back and not self.cancelling then
			native.cancel_worker(self.worker)
			self.cancelling = true
		end
		return self:poll(dt)
	elseif back then
		self:save()
		return "close"
	end

	local move = keyboard:Pressed(hg.K_Up) and -1 or keyboard:Pressed(hg.K_Down) and 1 or 0
	if move ~= 0 then
		self.row = (self.row - 1 + move) % 5 + 1
		if singles[self.config.platform] and (self.row == 3 or self.row == 4) then
			self.row = move > 0 and 5 or 2
		end
		self.message = nil
	end
	local step = keyboard:Down(hg.K_Right) and 1 or keyboard:Down(hg.K_Left) and -1 or 0
	if step == 0 then
		self.held, self.repeat_in = 0, nil
	elseif keyboard:Pressed(hg.K_Left) or keyboard:Pressed(hg.K_Right) then
		self:change(step)
		self.held, self.repeat_in = 0, 0.32
	elseif (self.row == 2 or self.row == 4) and self.repeat_in then
		self.held, self.repeat_in = self.held + dt, self.repeat_in - dt
		if self.repeat_in <= 0 then
			self:change(step * (self.row == 4 and self.held > 1.5 and 10 or 1))
			self.repeat_in = self.row == 2 and 0.16 or 0.07
		end
	end
	if keyboard:Pressed(hg.K_Return) or keyboard:Pressed(hg.K_Enter) then
		if self.row == 1 or self.row == 5 then self:start() else self:change(1) end
	end
end

return Menu
