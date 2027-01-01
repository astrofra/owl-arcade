local hg = require("harfang")
local catalog = require("catalog")
local native = require("owl_native")
local View = {}
View.__index = View

local flags = hg.RF_VSync | hg.RF_MSAA4X | hg.RF_MaxAnisotropy

-- These two televisions extend above the usual desktop framing.
local tv_views = {
	nec_pcfx = {fov = 38, pitch = 7.5, yaw = -22},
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
	hg.InputInit()
	hg.WindowSystemInit()
	local self = setmetatable({x = 1280, y = 720, frame = 0, target = 0}, View)
	self.win = hg.RenderInit("OWL ARCADE", self.x, self.y, flags)
	hg.AddAssetsFolder(p.assets)
	self.keyboard = hg.Keyboard()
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
	light:GetTransform():SetParent(self.rig)
	camera:GetCamera():SetFov(hg.Deg(28))
	self.scene:SetCurrentCamera(camera)
	self.camera = camera
	self.default_rot = camera:GetTransform():GetRot()
	self.fov = 28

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

	self.large = hg.LoadFontFromAssets("fonts/ROBOTO-THIN.TTF", 86)
	self.small = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUM.TTF", 24, 1024, 1, glyphs())
	self.version = "v" .. version
	self.version_font = hg.LoadFontFromAssets("fonts/ROBOTO-MEDIUM.TTF", 16, 256, 1, "v0123456789.")
	print("Owl Arcade " .. self.version)
	self.program = hg.LoadProgramFromAssets("core/shader/font")
	self.white = {hg.MakeUniformSetValue("u_color", hg.Vec4(1, 1, 1, 1))}
	self.shadow = {hg.MakeUniformSetValue("u_color", hg.Vec4(0, 0, 0, 0.55))}
	self.state = hg.ComputeRenderState(hg.BM_Alpha, hg.DT_Always, hg.FC_Disabled)
	return self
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
	local tv = tv_views[machine.scene]
	self.target_rot = tv and hg.Vec3(hg.Deg(tv.pitch), hg.Deg(tv.yaw), 0) or self.default_rot
	self.target_fov = tv and tv.fov or 28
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

function View:text(id, font, value, x, y, align)
	local pos = hg.Vec3(self.x * x, self.y * y, 0)
	hg.DrawText(id, font, value, self.program, "u_tex", 0, hg.Mat4.Identity,
		pos + hg.Vec3(2, 2, 0), align, hg.DTVA_Center, self.shadow, {}, self.state)
	hg.DrawText(id, font, value, self.program, "u_tex", 0, hg.Mat4.Identity,
		pos, align, hg.DTVA_Center, self.white, {}, self.state)
end

function View:draw(machine, selection, message, seconds, snap)
	local reset
	reset, self.x, self.y = hg.RenderResetToWindow(self.win, self.x, self.y, flags)
	local transform = self.rig:GetTransform()
	local delta = self.target - transform:GetPos().x
	local remaining = snap and 0 or math.exp(-4 * seconds)
	local x = self.target - delta * remaining
	transform:SetPos(hg.Vec3(x, 0, 0))
	local camera = self.camera:GetTransform()
	camera:SetRot(self.target_rot + (camera:GetRot() - self.target_rot) * remaining)
	self.fov = self.target_fov + (self.fov - self.target_fov) * remaining
	self.camera:GetCamera():SetFov(hg.Deg(self.fov))
	self.scene:Update(hg.time_from_sec_f(seconds))

	if self.x > 0 and self.y > 0 then
		local id = hg.SubmitSceneToPipeline(0, self.scene, hg.IntRect(0, 0, self.x, self.y), true,
			self.pipeline, self.res, self.aaa, self.config, self.frame)
		hg.SetView2D(id, 0, 0, self.x, self.y, -1, 1, hg.CF_Depth, hg.Color.Black, 1, 0)
		self:text(id, self.large, machine.name, 0.95, 0.78, hg.DTHA_Right)
		local entries = machine.entries
		for i = 0, math.min(10, #entries) - 1 do
			local item = entries[catalog.wrap(selection + i, #entries)]
			self:text(id, self.small, item.title, 0.05, 0.45 + i * 0.04, hg.DTHA_Left)
		end
		if #entries > 0 then
			self:text(id, self.small, ">>", 0.045, 0.45, hg.DTHA_Right)
		end
		if message then
			self:text(id, self.small, message, 0.5, 0.10, hg.DTHA_Center)
		end
		self:text(id, self.version_font, self.version, 1 - 16 / self.x, 1 - 18 / self.y, hg.DTHA_Right)
	end
	self.frame = hg.Frame()
	hg.UpdateWindow(self.win)
	return math.abs(self.target - x) < 0.15
end

function View:close()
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
