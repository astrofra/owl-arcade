local project = LAUNCHER_DATA_DIR or arg[0]:match("^(.*)[/\\]") or "."
package.path = project .. "/?.lua;" .. package.path

local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local catalog = require("catalog")
local commands = require("commands")
local pouet = require("pouet")
local View = require("view")
local p = paths.new(project)

local function arguments()
	local options = {offline = native.env("OWL_ARCADE_OFFLINE") == "1"}
	if native.env("OWL_ARCADE_SMOKE") == "1" then
		options.smoke, options.offline = true, true
	end
	local i = 1
	while i <= #arg do
		local flag = arg[i]
		if flag == "--fetch" then
			options.fetch = true
		elseif flag == "--metadata-only" then
			options.metadata = true
		elseif flag == "--offline" then
			options.offline = true
		elseif flag == "--smoke" then
			options.smoke, options.offline = true, true
		elseif flag == "--platform" or flag == "--limit" or flag == "--dump" then
			i = i + 1
			local value = assert(arg[i], "missing value for " .. flag)
			if flag == "--platform" then
				options.keys = options.keys or {}
				table.insert(options.keys, value)
			elseif flag == "--limit" then
				options.limit = assert(tonumber(value), "invalid limit")
			else
				options.dump = value
			end
		else
			error("unknown option " .. flag)
		end
		i = i + 1
	end
	return options
end

local function refresh(counts)
	local lua = p.installed and p.root .. "/lua.exe" or paths.absolute(arg[-1])
	local args = {lua, p.project .. "/main.lua", "--fetch"}
	for key, count in pairs(counts) do
		if count < pouet.limit then
			table.insert(args, "--platform")
			table.insert(args, key)
		end
	end
	if #args > 3 then
		local ok, worker = pcall(native.spawn, args, p.root, true)
		if ok then
			return worker
		end
		print("Cannot start Pouet refresh", worker)
	end
end

local function run(view, machines, options, worker)
	local current, selection, held, delay = 1, 1, 0, 0
	local active, message, ready
	local keyboard = view.keyboard
	local function select_machine(step)
		current = catalog.wrap(current + step, #machines)
		selection, held, ready = 1, 0, false
		local loaded = view:select(machines[current], step)
		if options.smoke and not loaded then
			error("Cannot load " .. machines[current].name)
		end
	end
	select_machine(0)
	view:loading(1)
	hg.TickClock() -- Start timing the logo after the first machine has loaded.

	local tick, smoke_frames = 0, 16
	while hg.IsWindowOpen(view.win) do
		keyboard:Update()
		if keyboard:Pressed(hg.K_Escape) then
			break
		end
		local launch = keyboard:Pressed(hg.K_Space)
		if not options.smoke and view.splash and (launch or keyboard:Down(hg.K_Left) or keyboard:Down(hg.K_Right)
			or keyboard:Down(hg.K_Up) or keyboard:Down(hg.K_Down)) then
			view:skip_intro()
			launch = false
		end
		local dt = math.min(0.1, hg.time_to_sec_f(hg.TickClock()))
		if active and native.poll(active) then
			active = nil
		end
		if worker then
			local status = native.poll(worker)
			if status then
				worker = nil
				message = status == 0 and "Pouet library updated" or "Pouet unavailable - using local files"
				delay = 4
				catalog.load(p, machines, pouet.load(p))
			end
		end

		if options.smoke then
			-- Exercise the full intro and camera transitions with a fixed time step.
			dt = 0.25
			if tick > 0 and tick % smoke_frames == 0 then
				assert(ready and not view.splash, "Carousel transition did not finish")
				select_machine(1)
			end
		elseif not active then
			if keyboard:Pressed(hg.K_Right) then
				select_machine(1)
			elseif keyboard:Pressed(hg.K_Left) then
				select_machine(-1)
			end
			local step = keyboard:Down(hg.K_Up) and -1 or keyboard:Down(hg.K_Down) and 1 or 0
			if step == 0 then
				held = 0
			elseif held <= 0 or keyboard:Pressed(hg.K_Up) or keyboard:Pressed(hg.K_Down) then
				selection = selection + step
				view:scroll(step)
				held = held == 0 and 0.3 or 0.065
			else
				held = held - dt
			end
		end

		local machine = machines[current]
		selection = catalog.wrap(selection, #machine.entries)
		if not options.smoke and not active and ready and launch then
			active, message = commands.start(p, machine, machine.entries[selection])
			delay = 4
			if message then
				print(message)
			end
		end
		delay = delay - dt
		local status = active and "Emulator running - close it to return to Owl Arcade"
			or (delay > 0 and message) or (worker and "Updating Pouet library...")
		ready = view:draw(machine, selection, status, dt)
		tick = tick + 1
		if options.smoke and tick >= #machines * smoke_frames + 3 then
			print("Smoke OK", #machines, "machines", tick, "frames")
			return
		end
	end
	if options.smoke then
		error("Smoke test interrupted")
	end
end

local function main()
	local options = arguments()
	if options.fetch then
		pouet.update(p, options)
		return
	end

	local machines = catalog.machines()
	local errors, warnings = catalog.preflight(p, machines)
	for _, warning in ipairs(warnings) do
		print("[preflight]", warning)
	end
	if #errors > 0 then
		error(table.concat(errors, "\n") .. "\nRun 1-compile_resources.bat or reinstall Owl Arcade.")
	end
	local view = View.open(p)
	local ok, err = xpcall(function()
		local counts = catalog.load(p, machines, pouet.load(p))
		view:loading(0.90)
		local worker
		if not options.offline then
			worker = refresh(counts)
		end
		run(view, machines, options, worker)
	end, debug.traceback)
	view:close()
	if not ok then
		error(err, 0)
	end
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
	pcall(native.write, p.home .. "/last-error.log", err)
	error(err, 0)
end
