local hg = require("harfang")
local catalog = require("catalog")
local native = require("owl_native")
local settings = require("settings")
local Splash = require("splash")
local View = {}
View.__index = View

local flags = hg.RF_VSync | hg.RF_MSAA4X | hg.RF_MaxAnisotropy | hg.RF_FlipAfterRender | hg.RF_FlushAfterRender

local function new_window(w, h, mode, position)
	local win = hg.NewWindow(w, h, 32, mode)
	if win then
		hg.SetWindowTitle(win, "OWL ARCADE")
		if position then
			hg.SetWindowPos(win, position)
		end
		-- GLFW can apply the monitor's DPI scale when creating a window.
		hg.SetWindowClientSize(win, w, h)
	end
	return win
end

local function desktop_window()
	local monitors = hg.GetMonitors()
	for i = 1, #monitors do
		if hg.IsPrimaryMonitor(monitors[i]) then
			local rect = hg.GetMonitorRect(monitors[i])
			local w, h = hg.GetWidth(rect), hg.GetHeight(rect)
			if w > 0 and h > 0 then
				return new_window(w, h, hg.WV_Undecorated, hg.iVec2(rect.sx, rect.sy))
			end
		end
	end
end

local function tint(r, g, b, a)
	return {hg.MakeUniformSetValue("u_color", hg.Vec4(r, g, b, a))}
end

-- Frame the upright cabinet, wide A500 keyboard and taller televisions.
local machine_views = {
	arcade = {fov = 30, pitch = 5.5, yaw = -30.5},
	atari_800_xl = {fov = 25.5, pitch = 14.8, yaw = -28.8},
	commodore_amiga_500 = {fov = 30.5, pitch = 17, yaw = -34.5, spot_yaw = 7},
	commodore_amiga_cd32 = {fov = 23.8, pitch = 15, yaw = -28.8, spot_yaw = 3},
	nec_pcfx = {fov = 38, pitch = 7.5, yaw = -22},
	nintendo_nes = {fov = 27.5, pitch = 16, yaw = -30, spot_yaw = 5},
	sega_dreamcast = {fov = 22, pitch = 15, yaw = -28.6},
	sega_master_system = {fov = 29.5, pitch = 16, yaw = -30, spot_yaw = 5},
	sega_megadrive = {fov = 25.8, pitch = 16, yaw = -29.8, spot_yaw = 4},
	sharp_x68000 = {fov = 25.5, pitch = 14.1, yaw = -28.3, spot_yaw = 6},
	sinclair_zx_spectrum_128k = {fov = 24, pitch = 15, yaw = -29.2},
	nintendo_snes = {fov = 34, pitch = 8.5, yaw = -22}
}

local function glyphs()
	local chars = {}
	for i = 32, 255 do
		if i < 127 or i >= 160 then
			chars[#chars + 1] = utf8.char(i)
		end
	end
	return table.concat(chars)
end

function View.open(p)
	local version = native.read(p.root .. "/version.txt"):match("^%s*(%d+%.%d+%.%d+)%s*$")
	if not version then
		error("Expected MAJOR.MINOR.PATCH in version.txt")
	end
	local display = settings.load(p).display
	hg.InputInit()
	hg.WindowSystemInit()
	local win = display.fullscreen and desktop_window()
	local mode = win and "borderless" or "windowed"
	if not win then
		if display.fullscreen then
			print("Primary desktop unavailable, using windowed mode")
		end
		win = new_window(1280, 720, hg.WV_Windowed)
	end
	if not win or not hg.RenderInit(win) then
		if win then
			hg.DestroyWindow(win)
		end
		hg.InputShutdown()
		hg.WindowSystemShutdown()
		error("Cannot initialize the Owl Arcade window")
	end
	if mode == "borderless" then
		hg.HideCursor()
	end
	local _, w, h = hg.RenderResetToWindow(win, 0, 0, flags)
	print(("Display %s %dx%d (%s)"):format(mode, w, h, p.settings))
	local self = setmetatable({win = win, x = w, y = h, frame = 0, target = 0}, View)
	local scale = math.min(w / 1280, h / 720, 3)
	self.ui_scale = scale
	hg.AddAssetsFolder(p.assets)
	self.keyboard = hg.Keyboard()
	self.program = hg.LoadProgramFromAssets("core/shader/font")
	self.white = tint(1, 1, 1, 1)
	self.mint = tint(0.36, 0.93, 0.84, 1)
	self.shadow = tint(0, 0, 0, 0.55)
	self.state = hg.ComputeRenderState(hg.BM_Alpha, hg.DT_Always, hg.FC_Disabled)
	self.version = "v" .. version
	self.version_font = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUM.TTF", 16 * scale, 256, 1, "v0123456789.")
	print("Owl Arcade " .. self.version)
	self.splash = Splash.new(self)
	self:loading(0.08)

	self.audio = hg.AudioInit()
	if self.audio and hg.IsFile(p.assets .. "/sfx/sfx_woosh_high.wav") then
		self.sound = hg.LoadWAVSoundAsset("sfx/sfx_woosh_high.wav")
	end

	self.pipeline = hg.CreateForwardPipeline()
	self.res = hg.PipelineResources()
	self.displays = {}
	self.scene = hg.Scene()
	if not hg.LoadSceneFromAssets("background.scn", self.scene, self.res, hg.GetForwardPipelineInfo()) then
		error("Cannot load background.scn")
	end
	local camera = self.scene:GetNode("Camera")
	local light = self.scene:GetNode("Light")
	if not camera:IsValid() or not light:IsValid() then
		error("background.scn requires Camera and Light")
	end
	self.rig = self.scene:CreateNode()
	self.rig:SetTransform(self.scene:CreateTransform())
	camera:GetTransform():SetParent(self.rig)
	camera:GetTransform():SetPos(camera:GetTransform():GetPos() + hg.Vec3(0, 0.06, 0))
	self.spot = light:GetTransform()
	self.spot:SetParent(self.rig)
	self.default_spot_rot = self.spot:GetRot()
	camera:GetCamera():SetFov(hg.Deg(28))
	self.scene:SetCurrentCamera(camera)
	self.camera = camera
	self.default_rot = camera:GetTransform():GetRot()
	self.fov = 28
	self:loading(0.45)

	local config = hg.ForwardPipelineAAAConfig()
	self.aaa = hg.CreateForwardPipelineAAAFromAssets("core", config, hg.BR_Equal, hg.BR_Equal)
	config.sample_count = 1
	config.temporal_aa_weight = 0.01
	config.bloom_threshold = 0.55
	config.bloom_bias = 0.25
	config.bloom_intensity = 0.7
	config.exposure = 1.1
	config.gamma = 2.1
	self.config = config

	self.large = hg.LoadFontFromAssets("fonts/ROBOTO-THIN.TTF", 86 * scale, scale > 1.5 and 2048 or 1024)
	self.small = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUM.TTF", 24 * scale, 1024, 1, glyphs())
	self:loading(0.75)
	return self
end

function View:loading(progress)
	local _, w, h = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	self.x, self.y = w, h
	if w > 0 and h > 0 then
		hg.SetView2D(0, 0, 0, w, h, -1, 1, hg.CF_Color | hg.CF_Depth, hg.Color.Black, 1, 0)
		hg.SetViewMode(0, hg.VM_Sequential)
		self.splash:draw(0, self, progress, 1)
		self:draw_version(0)
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
	hg.SetViewMode(0, hg.VM_Default)
end

function View:skip_intro()
	if self.splash then
		hg.DestroyProgram(self.splash.shader)
		self.splash = nil
	end
end

function View:attach_screen(node, name)
	local display = self.displays[name]
	if not display then
		local dir = "screens/" .. name .. "/"
		local geo, image = dir .. "Screen.geo", dir .. "boot.png"
		if not hg.IsAssetFile(geo) or not hg.IsAssetFile(image) then
			print("Missing screen assets in " .. dir)
			return false
		end
		local shader = hg.LoadPipelineProgramRefFromAssets("core/shader/openpbr.hps", self.res, hg.GetForwardPipelineInfo())
		local mat = hg.CreateMaterial(shader, "uOpenPBRBaseColor", hg.Vec4(0.008, 0.008, 0.01, 1))
		hg.SetMaterialValue(mat, "uOpenPBRBase", hg.Vec4(1, 0, 0, 1))
		hg.SetMaterialValue(mat, "uOpenPBRSpecularColor", hg.Vec4(0.25, 0.25, 0.25, 1))
		hg.SetMaterialValue(mat, "uOpenPBRSpecular", hg.Vec4(0.16, 0.27, 1.5, 200))
		hg.SetMaterialValue(mat, "uOpenPBREmission", hg.Vec4(1, 1, 1, 150))
		local texture = hg.LoadTextureFromAssets(image, hg.TF_UClamp | hg.TF_VClamp, self.res)
		hg.SetMaterialTexture(mat, "uSelfMap", texture, 4)
		hg.UpdateMaterialPipelineProgramVariant(mat, self.res)
		display = {model = self.res:AddModel(geo, hg.LoadModelFromAssets(geo)), material = mat}
		self.displays[name] = display
	end
	-- Blender baked the monitor transform into the glass in machine-local coordinates.
	node:SetObject(self.scene:CreateObject(display.model, {display.material}))
	return true
end

function View:select(machine, direction)
	self.menu_age, self.row_shift, self.direction = 0, 0, direction
	if self.previous then
		self.scene:DestroyNode(self.previous)
		self.scene:GarbageCollect()
	end
	self.previous = self.current
	self.current = nil

	-- Recenter the outgoing model and camera together to avoid drift around the carousel.
	local pos = self.rig:GetTransform():GetPos()
	self.rig:GetTransform():SetPos(pos - hg.Vec3(self.target, 0, 0))
	if self.previous then
		self.previous:GetTransform():SetPos(hg.Vec3(0, 0, 0))
	end
	self.target = direction * 3
	local framing = machine_views[machine.scene]
	self.target_rot = framing and hg.Vec3(hg.Deg(framing.pitch), hg.Deg(framing.yaw), 0) or self.default_rot
	self.target_fov = framing and framing.fov or 28
	-- Keep the foreground controls in the spotlight without widening the cone.
	self.target_spot_rot = self.default_spot_rot + hg.Vec3(0, hg.Deg(framing and framing.spot_yaw or 0), 0)
	if machine.scene then
		local path = "machines/" .. machine.scene .. ".scn"
		local node, ok = hg.CreateInstanceFromAssets(self.scene, hg.TranslationMat4(hg.Vec3(self.target, 0, 0)),
			path, self.res, hg.GetForwardPipelineInfo())
		if ok then
			self.current = node
			if not self:attach_screen(node, machine.scene) then
				return false
			end
		else
			print("Cannot load " .. path)
		end
	end
	if self.sound and direction ~= 0 then
		hg.PlayStereo(self.sound, hg.StereoSourceState(1, hg.SR_Once))
	end
	return not machine.scene or self.current ~= nil
end

function View:text(id, font, value, x, y, align, opacity, accent)
	opacity = opacity or 1
	if opacity <= 0 then
		return
	end
	local color = accent and self.mint or self.white
	local shadow = self.shadow
	if opacity < 1 then
		color = accent and tint(0.36, 0.93, 0.84, opacity) or tint(1, 1, 1, opacity)
		shadow = tint(0, 0, 0, 0.55 * opacity)
	end
	local pos = hg.Vec3(math.floor(self.x * x + 0.5), math.floor(self.y * y + 0.5), 0)
	hg.DrawText(id, font, value, self.program, "u_tex", 0, hg.Mat4.Identity,
		pos + hg.Vec3(2, 2, 0), align, hg.DTVA_Center, shadow, {}, self.state)
	hg.DrawText(id, font, value, self.program, "u_tex", 0, hg.Mat4.Identity,
		pos, align, hg.DTVA_Center, color, {}, self.state)
end

function View:draw_version(id)
	local x, y = 1 - 16 * self.ui_scale / self.x, 1 - 18 * self.ui_scale / self.y
	self:text(id, self.version_font, self.version, x, y, hg.DTHA_Right)
end

function View:scroll(step)
	self.row_shift = math.min(1, math.max(-1, self.row_shift + step))
end

local function ease(t)
	t = math.min(1, math.max(0, t))
	return t * t * (3 - 2 * t)
end

function View:draw_menu(id, machine, selection, seconds)
	self.menu_age = self.menu_age + seconds
	local title = ease(self.menu_age / 0.36)
	self:text(id, self.large, machine.name, 0.95 + self.direction * 0.025 * (1 - title),
		0.78, hg.DTHA_Right, title)
	local entries = machine.entries
	local count = math.min(10, #entries)
	self.row_shift = self.row_shift * math.exp(-26 * seconds)
	if math.abs(self.row_shift) < 0.003 or #entries < 2 then
		self.row_shift = 0
	end
	if count == 0 then
		return
	end
	-- Include one extra row at either edge so wrapping scrolls like an ordinary step.
	for i = -1, count do
		local row = i + self.row_shift
		local visible = math.min(1, 1 + row, count - row)
		if visible > 0 then
			local item = entries[catalog.wrap(selection + i, #entries)]
			local enter = ease((self.menu_age - 0.018 * math.max(0, i)) / 0.24)
			local x = 0.05 - 0.012 * (1 - enter)
			self:text(id, self.small, item.title, x, 0.45 + row * 0.04, hg.DTHA_Left,
				enter * visible, i == 0)
		end
	end
	self:text(id, self.small, ">>", 0.045 - 0.006 * math.abs(self.row_shift), 0.45,
		hg.DTHA_Right, ease(self.menu_age / 0.24), true)
end

function View:draw(machine, selection, message, seconds)
	local reset
	reset, self.x, self.y = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	local transform = self.rig:GetTransform()
	local delta = self.target - transform:GetPos().x
	local remaining = math.exp(-4 * seconds)
	local x = self.target - delta * remaining
	transform:SetPos(hg.Vec3(x, 0, 0))
	local camera = self.camera:GetTransform()
	camera:SetRot(self.target_rot + (camera:GetRot() - self.target_rot) * remaining)
	self.spot:SetRot(self.target_spot_rot + (self.spot:GetRot() - self.target_spot_rot) * remaining)
	self.fov = self.target_fov + (self.fov - self.target_fov) * remaining
	self.camera:GetCamera():SetFov(hg.Deg(self.fov))
	self.scene:Update(hg.time_from_sec_f(seconds))

	if self.x > 0 and self.y > 0 then
		local id = hg.SubmitSceneToPipeline(0, self.scene, hg.IntRect(0, 0, self.x, self.y), true,
			self.pipeline, self.res, self.aaa, self.config, self.frame)
		hg.SetView2D(id, 0, 0, self.x, self.y, -1, 1, hg.CF_Depth, hg.Color.Black, 1, 0)
		hg.SetViewMode(id, hg.VM_Sequential)
		if not self.splash or self.splash:show_menu() then
			self:draw_menu(id, machine, selection, seconds)
			if message then
				self:text(id, self.small, message, 0.5, 0.10, hg.DTHA_Center)
			end
		end
		if self.splash and self.splash:fade(id, self, seconds) then
			self:skip_intro()
		end
		self:draw_version(id)
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
	return math.abs(self.target - x) < 0.15
end

function View:close()
	self:skip_intro()
	if self.audio then
		hg.StopAllSources()
		if self.sound then
			hg.UnloadSound(self.sound)
		end
		hg.AudioShutdown()
	end
	hg.DestroyForwardPipelineAAA(self.aaa)
	hg.DestroyForwardPipeline(self.pipeline)
	hg.RenderShutdown()
	hg.DestroyWindow(self.win)
	hg.InputShutdown()
	hg.WindowSystemShutdown()
end

return View
