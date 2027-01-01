local hg = require("harfang")
local Splash = {}
Splash.__index = Splash
local hold, duration = 3.0, 0.70

local function design_scale(view)
	return math.min(view.x / 680, view.y / 720)
end

function Splash.new(view)
	local layout = hg.VertexLayout()
	layout:Begin()
	layout:Add(hg.A_Position, 3, hg.AT_Float)
	layout:End()
	local triangle = hg.Vertices(layout, 3)
	triangle:Begin(0):SetPos(hg.Vec3(-1, -1, 0)):End()
	triangle:Begin(1):SetPos(hg.Vec3(3, -1, 0)):End()
	triangle:Begin(2):SetPos(hg.Vec3(-1, 3, 0)):End()

	local scale = design_scale(view)
	local bold = hg.LoadFontFromAssets("fonts/ROBOTO-BLACK.TTF", 72 * scale, 1024, 1, "OWL")
	local light = hg.LoadFontFromAssets("fonts/ROBOTO-LIGHT.TTF", 72 * scale, 1024, 1, "ARCADE")
	local offset = (hg.GetWidth(hg.ComputeTextRect(bold, "OWL")) - hg.GetWidth(hg.ComputeTextRect(light, "ARCADE"))) / 2
	return setmetatable({
		triangle = triangle, shader = hg.LoadProgramFromAssets("core/shader/splash"),
		bold = bold, light = light, offset = offset, font_scale = scale, age = 0
	}, Splash)
end

function Splash:draw(id, view, progress, opacity)
	local scale = design_scale(view)
	local w, h = view.x / scale, view.y / scale
	local blink = math.max(0, 1 - math.abs(self.age - 1.5) / 0.09)
	local values = {
		view.ui_accent[1],
		hg.MakeUniformSetValue("u_splash", hg.Vec4(w, h, progress, opacity)),
		hg.MakeUniformSetValue("u_owl", hg.Vec4(blink, 8 * (1 - opacity), 0, 0))
	}
	hg.DrawTriangles(id, self.triangle, self.shader, values, {}, view.state)

	local color = {hg.MakeUniformSetValue("u_color", hg.Vec4(0.93, 0.97, 1, opacity))}
	local resize = scale / self.font_scale
	local mat = hg.ScaleMat4(hg.Vec3(resize, resize, 1))
	local x, y = w / 2 * self.font_scale + self.offset, (h / 2 + 34) * self.font_scale
	local gap = 9 * self.font_scale
	hg.DrawText(id, self.bold, "OWL", view.program, "u_tex", 0, mat, hg.Vec3(x - gap, y, 0),
		hg.DTHA_Right, hg.DTVA_Center, color, {}, view.state)
	hg.DrawText(id, self.light, "ARCADE", view.program, "u_tex", 0, mat, hg.Vec3(x + gap, y, 0),
		hg.DTHA_Left, hg.DTVA_Center, color, {}, view.state)
end

function Splash:show_menu()
	return self.age >= hold + duration / 2
end

function Splash:fade(id, view, dt)
	self.age = self.age + dt
	local t = math.max(0, (self.age - hold) / duration)
	if t >= 1 then
		return true
	end
	self:draw(id, view, 1, 1 - t * t * (3 - 2 * t))
	return false
end

return Splash
