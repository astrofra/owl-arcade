local hg = require("harfang")
local catalog = require("catalog")
local native = require("owl_native")
local settings = require("settings")
local screenshots = require("screenshots")
local Splash = require("splash")
local View = {}
View.__index = View

local settings_hint = "F10 Settings"
local sort_hint, play_hint = "Space Sort", "Enter Launch"
local trophy, thumbs, calendar = utf8.char(0xea23), utf8.char(0xe8dc), utf8.char(0xe916)
local medals = {{1.0, 0.79, 0.35}, {0.83, 0.88, 0.94}, {0.92, 0.61, 0.40}}
local placed, votes, neutral = {0.65, 0.72, 0.83}, {0.52, 0.71, 0.98}, {0.27, 0.31, 0.38}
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

local travel_duration, slide_distance = 0.80, 2.8

local function glyphs()
	local chars = {}
	for i = 32, 255 do
		if i < 127 or i >= 160 then
			chars[#chars + 1] = utf8.char(i)
		end
	end
	return table.concat(chars)
end

function View.open(p, offline)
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
	local self = setmetatable({win = win, x = w, y = h, frame = 0}, View)
	local scale = math.min(w / 1280, h / 720, 3)
	self.ui_scale = scale
	hg.AddAssetsFolder(p.assets)
	self.keyboard = hg.Keyboard()
	self.program = hg.LoadProgramFromAssets("core/shader/font")
	self.white = tint(1, 1, 1, 1)
	self.mint = tint(0.36, 0.93, 0.84, 1)
	-- Lighter blue at the hue of the carousel backdrop (#293956).
	self.ui_accent = tint(138 / 255, 179 / 255, 1, 1)
	self.shadow = tint(0, 0, 0, 0.55)
	self.state = hg.ComputeRenderState(hg.BM_Alpha, hg.DT_Always, hg.FC_Disabled)
	self.version = "v" .. version
	self.footer_font = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUMITALIC.TTF", 16 * scale, 512, 1,
		"v0123456789. " .. settings_hint .. sort_hint .. play_hint)
	self.mono = hg.LoadFontFromAssets("fonts/IBMPlexMono-SemiBold.ttf", 17 * scale, 512, 1, "0123456789TOP RATEDNEWEST")
	self.icons = hg.LoadFontFromAssets("fonts/MaterialIcons-Regular.ttf", 19 * scale, 512, 1, trophy .. thumbs .. calendar)
	local layout = hg.VertexLayout()
	layout:Begin()
	layout:Add(hg.A_Position, 3, hg.AT_Float)
	layout:End()
	self.square = hg.Vertices(layout, 6)
	print("Owl Arcade " .. self.version)
	self.splash = Splash.new(self)
	self.triangle = self.splash.triangle
	self.fade_shader = hg.LoadProgramFromAssets("core/shader/fade")
	self.library_shader = hg.LoadProgramFromAssets("core/shader/library")
	self.muted = tint(0.64, 0.73, 0.81, 1)
	self.heading = hg.LoadFontFromAssets("fonts/ROBOTO-LIGHT.TTF", 54 * scale, 1024, 1, "Pouët library")
	self.hint = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUM.TTF", 18 * scale, 1024, 1, glyphs())
	self:loading(0.08)

	self.audio = hg.AudioInit()
	if self.audio and hg.IsFile(p.assets .. "/sfx/sfx_woosh_high.wav") then
		self.sound = hg.LoadWAVSoundAsset("sfx/sfx_woosh_high.wav")
	end

	-- HARFANG's second argument enables a 16-bit spotlight map. Request D32.
	self.pipeline = hg.CreateForwardPipeline(2048, false)
	self.res = hg.PipelineResources()
	self.displays = {}
	self.preview = screenshots.new(p, offline)
	self.textures, self.uploads = {}, {}
	self.scene = hg.Scene()
	if not hg.LoadSceneFromAssets("background.scn", self.scene, self.res, hg.GetForwardPipelineInfo()) then
		error("Cannot load background.scn")
	end
	local camera = self.scene:GetNode("Camera")
	local light = self.scene:GetNode("Light")
	if not camera:IsValid() or not light:IsValid() then
		error("background.scn requires Camera and Light")
	end
	self.scene:SetCurrentCamera(camera)
	self.camera = camera
	self.spot = light:GetTransform()
	self.spot_home = self.spot:GetPos()
	self.slide_axis = hg.GetX(hg.RotationMat3(camera:GetTransform():GetRot()))
	self:loading(0.45)

	local config = hg.ForwardPipelineAAAConfig()
	self.aaa = hg.CreateForwardPipelineAAAFromAssets("core", config, hg.BR_Equal, hg.BR_Equal)
	config.sample_count = 1
	config.temporal_aa_weight = 0.01
	config.motion_blur = 0.30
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
		self:draw_footer(0)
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
		display = {model = self.res:AddModel(geo, hg.LoadModelFromAssets(geo)), material = mat, boot = texture}
		self.displays[name] = display
	end
	-- Blender baked the monitor transform into the glass in machine-local coordinates.
	node:SetObject(self.scene:CreateObject(display.model, {display.material}))
	return true
end

function View:release_preview(node)
	if self.textures[node] then
		self.res:DestroyTexture(self.textures[node])
		self.textures[node] = nil
	end
end

function View:update_screen(machine, selection, seconds)
	local node, display = self.current, self.displays[machine.scene]
	if not node or not display then return end
	local changed, pic = self.preview:update(machine.entries[selection], seconds, node)
	if not changed then return end
	-- Each visible assembly owns its texture until it leaves the carousel.
	self:release_preview(node)
	if pic then
		local name = "preview/" .. machine.scene
		local texture = hg.CreateTextureFromPicture(pic, name, hg.TF_UClamp | hg.TF_VClamp, hg.TF_RGBA8)
		self.textures[node] = self.res:AddTexture(name, texture)
		-- bgfx references the source pixels for at least two frame submissions.
		table.insert(self.uploads, pic)
		if #self.uploads > 3 then table.remove(self.uploads, 1) end
	end
	local material = node:GetObject():GetMaterial(0)
	hg.SetMaterialTexture(material, "uSelfMap", self.textures[node] or display.boot, 4)
end

function View:remove_machine(node)
	if node then
		self:release_preview(node)
		self.scene:DestroyNode(node)
		self.scene:GarbageCollect()
	end
end

local function place_assembly(scene, node, machine)
	local scale = machine.scale * (machine.display_scale or 1)
	local tv = machine.tv
	if tv then
		-- The glass is baked into the root object. Scale it and the TV together,
		-- then restore the physical size of the console and its peripherals.
		scale = scale * tv.scale
		local factor = 1 / tv.scale
		local offset = hg.Vec3(tv.console_x or 0, 0, tv.console_z or 0) * (1 / scale)
		local nodes = node:GetInstanceSceneView():GetNodes(scene)
		for i = 1, #nodes do
			local part = nodes[i]
			if part:GetName() ~= tv.node then
				local transform = part:GetTransform()
				transform:SetScale(transform:GetScale() * factor)
				transform:SetPos(transform:GetPos() * factor + offset)
			end
		end
	end
	node:GetTransform():SetScale(hg.Vec3(scale, scale, scale))
end

function View:select(machine, direction)
	self.menu_age, self.list_age, self.row_shift, self.direction = 0, 0, 0, direction
	-- On reversal, bring the outgoing assembly back from its current position.
	-- On another quick step, keep the more visible of the two assemblies.
	if self.previous and self.previous_scene == machine.scene then
		self.current, self.previous = self.previous, self.current
		self.previous_scene, self.previous_target = self.current_scene, self.current_target
	else
		local discard = self.previous
		if self.previous and self.travel < travel_duration / 2 then
			discard = self.current
		else
			self.previous, self.previous_scene = self.current, self.current_scene
			self.previous_target = self.current_target
		end
		self:remove_machine(discard)
		self.current = nil
	end
	self.current_scene = machine.scene
	-- Start at the current light position even if a slide was interrupted.
	self.spot_start = self.spot:GetPos()
	self.spot_target = machine.spot_offset and self.spot_home + machine.spot_offset or self.spot_home

	-- Slide parallel to the image plane so lateral motion never changes depth.
	self.slide = self.slide_axis * (direction * slide_distance)
	self.current_target = hg.Vec3(machine.x, 0, machine.z)
	self.current_start = self.current and self.current:GetTransform():GetPos() or self.current_target + self.slide
	if self.previous then
		self.previous_start = self.previous:GetTransform():GetPos()
		self.previous_end = self.previous_target - self.slide
	end
	self.travel = direction == 0 and travel_duration or 0

	if machine.scene and not self.current then
		local path = "machines/" .. machine.scene .. ".scn"
		local node, ok = hg.CreateInstanceFromAssets(self.scene, hg.TranslationMat4(self.current_start),
			path, self.res, hg.GetForwardPipelineInfo())
		if ok then
			self.current = node
			place_assembly(self.scene, node, machine)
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

function View:text(id, font, value, x, y, align, opacity, accent, max_width)
	opacity = opacity or 1
	if opacity <= 0 or value == "" then
		return
	end
	local color = accent and self.mint or self.white
	local shadow = self.shadow
	if opacity < 1 then
		color = accent and tint(0.36, 0.93, 0.84, opacity) or tint(1, 1, 1, opacity)
		shadow = tint(0, 0, 0, 0.55 * opacity)
	end
	local pos = hg.Vec3(math.floor(self.x * x + 0.5), math.floor(self.y * y + 0.5), 0)
	local matrix, scale = hg.Mat4.Identity, 1
	if max_width then
		local rect = hg.ComputeTextRect(font, value)
		scale = math.min(1, max_width / hg.GetWidth(rect))
		matrix = hg.ScaleMat4(hg.Vec3(scale, scale, 1))
		pos = pos * (1 / scale)
		-- HARFANG advances the baseline downwards from the first line.
		local line = hg.ComputeTextRect(font, value:match("[^\n]+"))
		pos.y = pos.y - (hg.GetHeight(rect) - hg.GetHeight(line))
	end
	hg.DrawText(id, font, value, self.program, "u_tex", 0, matrix,
		pos + hg.Vec3(2 / scale, 2 / scale, 0), align, hg.DTVA_Center, shadow, {}, self.state)
	hg.DrawText(id, font, value, self.program, "u_tex", 0, matrix,
		pos, align, hg.DTVA_Center, color, {}, self.state)
end

function View:draw_footer(id, show_settings, machine)
	local inset, y = 16 * self.ui_scale / self.x, 1 - 18 * self.ui_scale / self.y
	if show_settings then
		self:text(id, self.footer_font, settings_hint, inset, y, hg.DTHA_Left)
		if machine and #machine.entries > 0 then
			local controls = machine.launcher and (play_hint .. "      " .. sort_hint) or sort_hint
			self:text(id, self.footer_font, controls, 0.5, y, hg.DTHA_Center)
		end
	end
	self:text(id, self.footer_font, self.version, 1 - inset, y, hg.DTHA_Right)
end

function View:scroll(step)
	self.row_shift = math.min(1, math.max(-1, self.row_shift + step))
end

local function ease(t)
	t = math.min(1, math.max(0, t))
	return t * t * (3 - 2 * t)
end

-- The fade shader takes clip-space vertices. Snap both edges to whole pixels.
function View:badge(id, x, y, value, color, opacity)
	if opacity <= 0 then return end
	local size = math.floor(25 * self.ui_scale + 0.5)
	local left, top = math.floor(x * self.x - size / 2 + 0.5), math.floor(y * self.y - size / 2 + 0.5)
	local l, r = 2 * left / self.x - 1, 2 * (left + size) / self.x - 1
	local t, b = 1 - 2 * top / self.y, 1 - 2 * (top + size) / self.y
	local quad = self.square
	quad:Begin(0):SetPos(hg.Vec3(l, t, 0)):End()
	quad:Begin(1):SetPos(hg.Vec3(l, b, 0)):End()
	quad:Begin(2):SetPos(hg.Vec3(r, t, 0)):End()
	quad:Begin(3):SetPos(hg.Vec3(r, t, 0)):End()
	quad:Begin(4):SetPos(hg.Vec3(l, b, 0)):End()
	quad:Begin(5):SetPos(hg.Vec3(r, b, 0)):End()
	if not value then color = neutral end
	hg.DrawTriangles(id, quad, self.fade_shader, tint(color[1], color[2], color[3], opacity), {}, self.state)
	if value then
		local text = tostring(value)
		local scale = math.min(1, (size - 3 * self.ui_scale) / hg.GetWidth(hg.ComputeTextRect(self.mono, text)))
		local matrix = hg.ScaleMat4(hg.Vec3(scale, scale, 1))
		local pos = hg.Vec3(left + size / 2, top + size / 2, 0) * (1 / scale)
		hg.DrawText(id, self.mono, text, self.program, "u_tex", 0, matrix, pos, hg.DTHA_Center, hg.DTVA_Center,
			tint(0.06, 0.11, 0.19, opacity), {}, self.state)
	end
end

-- Cache the two widths used above and below the keyboard. Always show the
-- full selected title and shorten neighbouring titles at UTF-8 boundaries.
function View:short_title(label, width)
	if self.title_width ~= self.x then
		self.title_width, self.title_cache = self.x, {}
	end
	local cache = self.title_cache[width] or {}
	self.title_cache[width] = cache
	if cache[label] then return cache[label] end

	local result = label
	if hg.GetWidth(hg.ComputeTextRect(self.small, label)) > width then
		local low, high = 0, utf8.len(label) or 0
		while low < high do
			local mid = (low + high + 1) // 2
			local prefix = label:sub(1, utf8.offset(label, mid + 1) - 1) .. "..."
			if hg.GetWidth(hg.ComputeTextRect(self.small, prefix)) <= width then
				low = mid
			else
				high = mid - 1
			end
		end
		result = label:sub(1, utf8.offset(label, low + 1) - 1):gsub("%s+$", "") .. "..."
	end
	cache[label] = result
	return result
end

function View:draw_menu(id, machine, selection, seconds)
	self.menu_age = self.menu_age + seconds
	self.list_age = (self.list_age or 0) + seconds
	local title = ease(self.menu_age / 0.36)
	-- The cabinet sides reach 0.42 viewport heights to the right of centre.
	local width = machine.display_scale and math.max(1, 0.45 * self.x - 0.46 * self.y)
	if #machine.entries > 0 then width = math.min(width or self.x, 0.51 * self.x) end
	self:text(id, self.large, machine.title or machine.name, 0.95 + self.direction * 0.025 * (1 - title),
		0.78, hg.DTHA_Right, title, false, width)
	local entries = machine.entries
	local count = math.min(10, #entries)
	self.row_shift = self.row_shift * math.exp(-26 * seconds)
	if math.abs(self.row_shift) < 0.003 or #entries < 2 then
		self.row_shift = 0
	end
	if count == 0 then
		return
	end
	local unit = self.ui_scale / self.x
	local newest = machine.sort_mode == "newest"
	local header = ease(self.list_age / 0.24)
	local origin = 0.05 - 0.012 * (1 - header)
	self:text(id, self.icons, trophy, origin + 12.5 * unit, 0.39, hg.DTHA_Center, header)
	self:text(id, self.icons, thumbs, origin + 42.5 * unit, 0.39, hg.DTHA_Center, header, not newest)
	self:text(id, self.icons, calendar, origin + 84 * unit, 0.39, hg.DTHA_Center, header, newest)
	self:text(id, self.mono, newest and "NEWEST" or "TOP RATED", origin + 115 * unit, 0.39, hg.DTHA_Left, header, true)
	-- Include one extra row at either edge so wrapping scrolls like an ordinary step.
	for i = -1, count do
		local row = i + self.row_shift
		local visible = math.min(1, 1 + 1.25 * row, count - row)
		if visible > 0 then
			local item = entries[catalog.wrap(selection + i, #entries)]
			local enter = ease((self.list_age - 0.018 * math.max(0, i)) / 0.24)
			local x = 0.05 - 0.012 * (1 - enter)
			local y, opacity = 0.45 + row * 0.04, enter * visible
			self:badge(id, x + 12.5 * unit, y, item.party_place, medals[item.party_place] or placed, opacity)
			self:badge(id, x + 42.5 * unit, y, item.voteup, votes, opacity)
			if item.year then
				self:text(id, self.hint, item.year, x + 103 * unit, y, hg.DTHA_Right,
					opacity * (i == 0 and 1 or 0.75), i == 0)
			end
			local label = item.title
			if i ~= 0 then
				label = self:short_title(label, (y < 0.64 and 0.29 or 0.38) * self.x - 115 * self.ui_scale)
			end
			self:text(id, self.small, label, x + 115 * unit, y, hg.DTHA_Left, opacity, i == 0,
				i == 0 and 0.38 * self.x - 115 * self.ui_scale or nil)
		end
	end
	self:text(id, self.small, ">>", 0.045 - 0.006 * math.abs(self.row_shift), 0.45,
		hg.DTHA_Right, header, true)
end

local function short_text(value, max)
	local text = (value or ""):gsub("%c", " ")
	if (utf8.len(text) or 0) <= max then return text end
	return text:sub(1, utf8.offset(text, max) - 1) .. "..."
end

function View:quit_requested()
	return self.keyboard:Pressed(hg.K_Escape) and
		(self.keyboard:Down(hg.K_LShift) or self.keyboard:Down(hg.K_RShift))
end

function View:draw_library(menu, dt)
	local reset
	reset, self.x, self.y = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	if self.x > 0 and self.y > 0 then
		-- Use a separate back-buffer view. The 3D pipeline retains its offscreen targets.
		local id, busy = 240, menu.worker ~= nil
		hg.SetView2D(id, 0, 0, self.x, self.y, -1, 1, hg.CF_Color | hg.CF_Depth, hg.Color.Black, 1, 0)
		hg.SetViewMode(id, hg.VM_Sequential)
		local scale = math.min(self.x / 960, self.y / 720)
		local w, h = self.x / scale, self.y / scale
		local width, first, spacing = 366, -142, 60
		local target = first + (menu.row - 1) * spacing
		menu.highlight = target + ((menu.highlight or target) - target) * math.exp(-30 * dt)
		local s = menu.status
		local progress = s and s.total and s.total > 0 and s.done / s.total or -1
		local accent = self.ui_accent
		hg.DrawTriangles(id, self.triangle, self.library_shader, {
			accent[1],
			hg.MakeUniformSetValue("u_library", hg.Vec4(w, h, menu.highlight, busy and 1 or 0)),
			hg.MakeUniformSetValue("u_progress", hg.Vec4(progress, menu.elapsed, width, 16))
		}, {}, self.state)
		local size = scale / self.ui_scale
		local matrix = hg.ScaleMat4(hg.Vec3(size, size, 1))
		local function text(font, value, x, y, color, align)
			local pos = hg.Vec3((w / 2 + x) * self.ui_scale, (h / 2 + y) * self.ui_scale, 0)
			hg.DrawText(id, font, value, self.program, "u_tex", 0, matrix, pos,
				align or hg.DTHA_Left, hg.DTVA_Center, color or self.white, {}, self.state)
		end
		local right = hg.DTHA_Right
		text(self.hint, "OWL ARCADE     /     SETTINGS", -width, -276, accent)
		text(self.heading, "Pouët library", -width - 2, -222)
		if busy then
			text(self.small, menu.cancelling and "Cancelling..." or s.phase, -width, -92, accent)
			text(self.small, short_text(s.title, 44), -width, -37)
			if s.total then
				text(self.small, ("%d / %d"):format(s.done, s.total), width, -92, self.white, right)
				text(self.hint, s.platform, -width, 62, self.muted)
				text(self.hint, ("%d cached     %d ready     %d unavailable"):format(s.cached, s.ready, s.failed),
					width, 62, self.muted, right)
			end
			text(self.hint, "Completed downloads are saved automatically.", -width, 183, self.muted)
			text(self.hint, "Esc   Cancel", -width, 255, accent)
		else
			for i, row in ipairs(menu:rows()) do
				local y = first + (i - 1) * spacing
				local selected = i == menu.row
				local value = row[2]
				if selected and i >= 2 and i <= 4 then value = "<    " .. value .. "    >" end
				text(self.small, row[1], -width + 20, y, selected and accent or self.white)
				text(self.small, value, width - 20, y, selected and accent or self.muted, right)
			end
			local hints = {
				"Fetch the latest production database from data.pouet.net.",
				menu:platform_hint(),
				menu.config.ranking == "party" and "Places 1 to 4 first, then fill remaining slots by thumbs up."
					or "Most thumbs up first, with Pouët rank breaking ties.",
				"Hold Left or Right to change the number faster.",
				"Reuse saved files. The first run fetches the dump if needed."
			}
			text(self.hint, menu.message or hints[menu.row], -width, 183, menu.message and accent or self.muted)
			text(self.hint, "Up / Down    Select         Left / Right    Change         Enter    Confirm", -width, 255)
			text(self.hint, "Esc    Back", width, 255, self.muted, right)
		end
		self:draw_footer(id)
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
end

function View:black()
	local _, w, h = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	self.x, self.y = w, h
	if w > 0 and h > 0 then
		hg.SetView2D(240, 0, 0, w, h, -1, 1, hg.CF_Color | hg.CF_Depth, hg.Color.Black, 1, 0)
		hg.Touch(240)
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
end

function View:move_carousel(seconds)
	if not self.travel then return true end
	self.travel = math.min(self.travel + seconds, travel_duration)
	local t = ease(self.travel / travel_duration)
	self.spot:SetPos(self.spot_start + (self.spot_target - self.spot_start) * t)
	local leaving, arriving = t * t, (1 - t) * (1 - t)
	-- Bring the next machine into view before the old one leaves the frame.
	if self.previous then
		self.previous:GetTransform():SetPos(self.previous_start * (1 - leaving) + self.previous_end * leaving)
	end
	if self.current then
		self.current:GetTransform():SetPos(self.current_target + (self.current_start - self.current_target) * arriving)
	end
	if self.travel < travel_duration then return false end
	self:remove_machine(self.previous)
	self.previous, self.previous_scene, self.travel = nil, nil, nil
	return true
end

function View:draw(machine, selection, message, seconds, blackout)
	local reset
	reset, self.x, self.y = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	local ready = self:move_carousel(seconds)
	self:update_screen(machine, selection, seconds)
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
		self:draw_footer(id, not self.splash, machine)
		if blackout and blackout > 0 then
			hg.DrawTriangles(id, self.triangle, self.fade_shader, tint(0, 0, 0, blackout), {}, self.state)
		end
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
	return ready
end

function View:close()
	self.preview:stop()
	self:release_preview(self.previous)
	self:release_preview(self.current)
	self:skip_intro()
	if self.audio then
		hg.StopAllSources()
		if self.sound then
			hg.UnloadSound(self.sound)
		end
		hg.AudioShutdown()
	end
	hg.DestroyProgram(self.library_shader)
	hg.DestroyProgram(self.fade_shader)
	hg.DestroyForwardPipelineAAA(self.aaa)
	hg.DestroyForwardPipeline(self.pipeline)
	hg.RenderShutdown()
	hg.DestroyWindow(self.win)
	hg.InputShutdown()
	hg.WindowSystemShutdown()
end

return View
