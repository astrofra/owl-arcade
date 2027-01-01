local hg = require("harfang")
local native = require("owl_native")
local commands = require("commands")
local M = {}

local function can_present(win)
	if not hg.WindowHasFocus(win) then return false end
	local ok, width, height = hg.GetWindowFrameBufferSize(win)
	return ok and width > 0 and height > 0
end

local function fade(view, machine, selection, out, message)
	local duration = out and 0.35 or 0.90
	-- Keep the first restored frames black while Windows finishes switching displays.
	local elapsed = out and 0 or -0.15
	hg.TickClock()
	while hg.IsWindowOpen(view.win) and elapsed < duration do
		if out or can_present(view.win) then
			local dt = math.min(0.05, hg.time_to_sec_f(hg.TickClock()))
			elapsed = math.min(duration, elapsed + dt)
			local t = math.max(0, elapsed / duration)
			local opacity = t * t * (3 - 2 * t)
			view:draw(machine, selection, message, dt, out and opacity or 1 - opacity)
			-- Consume input during the fade. A held key must not launch a second session.
			view.keyboard:Update()
		else
			-- Emulator exit can precede focus or framebuffer restoration.
			hg.UpdateWindow(view.win)
			hg.Sleep(hg.time_from_ms(10))
			hg.TickClock()
		end
	end
end

function M.play(view, p, machine, selection)
	local entry = machine.entries[selection]
	local reason = commands.unavailable(p, machine, entry)
	if reason then
		return reason
	end
	fade(view, machine, selection, true)
	if not hg.IsWindowOpen(view.win) then return end
	-- Present the queued black frame before disk inspection or CreateProcess.
	view:black()
	if not hg.IsWindowOpen(view.win) then return end
	local child, message = commands.start(p, machine, entry)
	if child then
		-- Leave the last frame black and stop submitting the 3D scene during play.
		while hg.IsWindowOpen(view.win) do
			local code, stopped = native.poll(child)
			if code then
				if code ~= 0 and not stopped then
					message = ("Emulator exited with code %d"):format(code)
				end
				break
			end
			hg.UpdateWindow(view.win)
			hg.Sleep(hg.time_from_ms(5))
		end
	end
	if hg.IsWindowOpen(view.win) then
		view:black()
		fade(view, machine, selection, false, message)
	end
	return message
end

return M
