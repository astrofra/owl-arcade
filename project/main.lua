local project = LAUNCHER_DATA_DIR or arg[0]:match("^(.*)[/\\]") or "."
package.path = project .. "/?.lua;" .. package.path

local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local catalog = require("catalog")
local emulator = require("emulator")
local pouet = require("pouet")
local View = require("view")
local LibraryMenu = require("library_menu")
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
		elseif flag == "--dump-only" then
			options.dump_only = true
		elseif flag == "--resume" then
			options.resume = true
		elseif flag == "--progress" then
			options.progress = function(state)
				native.write(p.progress, native.encode(state))
			end
		elseif flag == "--metadata-only" then
			options.metadata = true
		elseif flag == "--offline" then
			options.offline = true
		elseif flag == "--smoke" then
			options.smoke, options.offline = true, true
		elseif flag == "--platform" or flag == "--limit" or flag == "--dump" or flag == "--ranking" then
			i = i + 1
			local value = assert(arg[i], "missing value for " .. flag)
			if flag == "--platform" then
				options.keys = options.keys or {}
				table.insert(options.keys, value)
			elseif flag == "--ranking" then
				options.ranking = value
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

local function open_library(view, machines, offline)
	view.preview:stop()
	view:skip_intro()
	local menu = LibraryMenu.new(p, offline)
	while hg.IsWindowOpen(view.win) do
		local dt = math.min(0.1, hg.time_to_sec_f(hg.TickClock()))
		view:draw_library(menu, dt)
		view.keyboard:Update()
		if view:quit_requested() then
			menu:save()
			return "quit"
		end
		local action = menu:update(view.keyboard, dt)
		if action == "reload" then
			catalog.load(p, machines, pouet.load(p))
		elseif action == "close" then
			return
		end
	end
end

local function run(view, machines, options)
	local current, selection, held, delay = 1, 1, 0, 0
	local message, ready
	local keyboard = view.keyboard
	local position, rotation, fov, forward, light_position, light_rotation
	if options.smoke then
		position = view.camera:GetTransform():GetPos()
		rotation = view.camera:GetTransform():GetRot()
		fov = view.camera:GetCamera():GetFov()
		forward = hg.GetZ(hg.RotationMat3(rotation))
		light_position, light_rotation = view.spot:GetPos(), view.spot:GetRot()
	end
	local function select_machine(step)
		current = catalog.wrap(current + step, #machines)
		selection, held, ready = machines[current].default_selection, 0, false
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
		if view:quit_requested() then
			break
		end
		if not options.smoke and keyboard:Pressed(hg.K_F10) then
			local list = machines[current].entries
			local entry = list[selection]
			if open_library(view, machines, options.offline) == "quit" or not hg.IsWindowOpen(view.win) then break end
			selection = machines[current].default_selection
			if entry then
				for i, item in ipairs(machines[current].entries) do
					if item.filename[1] == entry.filename[1] then selection = i break end
				end
			end
			held, delay = 0, 0
		end
		local launch = keyboard:Pressed(hg.K_Return) or keyboard:Pressed(hg.K_Enter)
		local sort = keyboard:Pressed(hg.K_Space)
		if not options.smoke and view.splash and (launch or sort or keyboard:Down(hg.K_Left) or keyboard:Down(hg.K_Right)
			or keyboard:Down(hg.K_Up) or keyboard:Down(hg.K_Down)) then
			view:skip_intro()
			launch, sort = false, false
		end
		local dt = math.min(0.1, hg.time_to_sec_f(hg.TickClock()))
		if options.smoke then
			-- Exercise the full intro and carousel transitions with a fixed time step.
			dt = 0.25
			if tick > 0 and tick % smoke_frames == 0 then
				assert(ready and not view.splash, "Carousel transition did not finish")
				select_machine(1)
			end
		else
			if sort then
				local mode = machines[current].sort_mode == "votes" and "newest" or "votes"
				for _, machine in ipairs(machines) do catalog.sort(machine, mode) end
				selection, held, delay = machines[current].default_selection, 0, 0
				view.list_age, view.row_shift = 0, 0
				launch = false
			elseif keyboard:Pressed(hg.K_Right) then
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
		if not options.smoke and ready and launch then
			message = emulator.play(view, p, machine, selection)
			if not hg.IsWindowOpen(view.win) then break end
			held, delay = 0, 4
			if message then
				print(message)
			end
		end
		delay = delay - dt
		local status = delay > 0 and message
		ready = view:draw(machine, selection, status, dt)
		if options.smoke then
			assert(hg.Dist(view.camera:GetTransform():GetPos(), position) < 1e-6
				and hg.Dist(view.camera:GetTransform():GetRot(), rotation) < 1e-6
				and view.camera:GetCamera():GetFov() == fov, "Camera moved or lens changed on " .. machine.name)
			local target = machine.spot_offset and light_position + machine.spot_offset or light_position
			assert(hg.Dist(view.spot:GetRot(), light_rotation) < 1e-6
				and (not ready or hg.Dist(view.spot:GetPos(), target) < 1e-6), "Unexpected spotlight on " .. machine.name)
			local transform = view.current:GetTransform()
			local delta = transform:GetPos() - hg.Vec3(machine.x, 0, machine.z)
			local scale = machine.scale * (machine.display_scale or 1) * (machine.tv and machine.tv.scale or 1)
			assert(math.abs(hg.Dot(delta, forward)) < 1e-5 and (not ready or hg.Len(delta) < 1e-5),
				"Unexpected carousel position on " .. machine.name)
			assert(hg.Dist(transform:GetScale(), hg.Vec3(scale, scale, scale)) < 1e-5,
				"Unexpected assembly scale on " .. machine.name)
		end
		tick = tick + 1
		if options.smoke and tick >= #machines * smoke_frames + 3 then
			view:draw_library(LibraryMenu.new(p, true), dt)
			view:draw(machine, selection, nil, dt, 0.5)
			view:black()
			view:draw(machine, selection, nil, dt)
			print("Smoke OK", #machines, "machines", tick + 4, "frames")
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
	local view = View.open(p, options.offline)
	local ok, err = xpcall(function()
		catalog.load(p, machines, pouet.load(p, function() view:loading(0.82) end))
		view:loading(0.90)
		run(view, machines, options)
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
