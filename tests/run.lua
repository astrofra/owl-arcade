package.path = "project/?.lua;" .. package.path

local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local catalog = require("catalog")
local commands = require("commands")
local cpc = require("cpc")
local media = require("media")
local download = require("download")
local pouet = require("pouet")
local screenshots = require("screenshots")

local root = paths.absolute("build/test library " .. math.random(10000000, 99999999))
local p = paths.new(root .. "/project", root)
local machines = catalog.machines()
local by_scene = {}
for _, machine in ipairs(machines) do by_scene[machine.scene] = machine end
local passed = 0

local function test(name, fn)
	fn()
	passed = passed + 1
	print("OK", name)
end

test("OpenPBR program, uniforms and texture stages", function()
	local resources = "project/resources/"
	local program = "core/shader/openpbr.hps"
	local uniforms = native.decode(native.read(resources .. program)).uniforms
	local stages = {uBaseOpacityMap = 0, uOcclusionRoughnessMetalnessMap = 1, uNormalMap = 2, uSelfMap = 4, uAmbientMap = 6}
	local checked = 0
	local function validate(material, path)
		assert(material.program == program, path)
		local values = {}
		for _, v in ipairs(material.values) do
			assert(v.type == "vec4" and #v.value == 4, path)
			values[v.name] = v.value
		end
		local ambient = false
		for _, texture in ipairs(material.textures or {}) do
			assert(stages[texture.name] == texture.stage and hg.IsFile(resources .. texture.path), path)
			if texture.name == "uAmbientMap" then
				ambient = true
			end
			if texture.name == "uSelfMap" then
				assert(values.uOpenPBREmission[4] > 0, path)
			end
		end
		for _, uniform in ipairs(uniforms) do
			if uniform.name ~= "uOpenPBRSurface" or ambient then
				assert(values[uniform.name], path .. " missing " .. uniform.name)
			end
		end
		checked = checked + 1
	end
	local files = hg.ListDirRecursive(resources, hg.DE_File)
	for i = 1, #files do
		local path = resources .. files[i].name
		if path:match("%.mat$") then
			validate(native.decode(native.read(path)), path)
		elseif path:match("%.scn$") then
			local scene = native.decode(native.read(path))
			for _, object in ipairs(scene.objects or {}) do
				for _, material in ipairs(object.materials or {}) do
					validate(material, path)
				end
			end
		end
	end
	assert(checked > 0)
	print("OpenPBR materials", checked)
end)

test("Carousel chassis dimensions and projected centres", function()
	require("tests.lineup")(machines)
end)

test("Spotlight bias and depth range cover the carousel and the lit floor", function()
	local scene = native.decode(native.read("project/resources/background.scn"))
	local light = scene.lights[1]
	assert(light.type == "spot" and light.shadow_type == "map")
	-- The OpenPBR vertex shader already offsets receivers for the PCF taps.
	assert(light.shadow_bias > 0 and light.shadow_bias <= 5e-7)
	-- Depth along the spotlight axis during a full carousel sweep, in metres.
	assert(light.shadow_near >= 0.6 and light.shadow_near < 0.75)
	local pitch = hg.Deg(scene.transforms[3].rot[1])
	local floor_depth = scene.transforms[3].pos[2] * math.cos(light.outer_angle) / math.sin(pitch - light.outer_angle)
	assert(light.shadow_far > floor_depth and light.shadow_far <= 5)
	for _, machine in ipairs(machines) do
		if machine.scene == "arcade" or machine.scene == "snk_neo_geo_mvs" then
			local offset = machine.spot_offset
			assert(offset and offset.x > 0 and offset.y == 0 and offset.z < 0)
			local assembly = native.decode(native.read("project/resources/machines/" .. machine.scene .. ".scn"))
			assert(not assembly.lights or #assembly.lights == 0)
		else
			assert(not machine.spot_offset, machine.name)
		end
	end
end)

test("Amiga 500 runtime and glTF include the complete computer", function()
	local resources = "project/resources/"
	local assembly = native.decode(native.read(resources .. "machines/commodore_amiga_500.scn"))
	local prop = "props/a500_cpu/a500_cpu.scn"
	local instances = {}
	for _, instance in ipairs(assembly.instances) do
		instances[instance.name] = true
	end
	assert(instances[prop] and instances["props/monitor/monitor.scn"] and instances["props/joystick/joystick.scn"])
	local computer = native.decode(native.read(resources .. prop))
	local gltf = native.decode(native.read("works/models/commodore_amiga_500/machine.gltf"))
	local meshes = {}
	for _, mesh in ipairs(gltf.meshes) do
		meshes[mesh.name] = mesh
	end
	local height, exported
	for _, node in ipairs(assembly.nodes) do
		assert(node.name ~= "floor_contact")
		if node.name == "a500_cpu" then
			height = assembly.transforms[node.components[1] + 1].pos[2]
		end
	end
	for _, node in ipairs(gltf.nodes) do
		if node.name == "a500_cpu" then exported = node.translation[2] end
	end
	assert(height > 0 and math.abs(height - exported) < 1e-6 and not meshes["props/primitives/ground.geo"])
	local atlas = "props/a500_cpu/a500_ao.png"
	local profile = native.decode(native.read(resources .. atlas .. ".meta")).profiles.default
	assert(profile.compression == "BC4" and profile.srgb == 0 and profile["generate-mips"])
	for _, file in ipairs({atlas, "props/a500_cpu/amiga_case_grey-light.png", "props/a500_cpu/case_orm.png"}) do
		local width, height = string.unpack(">I4I4", native.read(resources .. file), 17)
		assert(width == 2048 and height == 2048, file)
	end
	assert(#computer.objects == 23)
	for _, obj in ipairs(computer.objects) do
		local mesh = meshes[obj.name]
		assert(hg.IsFile(resources .. obj.name) and mesh, obj.name)
		for _, material in ipairs(obj.materials) do
			local ao, surfaceUV, shell
			for _, texture in ipairs(material.textures) do
				if texture.name == "uAmbientMap" then
					ao = texture.path
				elseif texture.path == "props/a500_cpu/case_orm.png" then
					shell = true
				end
			end
			for _, uniform in ipairs(material.values) do
				if uniform.name == "uOpenPBRSurface" then
					surfaceUV = uniform.value[3]
				end
			end
			assert(surfaceUV == (shell and 1 or 0), obj.name)
			assert(ao == atlas, obj.name)
		end
		for _, part in ipairs(mesh.primitives) do
			local uv = gltf.accessors[part.attributes.TEXCOORD_1 + 1]
			assert(uv.count == gltf.accessors[part.attributes.POSITION + 1].count, obj.name)
			for i = 1, 2 do
				assert(uv.min[i] >= 0 and uv.max[i] <= 1, obj.name)
			end
			local ao = gltf.materials[part.material + 1].occlusionTexture
			assert(ao.texCoord == 1, obj.name)
			local image = gltf.images[gltf.textures[ao.index + 1].source + 1]
			assert(image.uri == "../../../project/resources/" .. atlas, obj.name)
		end
	end
	local cover, shells = nil, 0
	for _, mat in ipairs(gltf.materials) do
		local pbr = mat.pbrMetallicRoughness
		if mat.name == "a500_top" then cover = mat end
		if pbr.baseColorTexture and (mat.name == "a500_top" or mat.name == "a500_case") then
			shells = shells + 1
			assert(pbr.baseColorTexture.texCoord == 1 and pbr.metallicRoughnessTexture.texCoord == 1)
		elseif pbr.baseColorTexture then
			assert((pbr.baseColorTexture.texCoord or 0) == 0, mat.name)
		end
	end
	assert(shells == 2 and (cover.normalTexture.texCoord or 0) == 0)
	local tex = gltf.textures[cover.normalTexture.index + 1]
	local sampler = gltf.samplers[tex.sampler + 1]
	assert(sampler.wrapS == 33071 and sampler.wrapT == 33071, "Amiga logo must not repeat")
end)

test("Arcade uses the MAME library and exports a backlit marquee", function()
	local arcade = by_scene.arcade
	assert(arcade.scene == "arcade" and arcade.folder == "mame" and arcade.launcher)
	local resources = "project/resources/"
	local assembly = native.decode(native.read(resources .. "machines/arcade.scn"))
	local cabinet = native.decode(native.read(resources .. assembly.instances[1].name))
	assert(not cabinet.instances, "Lua attaches the CRT separately")
	local gltf = native.decode(native.read("works/models/arcade/machine.gltf"))
	assert(#gltf.meshes == 1 and gltf.meshes[1].name == cabinet.objects[1].name)
	for _, part in ipairs(gltf.meshes[1].primitives) do
		local mat = gltf.materials[part.material + 1]
		if mat.name == "marquee" then
			assert(mat.emissiveTexture.index == mat.pbrMetallicRoughness.baseColorTexture.index)
			assert(mat.emissiveFactor[1] > 0)
			return
		end
	end
	error("Missing marquee in the arcade export")
end)

test("Neo Geo cabinet has separate controls, a backlit marquee and a credited export", function()
	local id = "snk_neo_geo_mvs"
	local entry = by_scene[id]
	assert(entry and not entry.launcher and entry.height_mm and entry.display_scale)
	local dir = "works/models/" .. id .. "/"
	local gltf = native.decode(native.read(dir .. "machine.gltf"))
	local credit = native.read(dir .. "attribution.txt"):gsub("%s+", " "):gsub(" $", "")
	assert(credit:find("Ricardo Reis dos Santos", 1, true) and gltf.asset.copyright == credit)
	assert(gltf.buffers[1].byteLength == #native.read(dir .. "machine.bin"))
	local counts, marquee = {}, false
	for _, mesh in ipairs(gltf.meshes) do
		local count = 0
		for _, part in ipairs(mesh.primitives) do
			local mat = gltf.materials[part.material + 1]
			if mat.name == "MVS_Marquee" then
				marquee = mat.emissiveTexture and mat.emissiveFactor[1] > 0
			end
			count = count + gltf.accessors[part.indices + 1].count // 3
		end
		counts[mesh.name] = count
	end
	local prefix = "props/" .. id .. "/MVS_"
	assert(marquee and counts[prefix .. "Cabinet.geo"])
	-- Each round control has at least ten bands of 48 quads.
	assert(counts[prefix .. "Buttons.geo"] >= 15 * 10 * 48 * 2)
	assert(counts[prefix .. "Joysticks.geo"] >= 2 * 10 * 48 * 2)
end)

test("Mega Drive II assembly keeps one cartridge and two wired controllers", function()
	local id = "sega_megadrive"
	local entry = by_scene[id]
	assert(entry and entry.name == "Sega Mega Drive" and entry.launcher and entry.folder == id)
	local resources = "project/resources/"
	local assembly = native.decode(native.read(resources .. "machines/" .. id .. ".scn"))
	local console = native.decode(native.read(resources .. assembly.instances[1].name))
	assert(#assembly.instances == 2 and assembly.instances[2].name == "props/tv_medium_size/tv_medium_size.scn")
	local gltf = native.decode(native.read("works/models/" .. id .. "/machine.gltf"))
	local meshes = {}
	for _, mesh in ipairs(gltf.meshes) do meshes[mesh.name] = mesh end
	assert(#console.objects == 10 and #gltf.meshes == #console.objects + 1)
	for _, object in ipairs(console.objects) do
		assert(hg.IsFile(resources .. object.name) and meshes[object.name], object.name)
	end
	local dir = "props/" .. id .. "/MD_"
	for _, part in ipairs({"Cartridge", "Pad_1", "Pad_2", "Lead_1", "Lead_2"}) do
		assert(meshes[dir .. part .. ".geo"], part)
	end
	local chassis = meshes[dir .. "Chassis.geo"]
	local bounds = gltf.accessors[chassis.primitives[1].attributes.POSITION + 1]
	assert(math.abs(bounds.max[1] - bounds.min[1] - 0.220) < 0.001)
	assert(math.abs(bounds.max[3] - bounds.min[3] - 0.212) < 0.001)
	assert(math.abs(bounds.max[2] - 0.059) < 0.001)
end)

test("SNES cartridge is seated and independently movable in HARFANG and glTF", function()
	local prop = native.decode(native.read("project/resources/props/snes/snes.scn"))
	local gltf = native.decode(native.read("works/models/nintendo_snes/machine.gltf"))
	local exported = {}
	for _, node in ipairs(gltf.nodes) do exported[node.name] = node end
	local bounds = {}
	for _, node in ipairs(prop.nodes) do
		local object = prop.objects[node.components[3] + 1]
		local pos = prop.transforms[node.components[1] + 1].pos
		local part = exported[node.name]
		local mesh = gltf.meshes[part.mesh + 1]
		assert(mesh.name == object.name and hg.IsFile("project/resources/" .. object.name))
		assert(math.abs(pos[1] - part.translation[1]) < 1e-6 and math.abs(pos[2] - part.translation[2]) < 1e-6)
		assert(math.abs(pos[3] + part.translation[3]) < 1e-6)
		local box = gltf.accessors[mesh.primitives[1].attributes.POSITION + 1]
		bounds[node.name] = {bottom = pos[2] + box.min[2], top = pos[2] + box.max[2]}
	end
	local cart, shell = bounds.SNES_Cartridge, bounds.SNES
	assert(exported.SNES_Cartridge.mesh ~= exported.SNES.mesh)
	assert(shell.top < 0.075 and shell.top - cart.bottom > 0.04)
	assert(cart.top - shell.top > 0.045 and cart.top - shell.top < 0.05)
end)

test("credited glTF assemblies retain their runtime meshes, displays and attributions", function()
	local displays = {
		atari_800_xl = "tv_vintage",
		commodore_amiga_cd32 = "monitor",
		nintendo_nes = "tv_vintage",
		sega_dreamcast = "tv_medium_size",
		sega_master_system = "tv_medium_size",
		sharp_x68000 = "monitor_cctv",
		sinclair_zx_spectrum_128k = "tv_medium_size"
	}
	local resources = "project/resources/"
	for id, display in pairs(displays) do
		assert(by_scene[id], id)
		local assembly = native.decode(native.read(resources .. "machines/" .. id .. ".scn"))
		assert(#assembly.instances == 2 and assembly.instances[1].name == "props/" .. id .. "/" .. id .. ".scn")
		assert(assembly.instances[2].name == "props/" .. display .. "/" .. display .. ".scn")
		local dir = "works/models/" .. id .. "/"
		local gltf = native.decode(native.read(dir .. "machine.gltf"))
		local credit = native.read(dir .. "attribution.txt"):gsub("%s+", " "):gsub(" $", "")
		assert(credit:find("https://creativecommons.org/licenses/by/4.0/", 1, true))
		assert(gltf.asset.copyright == credit, id)
		assert(gltf.buffers[1].byteLength == #native.read(dir .. "machine.bin"))
		local meshes = {}
		for _, mesh in ipairs(gltf.meshes) do meshes[mesh.name] = mesh end
		for _, instance in ipairs(assembly.instances) do
			local prop = native.decode(native.read(resources .. instance.name))
			for _, object in ipairs(prop.objects) do
				assert(meshes[object.name] and hg.IsFile(resources .. object.name), object.name)
				meshes[object.name] = nil
			end
		end
		assert(not next(meshes), id)
		for _, image in ipairs(gltf.images) do
			assert(hg.IsFile(dir .. image.uri), image.uri)
		end
	end
end)

test("CRT overlays share the runtime boot textures", function()
	for _, machine in ipairs(machines) do
		if machine.scene then
			local dir = "project/resources/screens/" .. machine.scene .. "/"
			local png = native.read(dir .. "boot.png")
			assert(png:sub(1, 8) == "\137PNG\r\n\26\n", dir)
			assert(hg.IsFile(dir .. "Screen.geo"), dir)
			local glb = native.read("works/models/" .. machine.scene .. "/screen.glb")
			assert(glb:find(png, 1, true), machine.scene .. " needs a new screen.glb export")
		end
	end
end)

test("per-user display settings and non-destructive INI loading", function()
	local settings = require("settings")
	assert(p.settings == root .. "/owl-arcade.ini")
	assert(settings.load(p).display.fullscreen)
	assert(native.read(p.settings):find("fullscreen = true", 1, true))
	local custom = "\239\187\191[Display]\r\n FullScreen = FaLSe ; windowed\r\n[other]\r\nfullscreen = true\r\n"
	native.write(p.settings, custom)
	assert(not settings.load(p).display.fullscreen)
	assert(native.read(p.settings) == custom)
	native.write(p.settings, "[display]\nfullscreen=0\n")
	assert(not settings.load(p).display.fullscreen)
	native.write(p.settings, "[other]\nfullscreen=false\n")
	assert(settings.load(p).display.fullscreen)
	native.write(p.settings, "[display]\nfullscreen=invalid\n")
	assert(settings.load(p).display.fullscreen)
end)

test("logo stays opaque for three seconds after loading", function()
	local splash = setmetatable({age = 0}, require("splash"))
	local opacity
	function splash:draw(_, _, progress, alpha)
		assert(progress == 1)
		opacity = alpha
	end
	for _ = 1, 24 do
		assert(not splash:fade(0, nil, 0.125))
		assert(opacity == 1 and not splash:show_menu())
	end
	assert(not splash:fade(0, nil, 0.35))
	assert(math.abs(opacity - 0.5) < 0.001 and splash:show_menu())
	assert(splash:fade(0, nil, 0.35))
end)

test("only Shift+Escape requests an Owl Arcade exit", function()
	local down, pressed = {}, {}
	local view = setmetatable({keyboard = {
		Down = function(_, key) return down[key] end,
		Pressed = function(_, key) return pressed[key] end
	}}, require("view"))
	pressed[hg.K_Escape] = true
	assert(not view:quit_requested())
	down[hg.K_LCtrl] = true
	assert(not view:quit_requested())
	down[hg.K_LCtrl] = nil
	for _, shift in ipairs({hg.K_LShift, hg.K_RShift}) do
		down[shift] = true
		assert(view:quit_requested())
		down[shift] = nil
	end
	pressed[hg.K_Escape], down[hg.K_LShift] = nil, true
	assert(not view:quit_requested())
end)

test("carousel footer aligns the settings shortcut and version", function()
	local view = setmetatable({version = "v1.0.1", footer_font = {}}, require("view"))
	local labels
	function view:text(_, font, value, x, y, align)
		assert(font == self.footer_font)
		labels[value] = {x = x, y = y, align = align}
	end
	for _, scale in ipairs({1, 1.5}) do
		view.x, view.y, view.ui_scale = 1280 * scale, 720 * scale, scale
		labels = {}
		view:draw_footer(0, true)
		local hint, version = labels["F10 Settings"], labels[view.version]
		assert(hint.y == version.y and hint.y > 0.9 and hint.y < 1)
		assert(hint.align == hg.DTHA_Left and version.align == hg.DTHA_Right)
		assert(hint.x > 0 and hint.x < 0.1 and math.abs(hint.x + version.x - 1) < 1e-6)
		labels = {}
		view:draw_footer(0)
		assert(labels[view.version] and not labels["F10 Settings"])
	end
end)

test("menu scroll, wrap and short lists", function()
	local view = setmetatable({menu_age = 0, row_shift = 0, direction = 0, x = 1280, ui_scale = 1,
		icons = {}, mono = {}}, require("view"))
	function view:badge() end
	function view:short_title(title) return title end
	local machine = {name = "CPC", entries = {}}
	local labels, selected
	function view:text(_, font, value, _, _, _, opacity, accent)
		assert(opacity >= 0 and opacity <= 1)
		if font == self.icons or font == self.mono then return end
		if opacity > 0 then
			labels[#labels + 1] = value
			if accent and value ~= ">>" then
				assert(not selected)
				selected = value
			end
		end
	end
	local function draw(selection, dt)
		labels, selected = {}, nil
		view:draw_menu(0, machine, selection, dt)
		return table.concat(labels, " ")
	end
	assert(draw(1, 1) == "CPC")
	machine.entries[1] = {title = "A"}
	view:scroll(1)
	assert(draw(1, 0.02) == "CPC A >>" and view.row_shift == 0)
	machine.entries[2] = {title = "B"}
	machine.entries[3] = {title = "C"}
	for _, step in ipairs({-1, 1}) do
		local index = step < 0 and 3 or 1
		view:scroll(step)
		draw(index, 1 / 60)
		assert(selected == machine.entries[index].title)
		assert(view.row_shift * step > 0 and math.abs(view.row_shift) < 1)
		assert(draw(index, 0.5) == (step < 0 and "CPC C A B >>" or "CPC A B C >>"))
	end
end)

test("party, votes, year and title move together and reserve columns for missing data", function()
	local view = setmetatable({menu_age = 0, row_shift = 0, direction = 0, x = 1280, ui_scale = 1,
		hint = {}, small = {}}, require("view"))
	local machine = {name = "Amiga", entries = {
		{title = "First", year = "1992", party_place = 2, voteup = 175},
		{title = "Local"}, {title = "Third", year = "2019", voteup = 0}
	}}
	local labels, badges = {}, {}
	function view:short_title(title) return title end
	function view:badge(_, x, y, value, color, opacity)
		badges[#badges + 1] = {x = x, y = y, value = value, opacity = opacity}
	end
	function view:text(_, font, value, x, y, align, opacity, accent)
		-- A short list also draws a fading copy at the opposite edge.
		if not accent and labels[value] and labels[value].accent then return end
		labels[value] = {font = font, x = x, y = y, opacity = opacity, accent = accent}
	end
	view:draw_menu(0, machine, 1, 0.15)
	local year, title = labels["1992"], labels.First
	assert(labels["TOP RATED"] and badges[1].value == 2 and badges[2].value == 175)
	assert(badges[1].x < badges[2].x and badges[2].x < year.x)
	assert(badges[1].y == title.y and badges[2].opacity == title.opacity)
	assert(not badges[3].value and not badges[4].value and not badges[5].value and badges[6].value == 0)
	assert(year.font == view.hint and title.font == view.small and year.x < title.x)
	assert(year.y == title.y and year.opacity == title.opacity and year.accent and title.accent)
	assert(math.abs((title.x - year.x) - (labels.Third.x - labels["2019"].x)) < 1e-6)
	machine.sort_mode = "newest"
	view:draw_menu(0, machine, 1, 1)
	assert(labels.NEWEST)
	assert(labels.Local.x == labels.First.x and labels.Local.x == labels.Third.x)
	labels = {}
	view:scroll(-1)
	view:draw_menu(0, machine, 3, 0.01)
	assert(labels["2019"].y == labels.Third.y and labels["2019"].accent)
end)

test("carousel sorts by votes or full release date and preserves the mode on reload", function()
	local home = paths.new(p.project, root .. "/carousel sorting")
	local machine = {name = "CPC", folder = "amstrad_cpc"}
	local entries = {}
	for i, info in ipairs({
		{10, "2024-01-30", 97}, {2, "2024-10-12", 98}, {2, "2024-10-21", 99},
		{2, "2024-00-00", 4}, {0, "2023", 5}, {0}
	}) do
		local name = i .. ".dsk"
		local file = "_pouet/" .. name
		native.write(home.roms .. "amstrad_cpc/" .. file, "disk")
		entries[i] = {id = i, title = name, source = "pouet", filename = {file},
			voteup = info[1], released = info[2], year = media.year(info[2]), party_place = info[3]}
	end
	local manifest = {platforms = {amstrad_cpc = entries}}
	local function order()
		local result = {}
		for i, item in ipairs(machine.entries) do result[i] = item.id end
		return table.concat(result)
	end
	catalog.load(home, {machine}, manifest)
	assert(machine.sort_mode == "votes" and order() == "132456")
	assert(not entries[1].party_place and not entries[2].party_place and not entries[3].party_place)
	assert(entries[4].party_place == 4 and entries[5].party_place == 5)
	catalog.sort(machine, "newest")
	assert(order() == "321456" and machine.default_selection == 1)
	catalog.load(home, {machine}, manifest)
	assert(order() == "321456" and machine.sort_mode == "newest")
	catalog.sort(machine, "votes")
	assert(order() == "132456")
end)

test("preflight and isolated paths", function()
	assert(hg.IsPathAbsolute(p.home) and p.assets == root .. "/project/assets_compiled")
	local errors, warnings = catalog.preflight(p, machines)
	assert(#errors >= 5 and #warnings >= 5)
	assert(hg.IsDir(p.roms .. "mame") and hg.IsDir(p.roms .. "amiga"))
	assert(#machines == 18)
	for i = 2, #machines do
		assert(machines[i - 1].name < machines[i].name)
	end
	assert(catalog.wrap(0, 3) == 3 and catalog.wrap(4, 3) == 1 and catalog.wrap(-1, 0) == 1)
	assert(paths.media_path(root, "sub/file.dsk"))
	for _, name in ipairs({"../test", "C:/bad", "sub/../test", "foo\\bad", "/absolute", "sub/NUL.txt"}) do
		assert(not paths.media_path(root, name))
	end
end)

test("cache loading, natural order, grouped Amiga disks and MAME XML", function()
	native.write(p.xml, '<menu><game name="abc"><description>A &amp; B</description><year>1986</year></game></menu>')
	native.write(p.roms .. "mame/abc.zip", "")
	native.write(p.roms .. "amstrad_cpc/.gitkeep", "")
	native.write(p.roms .. "amstrad_cpc/Demo 10.dsk", "")
	native.write(p.roms .. "amstrad_cpc/_pouet/demo/Demo 2.dsk", "")
	native.write(p.roms .. "amiga/Owl (Disk 1 of 2).adf", "")
	native.write(p.roms .. "amiga/Owl (Disk 2 of 2).adf", "")
	native.write(p.manifest, native.encode({platforms = {amstrad_cpc = {
		{title = "Demo 2", filename = {"_pouet/demo/Demo 2.dsk"}},
		{title = "Missing", filename = {"unknown.dsk"}}
	}}}))
	local counts = catalog.load(p, machines, pouet.load(p))
	assert(counts.amstrad_cpc == 1 and counts.amiga == 0)
	local cpc_entries = by_scene.amstrad_cpc_464.entries
	assert(#cpc_entries == 2 and cpc_entries[1].title == "Demo 2")
	assert(by_scene.arcade.entries[1].title == "A & B")
	assert(by_scene.arcade.entries[1].year == "1986")
	assert(not cpc_entries[1].year and not media.year("198?"))
	local amiga = by_scene.commodore_amiga_500.entries[1]
	assert(amiga.title == "Owl" and #amiga.filename == 2)
	local process, err = commands.start(p, by_scene.arcade, by_scene.arcade.entries[1])
	assert(not process and err:find("mame.exe", 1, true))
end)

test("standard and extended CPC disks, CP/M and BASIC loaders", function()
	local record = "\0PHX        \0\0\0\16\2\3" .. string.rep("\0", 14)
	local function pad(value, size)
		return value .. string.rep("\0", size - #value)
	end
	for _, header in ipairs({"EXTENDED CPC DSK File", "MV - CPCEMU Disk-File"}) do
		local data = pad(pad(header, 48) .. string.pack("<BBI2B", 1, 1, 768, 3), 512)
		local names = cpc.directory(data .. pad(record, 512))
		assert(#names == 1 and cpc.autocmd(names, "phX.dsk") == 'run"PHX')
	end
	assert(cpc.autocmd({"DISC.BIN"}, "Gryzor.dsk") == "|cpm")
	assert(cpc.autocmd({"DISC.BIN", "DEMO.BAS"}, "Demo.dsk") == 'run"DEMO')
end)

test("fullscreen WinUAE, MAME, Caprice32 and Plus arguments", function()
	for _, name in ipairs({"winuae/winuae64.exe", "winuae/roms/Kickstart 1.3 (34.5).rom", "mame/mame.exe",
		"caprice/cap32.exe", "caprice/cap32.cfg"}) do
		native.write(p.emulators .. name, "[system]\nmodel=2\n")
	end
	local amiga = commands.build(p, "amiga", by_scene.commodore_amiga_500.entries[1].filename)
	assert(amiga[4]:find("Kickstart 1.3", 1, true) and amiga[#amiga - 1] == "-1")
	assert(amiga[6] == "gfx_fullscreen_amiga=fullwindow" and amiga[8] == "gfx_fullscreen_picasso=fullwindow")
	local mame = commands.build(p, "mame", {"abc.zip"})
	assert(mame[3] == p.roms .. "mame" and mame[4] == "-nowindow" and mame[5] == "-noswitchres" and mame[6] == "abc")
	local args, dir = commands.build(p, "amstrad_cpc", {"Demo 10.dsk"})
	assert(dir == p.emulators .. "caprice" and args[4] == "|cpm")
	assert(args[5] == "--override=video.scr_window=0" and args[6]:match("Demo 10.dsk$"))
	native.write(p.roms .. "amstrad_cpc/demo.cpr", "cartridge")
	local plus = commands.build(p, "amstrad_cpc", {"demo.cpr"})
	assert(#plus == 4 and plus[3] == "--override=video.scr_window=0")
	assert(native.read(plus[2]:match("=(.+)")):find("model=3"))
	assert(native.read(dir .. "/cap32.cfg") == "[system]\nmodel=2\n")
end)

test("emulator launch waits for black and fades back to the same selection", function()
	local play = require("emulator").play
	local machine = {launcher = true, entries = {{}, {filename = {"demo.adf"}}}}
	local view = {keyboard = {Update = function() end}, win = {}}
	local is_open, tick, update, start = hg.IsWindowOpen, hg.TickClock, hg.UpdateWindow, commands.start
	local focus, size = hg.WindowHasFocus, hg.GetWindowFrameBufferSize
	local phase, last, frames, failure, polls, closing
	hg.IsWindowOpen = function(win) return win == view.win and not (closing and polls >= 2) end
	hg.TickClock = function() return hg.time_from_ms(25) end
	hg.UpdateWindow = function()
		if phase == 2 then polls = polls + 1 end
	end
	hg.WindowHasFocus = function(win) return win == view.win and polls >= 3 end
	hg.GetWindowFrameBufferSize = function() return true, polls >= 4 and 1280 or 0, 720 end
	function view:draw(selected, index, message, _, alpha)
		assert(selected == machine and index == 2 and alpha >= 0 and alpha <= 1)
		assert(phase == 0 and alpha >= last or phase == 2 and alpha <= last)
		assert(message == (phase == 2 and failure or nil))
		if phase == 2 then
			assert(polls == 4, "Fade started before the window was ready")
			if frames < 5 then assert(alpha == 1) end
			if frames == 23 then assert(math.abs(alpha - 0.5) < 0.001) end
		end
		last, frames = alpha, frames + 1
	end
	function view:black()
		assert(last == 1 and (phase == 1 or frames > 5))
		phase, frames = phase + 1, 0
	end
	commands.start = function(_, selected, entry)
		assert(phase == 1 and selected == machine and entry == machine.entries[2])
		if failure then return nil, failure end
		local child = native.spawn_emulator({paths.absolute(arg[-1]), "-e", "os.exit(0)"}, root)
		assert(not pcall(native.cancel_worker, child))
		return child
	end
	assert(play(view, p, machine, 3) == "No media selected")
	for attempt = 1, 3 do
		phase, last, frames, polls = 0, 0, 0, 0
		failure = attempt == 2 and "Missing emulator" or nil
		closing = attempt == 3
		assert(play(view, p, machine, 2) == failure)
		assert(phase == 2)
		if closing then
			assert(last == 1 and frames == 0)
		else
			assert(last == 0 and frames >= 42 and frames <= 43)
		end
	end
	hg.IsWindowOpen, hg.TickClock, hg.UpdateWindow, commands.start = is_open, tick, update, start
	hg.WindowHasFocus, hg.GetWindowFrameBufferSize = focus, size
end)

test("compressed dumps and invalid archives", function()
	for _, ext in ipairs({"gz", "xz"}) do
		local total = 0
		native.visit_dump("tests/fixtures/dump.json." .. ext, function(prod)
			assert(prod.name == "Sample")
			total = total + 1
		end)
		assert(total == 1)
	end
	assert(not pcall(native.zip, p.roms .. "mame/abc.zip"))
	assert(not media.prepare("amiga", "tests/fixtures/disks.zip", root))
	local path = media.prepare("amstrad_cpc", "tests/fixtures/disks.zip", root)
	assert(path == root .. "/Demo (Disk 1 Side A).dsk" and native.read(path) == "test media A")
end)

test("rank, retry, recursive links, mirror fallback, partial refresh and ZIP cache", function()
	local dump = root .. "/local.json"
	local function prod(id, name, platform, rank, uri)
		return {id = id, name = name, platforms = {{name = platform}}, rank = rank, download = uri}
	end
	local base = "https://example.invalid/"
	native.write(dump, native.encode({prods = {
		prod("1", "Other", "Amiga AGA", 1, base .. "other.adf"),
		prod("2", "Second", "Amstrad CPC", 20, base .. "page"),
		prod("3", "First", "Amstrad CPC", 10, base .. "fail.dsk"),
		prod("4", "Amiga", "Amiga OCS/ECS", 1, base .. "first.adf"),
		prod("5", "Missing", "Amstrad CPC", 1)
	}}))
	local data = pouet.update(p, {dump = dump, metadata = true, limit = 1})
	assert(data.platforms.amstrad_cpc[1].title == "First" and data.platforms.amiga[1].id == "4")
	local calls = {}
	local function get(url)
		table.insert(calls, url)
		if url == base .. "page" then
			return '<a href="level2">Next</a>', "text/html", "", url
		elseif url == base .. "level2" then
			return "<a href='https://files.scene.org/view/demo.zip'>Zip</a>", "text/html", "", url
		elseif url == "https://files.scene.org/get:de-https/demo.zip" then
			return native.read("tests/fixtures/disks.zip"), "application/zip", 'filename="../demo.zip"', url
		end
		error("unavailable")
	end
	local opts = {dump = dump, keys = {"amstrad_cpc"}, limit = 1, get = get}
	local result = pouet.update(p, opts)
	local entry = result.platforms.amstrad_cpc[1]
	assert(entry.title == "Second" and entry.launchable and #calls == 5)
	assert(entry.download.local_archive == "_pouet/2-second/demo.zip")
	assert(native.read(p.roms .. "amstrad_cpc/" .. entry.filename[1]) == "test media A")
	assert(result.platforms.amiga[1].title == "Amiga")
	assert(download.filename(base .. "fetch.php?media=tmp%3Ademo.zip") == "demo.zip")
	assert(pouet.update(p, opts).platforms.amstrad_cpc[1].download.status == "cached")
end)

-- Small, uncompressed archives for nested ROM tests. No game data or external ZIP tool.
local function zip(files)
	local data, directory, count = "", "", 0
	for name, bytes in pairs(files) do
		local header = string.pack("<I2I2I2I2I2I4I4I4I2I2", 20, 0, 0, 0, 0,
			native.crc32(bytes), #bytes, #bytes, #name, 0)
		directory = directory .. "PK\1\2" .. string.pack("<I2", 20) .. header
			.. string.pack("<I2I2I2I4I4", 0, 0, 0, 0, #data) .. name
		data = data .. "PK\3\4" .. header .. name .. bytes
		count = count + 1
	end
	return data .. directory .. "PK\5\6" .. string.pack("<I2I2I2I2I4I4I2", 0, 0, count, count, #directory, #data, 0)
end

-- A minimal reset vector at $8000 and a short loop. No commercial cartridge data.
local function snes_probe(hirom)
	local bank = hirom and 0x8000 or 0
	local code = "\x78\x80\xfe"
	local header = string.char(hirom and 0x21 or 0x20)
	return string.rep("\0", bank) .. code .. string.rep("\0", 0x7fd5 - #code)
		.. header .. string.rep("\0", 0x7ffc - 0x7fd6) .. "\0\x80\0\0"
end

local function nes_probe(flags, format, counts, program)
	local header = "NES\x1a" .. string.char(program or 1, 0, flags or 0, format or 0, 0, counts or 0)
	return header .. string.rep("\0", 6) .. "\x4c\0\x80" .. string.rep("\0", 16377) .. "\0\x80\0\0"
end

local function vcs_probe(size, vector)
	-- JMP $F000 followed by padding and mirrored reset/IRQ vectors.
	return "\x4c\0\xf0" .. string.rep("\0", size - 7) .. string.pack("<I2I2", vector or 0xf000, 0xf000)
end

local function apple_disk(value)
	return "\1\x4c\1\8" .. string.rep(value or "\0", 143360 - 4)
end

local function apple_woz()
	local body = "INFO" .. string.pack("<I4", 60) .. "\2\1" .. string.rep("\0", 58)
		.. "TMAP" .. string.pack("<I4", 160) .. string.rep("\xff", 160)
		.. "TRKS" .. string.pack("<I4", 1280) .. string.rep("\0", 1280)
	return "WOZ2\xff\n\r\n" .. string.pack("<I4", native.crc32(body)) .. body
end

local function cdi_probe(version)
	-- DiscJuggler 2/3 store the session offset from the start, 3.5 from EOF.
	local offset = version == 6 and 12 or 2352
	return string.rep("\0", 2352) .. string.pack("<I4I4I4", 2, 0x80000000 + version, offset)
end

local pcfx_cue = 'FILE "demo.bin" BINARY\n  TRACK 01 MODE1/2048\n    INDEX 01 00:00:00\n' ..
	'  TRACK 02 AUDIO\n    INDEX 01 00:00:02\n'
local pcfx_bin = "PC-FX:Hu_CD-ROM" .. string.rep("\0", 2 * 2048 - 15) .. string.rep("\1", 2352)

test("All machines rebuilds the old Pouet index, keeps each target separate and resumes", function()
	local home = paths.new(p.project, root .. "/all platforms")
	local filename = "pouetdatadump-prods-20261230.json"
	local dump = home.cache .. filename
	local prods, expected = {}, {}
	local function add(key, id, category, ext, votes)
		prods[#prods + 1] = {id = id, name = "Title " .. id, voteup = votes or 10,
			platforms = {{name = category}}, releaseDate = "1995-08-03",
			download = "https://example.invalid/" .. id .. "." .. ext}
		if key then expected[key] = tostring(id) end
	end
	add("apple_2", 1, "Apple II", "woz")
	add("atari_800_xl", 2, "Atari XL/XE", "xex")
	add("atari_vcs_2600", 3, "Atari VCS", "a26")
	add("commodore_64", 4, "Commodore 64", "d64")
	add("commodore_amiga_cd32", 75945, "Amiga OCS/ECS", "zip")
	add("nec_pcfx", 92977, "Wild", "zip")
	add("nintendo_nes", 5, "NES/Famicom", "nes")
	add("snk_neo_geo_mvs", 59253, "Wild", "zip")
	add("sega_dreamcast", 6, "Dreamcast", "cdi")
	add("sega_master_system", 7, "SEGA Master System", "sms")
	add("sharp_x68000", 94992, "Wild", "xdf")
	add("sinclair_zx_spectrum_128k", 8, "ZX Spectrum", "tap")
	add("nintendo_snes", 9, "SNES/Super Famicom", "sfc")
	add("tandy_trs_80", 51828, "TRS-80/CoCo/Dragon", "cas")
	add(nil, 10, "Wild", "zip", 100)
	add(nil, 11, "TRS-80/CoCo/Dragon", "zip", 100)
	add(nil, 12, "Commodore 64", "pdf", 100)
	add(nil, 13, "Commodore 64", "prg", 5)
	native.write(dump, native.encode({prods = prods}))
	native.write(home.dump, native.encode({filename = filename}))
	native.write(dump .. ".index.json", native.encode({version = 2,
		amstrad_cpc = {}, amiga = {}, mame = {}, sega_megadrive = {}}))
	local calls, state = 0
	local opts = {resume = true, keys = {"all", "both", "apple_2"}, ranking = "thumbs", limit = 1,
		progress = function(s) state = s end,
		get = function(url, staging, disc)
			calls = calls + 1
			if url:match("%.sms$") then
				return "\xf3" .. string.rep("\0", 254), "application/octet-stream", "", url
			end
			if url:match("%.sfc$") then return snes_probe(), "application/octet-stream", "", url end
			if url:match("%.nes$") then return nes_probe(), "application/octet-stream", "", url end
			if url:match("%.woz$") then return apple_woz(), "application/octet-stream", "", url end
			if url:match("%.a26$") then return vcs_probe(4096), "application/octet-stream", "", url end
			if url:match("%.d64$") then return string.rep("\0", 174848), "application/octet-stream", "", url end
			if url:match("%.cdi$") then return cdi_probe(5), "application/octet-stream", "", url end
			if url:match("%.zip$") then
				local bytes = zip({["media.iso"] = "mock disc"})
				if url:match("/92977%.zip$") then
					bytes = zip({["fx/demo.cue"] = pcfx_cue, ["fx/demo.bin"] = pcfx_bin})
				end
				if disc then
					native.write(staging, bytes)
					return bytes:sub(1, 32), "application/zip", "", url, true
				end
				return bytes, "application/zip", "", url
			end
			return "test", "application/octet-stream", "", url
		end}
	local data = pouet.update(home, opts)
	assert(calls == 14 and state.total == 14 and state.done == 14 and state.ready == 7 and state.failed == 0)
	local list = catalog.machines()
	local counts = catalog.load(home, list, data)
	for i, machine in ipairs(list) do
		local key = machine.folder
		assert(key == pouet.all[i] and pouet.labels[key] and media.platforms[key])
		if not expected[key] then
			assert(counts[key] == 0)
		else
			local entry = machine.entries[1]
			assert(counts[key] == 1 and entry.id == expected[key], key)
			local ready = key == "sega_master_system" or key == "nintendo_snes" or key == "nintendo_nes" or key == "apple_2"
				or key == "sega_dreamcast" or key == "commodore_64" or key == "atari_vcs_2600"
			assert(entry.launchable == ready, key)
			local filename = key == "nec_pcfx" and "demo.cue" or entry.download.url:match("[^/]+$")
			assert(entry.year == "1995" and entry.filename[1]:match("[^/]+$") == filename)
		end
	end
	assert(not pcall(pouet.update, home, {keys = {"unknown"}}))
	pouet.update(home, opts)
	assert(calls == 14 and state.cached == 14)
	opts.keys, opts.ranking = {"nec_pcfx"}, "party"
	assert(#pouet.update(home, opts).platforms.nec_pcfx == 1 and state.total == 1 and state.cached == 1)
end)

test("A broken staged ZIP cannot replace a saved download", function()
	local folder, url = root .. "/staged archive", "https://example.invalid/disc.zip"
	local target = folder .. "/disc.zip"
	local archive = zip({["media.iso"] = "mock disc"})
	native.write(target, archive)
	local function get(_, staging, disc)
		assert(disc)
		native.write(staging, "PK truncated")
		return "PK truncated", "application/zip", "", url, true
	end
	local file, reason = download.fetch(url, folder, "1.bin", get, true, true)
	assert(not file and reason:find("invalid zip response"))
	assert(native.read(target) == archive and not hg.IsFile(folder .. "/.download.part"))
end)

test("Apple II validates floppies and keeps AppleWin writes away from the originals", function()
	local home = paths.new(p.project, root .. "/Apple II local")
	local key, apple = "apple_2", require("apple2")
	local dir, folder = home.emulators .. "applewin", home.roms .. key
	native.write(dir .. "/AppleWin-x64.exe", "")
	local function prepare(name, bytes)
		native.write(folder .. "/" .. name, bytes)
		return media.prepare(key, folder .. "/" .. name, home.cache .. key)
	end
	local woz = apple_woz()
	assert(prepare("Probe.woz", woz))
	assert(not prepare("Bad.woz", woz:sub(1, -2) .. "x"))
	assert(not prepare("Broken.dsk", "not a disk") and not prepare("Unknown.BXY", string.rep("x", 1664)))
	assert(prepare("Demo.nib", string.rep("\xff", 232960)))
	assert(prepare("PAL demo.po", apple_disk()))
	assert(prepare("Intro.do", apple_disk("x")))
	assert(apple.pair("set_d1.dsk", "set_d2.dsk") and not apple.pair("a_d1.dsk", "b_d2.dsk"))
	local args, cwd = commands.build(home, key, {"PAL demo.po"})
	assert(cwd == dir and args[1] == dir .. "/AppleWin-x64.exe")
	assert(args[2] == "-f" and args[3] == "-noreg" and args[7] == home.home .. "/applewin.ini")
	assert(args[9] == "apple2ee" and args[13] == "-50hz" and args[#args - 2] == "")
	local mounted = args[#args]
	assert(mounted:match("%.po$") and mounted ~= folder .. "/PAL demo.po" and native.read(mounted) == apple_disk())
	native.write(mounted, apple_disk("s"))
	assert(native.read(commands.build(home, key, {"PAL demo.po"})[#args]) == apple_disk("s"))
	assert(native.read(folder .. "/PAL demo.po") == apple_disk())
	args = commands.build(home, key, {"Intro.do"}, "89048")
	assert(args[13] == "-50hz" and native.read(args[#args]) == apple_disk("x"))
	local preferred = prepare("Variants.zip", zip({["pack/demo PAL.dsk"] = apple_disk("p"),
		["pack/demo NTSC.dsk"] = apple_disk("n"), ["__MACOSX/._test.dsk"] = apple_disk("!"),
		["pack/demo_d1.dsk"] = "broken", ["../win.ini"] = "ignore"}))
	assert(native.read(preferred) == apple_disk("n"))
end)

test("Apple II upgrades both disks offline, starts with drive 1 and resumes F10", function()
	local home = paths.new(p.project, root .. "/Apple II downloads")
	local key = "apple_2"
	local rel = "_pouet/12-double/demo.zip"
	local archive = zip({["set/demo_d2.dsk"] = apple_disk("b"), ["set/demo_d1.dsk"] = apple_disk("a"),
		["other/demo_d2.dsk"] = apple_disk("c"), ["readme.txt"] = "text"})
	native.write(home.roms .. key .. "/" .. rel, archive)
	native.write(home.emulators .. "applewin/AppleWin-x64.exe", "")
	local entry = {id = "12", title = "Double", filename = {rel}, launchable = false,
		download = {local_archive = rel}, launch = {status = media.no_emulator}}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = {entry}}}))
	local data = pouet.load(home)
	local apple = by_scene.apple_2_e
	assert(apple.launcher and catalog.load(home, {apple}, data)[key] == 1)
	local files = apple.entries[1].filename
	assert(#files == 2 and files[1]:match("d1.dsk$") and files[2]:match("d2.dsk$"))
	local args = commands.build(home, key, files)
	assert(args[13] == "-60hz" and args[#args - 3] == "-d2" and args[#args - 1] == "-d1")
	assert(native.read(args[#args - 2]) == apple_disk("b") and native.read(args[#args]) == apple_disk("a"))
	assert(native.read(home.roms .. key .. "/" .. rel) == archive)
	local dump, state = home.cache .. "prods.json", nil
	local prod = {id = 12, name = "Double", platforms = {{name = "Apple II"}}, download = "https://example.invalid/demo.zip"}
	native.write(dump, native.encode({prods = {prod}}))
	pouet.update(home, {dump = dump, keys = {key}, limit = 1, progress = function(s) state = s end,
		get = function() error("Unexpected download") end})
	assert(state.ready == 1 and state.cached == 1 and state.failed == 0)
end)

test("Atari VCS validates mirrored cartridges and selects Stella builds and TV variants", function()
	local vcs, key = require("vcs"), "atari_vcs_2600"
	local home = paths.new(p.project, root .. "/Atari VCS local")
	local folder, dir = home.roms .. key .. "/", home.emulators .. "stella"
	for _, size in ipairs({32, 128, 2048, 4096, 8192, 16384, 32768}) do
		local rom = vcs_probe(size, 0x1000)
		assert(vcs.decode(rom, "bin") == rom)
	end
	assert(vcs.decode(vcs_probe(4096) .. string.rep("\xff", 4096), "f8"))
	for _, size in ipairs({8192, 12288, 16384}) do assert(vcs.decode(vcs_probe(size), "e7")) end
	assert(not vcs.decode(vcs_probe(32768), "e7"))
	assert(not vcs.decode(vcs_probe(4096), "f8"))
	assert(not vcs.decode(vcs_probe(4096, 0x8000), "bin"))
	assert(not vcs.decode(string.rep("\xff", 8192), "rom"))
	assert(not vcs.decode("\x89PNG" .. vcs_probe(4092), "bin"))
	assert(not vcs.decode(vcs_probe(4095), "a26"))
	local packed = zip({["pack/hectoByte-4k.bin"] = vcs_probe(4096),
		["pack/hectoByte-stella.bin"] = vcs_probe(128), ["tools/Stella.exe"] = "unused"})
	native.write(folder .. "Tiny.zip", packed)
	native.write(folder .. "Demo.ROM", vcs_probe(32768))
	native.write(folder .. "readme.txt", "skip")
	native.write(dir .. "/Stella.exe", "")
	native.write(dir .. "/SDL2.dll", "")
	local machine = by_scene[key]
	catalog.load(home, {machine}, {platforms = {}})
	assert(machine.launcher and #machine.entries == 2)
	local args, cwd = commands.build(home, key, {"Tiny.zip"})
	assert(cwd == dir and args[1] == dir .. "/Stella.exe")
	assert(args[2] == "-basedir" and args[3] == home.home .. "/stella")
	assert(table.concat(args, " ", 4, #args - 1) == "-fullscreen 1 -exitlauncher 0 -confirmexit 0 -uimessages 0 -grabmouse 0")
	assert(args[#args] == home.cache .. key .. "/hectoByte-stella.bin" and native.read(args[#args]) == vcs_probe(128))
	assert(native.read(folder .. "Tiny.zip") == packed and not hg.IsFile(home.cache .. key .. "/Stella.exe"))
	assert(commands.build(home, key, {"Demo.ROM"})[#args] == folder .. "Demo.ROM")
	local function choose(a, b)
		native.write(folder .. "Variants.zip", zip({[a] = vcs_probe(8192), [b] = vcs_probe(8192)}))
		assert(commands.build(home, key, {"Variants.zip"})[#args] == home.cache .. key .. "/" .. a)
	end
	choose("Doctor_emu.bin", "Doctor_real.bin")
	choose("BeamRacer-PAL.bin", "BeamRacer-NTSC.bin")
	choose("triplet.bin", "triplet_ntsc50.bin")
end)

test("Atari VCS upgrades downloads offline, skips tools and fills the F10 quota", function()
	local key = "atari_vcs_2600"
	local home = paths.new(p.project, root .. "/VCS library")
	local entries, prods = {}, {}
	local data = {zip({["d/test.a26"] = vcs_probe(2048)}), zip({["tool.exe"] = "unused"}), "\x89PNG\r\n\26\n"}
	for id, name in ipairs({"Demo.zip", "Tracker.zip", "Image.bin", "Intro.a26"}) do
		local rel = "_pouet/" .. id .. "-test/" .. name
		prods[id] = {id = id, name = name, platforms = {{name = "Atari VCS"}}, voteup = 10 - id,
			download = "https://example.invalid/" .. name}
		if id < 4 then
			native.write(home.roms .. key .. "/" .. rel, data[id])
			entries[id] = {id = tostring(id), title = name, filename = {rel}, launchable = false,
				download = {local_archive = rel}, launch = {status = media.no_emulator}}
		end
	end
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = entries}}))
	local library = pouet.load(home)
	assert(catalog.load(home, catalog.machines(), library)[key] == 1)
	assert(library.platforms[key][1].filename[1] == "_pouet/1-test/media/test.a26")
	local dump, calls, state = home.cache .. "prods.json", 0
	native.write(dump, native.encode({prods = prods}))
	local opts = {dump = dump, keys = {key}, limit = 2, ranking = "thumbs", progress = function(s) state = s end,
		get = function(url)
			calls = calls + 1
			assert(url == "https://example.invalid/Intro.a26")
			return vcs_probe(4096), "application/octet-stream", "", url
		end}
	pouet.update(home, opts)
	assert(calls == 1 and state.ready == 2 and state.cached == 1 and state.failed == 2)
	pouet.update(home, opts)
	assert(calls == 1 and state.ready == 2 and state.cached == 2)
	assert(hg.IsFile(home.roms .. key .. "/_pouet/2-test/Tracker.zip"))
end)

test("C64 validates and isolates VICE media, including cartridges and REU images", function()
	local home = paths.new(p.project, root .. "/C64 local")
	local key, c64 = "commodore_64", require("c64")
	local dir, folder = home.emulators .. c64.directory, home.roms .. key .. "/"
	local machine = by_scene[key]
	assert(machine.launcher and commands.unavailable(home, machine, {}):find("VICE"))
	native.write(dir .. "/x64sc.exe", "")
	local prg, reu = "\1\8\0\0", string.rep("x", 131072)
	native.write(folder .. "Example.prg", prg)
	native.write(folder .. "example.reu", reu)
	native.write(folder .. "extra.reu", reu)
	native.write(folder .. "Example.txt", "ignored")
	local disk = string.rep("a", 174848)
	native.write(folder .. "Test Side 2.d64", disk)
	native.write(folder .. "Test Side 1.d64", disk)
	catalog.load(home, {machine}, {platforms = {}})
	assert(#machine.entries == 2 and machine.entries[2].filename[2] == "Test Side 2.d64")
	local args, cwd = commands.build(home, key, machine.entries[1].filename)
	assert(cwd == dir and args[1] == dir .. "/x64sc.exe" and native.read(args[#args]) == prg)
	local options = table.concat(args, " ")
	assert(options:find("-VICIIfull", 1, true) and options:find("+confirmonexit", 1, true))
	assert(options:find("-reusize 128 -reuimage", 1, true) and args[#args-2] == "-reu")
	native.write(args[#args-4], "modified")
	assert(native.read(folder .. "example.reu") == reu)
	native.write(folder .. "Demo.zip", zip({["pack/demo.prg"] = prg, ["pack/data.reu"] = reu,
		["pack/src/another.prg"] = "broken", ["__MACOSX/._demo.prg"] = "ignore"}))
	args = commands.build(home, key, {"Demo.zip"})
	assert(native.read(args[#args-4]) == reu and native.read(args[#args]) == prg)
	local crt = "C64 CARTRIDGE   " .. string.rep("\0", 48) .. "CHIP" .. string.rep("\0", 8204)
	native.write(folder .. "Flash.CRT", crt)
	args = commands.build(home, key, {"Flash.CRT"})
	assert(args[#args-1] == "-cartcrt" and native.read(args[#args]) == crt and args[#args] ~= folder .. "Flash.CRT")
	for kind, spec in pairs({d71 = {1366, "1571"}, d81 = {3200, "1581"}}) do
		local name = "Drive." .. kind
		native.write(folder .. name, string.rep("\0", spec[1] * 257))
		args = commands.build(home, key, {name})
		assert(table.concat(args, " "):find("-drive8type " .. spec[2], 1, true))
	end
	local tape = "C64-TAPE-RAW" .. string.pack("<I4I4", 1, 4) .. "test"
	native.write(folder .. "Test.tap", tape)
	args = commands.build(home, key, {"Test.tap"})
	assert(args[#args-1] == "-autostart" and native.read(args[#args]) == tape)
	native.write(folder .. "Alternate.zip", zip({["B-Unsigned.EMU.SYNCLAG.200ms.d64"] = disk,
		["B-Unsigned.d64"] = string.rep("b", 174848)}))
	args = commands.build(home, key, {"Alternate.zip"})
	assert(args[#args-3] ~= "-flipname" and native.read(args[#args]):sub(1, 1) == "b")
	for file, bytes in pairs({["bad.crt"] = "invalid", ["short.d64"] = "bad",
		["overflow.prg"] = "\255\255xx", ["bad.zip"] = zip({["../bad.d64"] = disk}),
		["short.tap"] = tape:sub(1, -2), ["bad.t64"] = "C64", ["bad.g64"] = "broken"}) do
		native.write(folder .. file, bytes)
		assert(not pcall(commands.build, home, key, {file}))
	end
	assert(not pcall(commands.build, home, key, {"Test Side 1.d64", "../escape.d64"}))
end)

test("C64 orders disk sets, restores missing sides offline and resumes F10", function()
	local home = paths.new(p.project, root .. "/C64 downloads")
	local key, rel = "commodore_64", "_pouet/42-demo/demo.zip"
	local folder = home.roms .. key .. "/"
	local first, last = string.rep("A", 174848), string.rep("B", 174848)
	local archive = zip({["set/demo10.d64"] = last, ["set/demo2.D64"] = first, ["set/demo1.d64"] = first,
		["old/revision/demo1.d64"] = "bad", ["__MACOSX/._data.d64"] = "skip", ["../demo0.d64"] = "bad"})
	native.write(folder .. rel, archive)
	native.write(home.emulators .. require("c64").directory .. "/x64sc.exe", "")
	local entry = {id = "42", title = "Demo", filename = {rel}, launchable = false,
		download = {local_archive = rel}, launch = {status = media.no_emulator}}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = {entry}}}))
	local files = pouet.load(home).platforms[key][1].filename
	assert(#files == 3 and files[1]:match("demo1.d64$") and files[2]:match("demo2.D64$") and files[3]:match("demo10.d64$"))
	local args = commands.build(home, key, files)
	assert(args[#args-1] == "-autostart" and native.read(args[#args]) == first)
	local root = home.cache .. key .. "/"
	assert(args[#args-3] == "-flipname" and native.read(args[#args-2]) ==
		"; Vice fliplist file\n;UNIT 8\n" .. args[#args] .. "\n" .. root .. "media02.d64\n" .. root .. "media03.d64\n")
	assert(native.read(root .. "media03.d64") == last)
	native.write(args[#args], "modified")
	assert(native.read(folder .. rel) == archive and native.read(folder .. files[1]) == first)
	assert(os.remove(folder .. files[3]))
	local dump, state = home.cache .. "prods.json", nil
	local prod = {id = 42, name = "Demo", platforms = {{name = "Commodore 64"}}, download = "https://example.invalid/demo.zip"}
	native.write(dump, native.encode({prods = {prod}}))
	pouet.update(home, {dump = dump, keys = {key}, limit = 1, progress = function(s) state = s end,
		get = function() error("Unexpected download") end})
	assert(state.ready == 1 and state.cached == 1 and state.failed == 0)
	assert(native.read(folder .. files[3]) == last)
end)

test("PC-FX checks CUE tracks and resolves a user BIOS before the fade", function()
	local home = paths.new(p.project, root .. "/PC-FX local")
	local key, pcfx = "nec_pcfx", require("pcfx")
	local dir, folder = home.emulators .. "mednafen", home.roms .. key .. "/"
	local machine = by_scene.nec_pcfx
	native.write(dir .. "/mednafen.exe", "")
	native.write(folder .. "demo.cue", pcfx_cue)
	assert(not pcfx.valid(folder .. "demo.cue"))
	native.write(folder .. "demo.bin", pcfx_bin:sub(1, 4096))
	assert(not pcfx.valid(folder .. "demo.cue"))
	native.write(folder .. "demo.bin", pcfx_bin)
	assert(pcfx.valid(folder .. "demo.cue"))
	native.write(folder .. "pcfx.rom", "bad size")
	catalog.load(home, {machine}, {platforms = {}})
	assert(machine.launcher and #machine.entries == 1 and machine.entries[1].filename[1] == "demo.cue")
	assert(commands.unavailable(home, machine, machine.entries[1]):find("1 MiB"))
	assert(not pcall(commands.build, home, key, {"demo.cue"}))
	local bios = dir .. "/firmware/pcfx.rom"
	native.write(bios, string.rep("\0", 1048576))
	assert(not commands.unavailable(home, machine, machine.entries[1]))
	local args, cwd = commands.build(home, key, {"demo.cue"})
	assert(cwd == dir and args[1] == dir .. "/mednafen.exe")
	assert(args[2] == "-force_module" and args[3] == "pcfx" and args[4] == "-pcfx.bios" and args[5] == bios)
	assert(args[6] == "-video.fs" and args[7] == "1" and args[#args] == folder .. "demo.cue")
	native.write(folder .. "pcfx.rom", string.rep("\1", 1048576))
	assert(pcfx.bios(home) == folder .. "pcfx.rom")
	local split = 'FILE "data 01.bin" BINARY\n TRACK 01 MODE1/2352\n INDEX 01 00:00:00\n' ..
		'FILE "music.raw" BINARY\n TRACK 02 AUDIO\n INDEX 01 00:00:00\n'
	native.write(folder .. "set.zip", zip({["a/disc.cue"] = split, ["a/music.raw"] = string.rep("\0", 2352),
		["a/DATA 01.BIN"] = string.rep("\0", 16) .. pcfx_bin:sub(1, 2336), ["a/run.bat"] = "unused"}))
	args = commands.build(home, key, {"set.zip"})
	assert(args[#args] == home.cache .. key .. "/disc.cue" and pcfx.valid(args[#args]))
	assert(not hg.IsFile(home.cache .. key .. "/run.bat"))
	for _, name in ipairs({"../test.bin", "D:/test.bin", "wrong.bin", "con.bin", "other.exe"}) do
		local cue = pcfx_cue:gsub("demo.bin", name)
		native.write(folder .. "bad.zip", zip({["disc.cue"] = cue, [name] = string.rep("\0", #pcfx_bin)}))
		assert(not pcfx.prepare(folder .. "bad.zip", home.cache .. key))
	end
	assert(not hg.IsFile(home.cache .. "test.bin"))
end)

test("PC-FX prepares PCNICCC-FX offline, restores tracks and resumes without downloading the BIOS", function()
	local home = paths.new(p.project, root .. "/PC-FX downloads")
	local key, rel = "nec_pcfx", "_pouet/92977-pcniccc-fx/demo.zip"
	local folder, machine = home.roms .. key .. "/", by_scene.nec_pcfx
	local archive = zip({["dir/demo.bin"] = pcfx_bin, ["dir/demo.cue"] = pcfx_cue, ["demo.bin"] = "unrelated"})
	native.write(folder .. rel, archive)
	local entry = {id = "92977", title = "PCNICCC-FX", filename = {rel}, launchable = false,
		download = {local_archive = rel}, launch = {status = media.no_emulator}}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = {entry}}}))
	local data = pouet.load(home)
	assert(catalog.load(home, {machine}, data)[key] == 1)
	entry = machine.entries[1]
	assert(not entry.launchable and commands.unavailable(home, machine, entry):find("roms/nec_pcfx"))
	local image = folder .. entry.filename[1]:gsub("%.cue$", ".bin")
	assert(native.read(image) == pcfx_bin and native.read(folder .. rel) == archive)
	native.write(image, "interrupted")
	local dump, state = home.cache .. "prods.json", nil
	local prod = {id = 92977, name = "PCNICCC-FX", platforms = {{name = "Wild"}}, download = "https://example.invalid/demo.zip"}
	native.write(dump, native.encode({prods = {prod}}))
	local options = {dump = dump, keys = {key}, limit = 1, progress = function(s) state = s end,
		get = function() error("Unexpected download") end}
	pouet.update(home, options)
	assert(state.ready == 0 and state.cached == 1 and state.done == 1 and state.pcfx_notice and state.failed == 0)
	assert(native.read(image) == pcfx_bin)
	native.write(folder .. "pcfx.rom", string.rep("\0", 1048576))
	assert(not commands.unavailable(home, machine, entry) and entry.launchable)
	assert(pouet.update(home, options).platforms[key][1].launchable)
	assert(state.ready == 1 and state.cached == 1 and not state.pcfx_notice)
	-- A CUE by itself cannot satisfy resume after both BIN and ZIP are lost.
	assert(os.remove(folder .. rel) and os.remove(image))
	assert(catalog.load(home, {machine}, pouet.load(home))[key] == 0)
	local calls = 0
	options.get = function(url, staging, disc)
		assert(disc and url == prod.download)
		calls = calls + 1
		return archive, "application/zip", "", url
	end
	assert(pouet.update(home, options).platforms[key][1].launchable)
	assert(calls == 1 and state.ready == 1 and state.cached == 0 and native.read(image) == pcfx_bin)
end)

test("Dreamcast validates disc headers, local tracks and SH-4 programs before starting Flycast", function()
	local home = paths.new(p.project, root .. "/Dreamcast local")
	local key = "sega_dreamcast"
	local dir, folder = home.emulators .. "flycast", home.roms .. key
	native.write(dir .. "/flycast.exe", "")
	local function valid(name, bytes)
		local path = folder .. "/" .. name
		native.write(path, bytes)
		return media.prepare(key, path, home.cache .. key)
	end
	assert(not valid("bad.cdi", "oops"))
	assert(not valid("fake.cdi", cdi_probe(5):sub(1, -5) .. string.pack("<I4", 0xffffffff)))
	assert(not valid("track01.bin", cdi_probe(6)))
	assert(not valid("missing.cue", 'FILE "absent.bin" BINARY\nTRACK 01 MODE1/2048\n'))
	assert(not valid("unsafe.cue", 'FILE "../track01.bin" BINARY\nTRACK 01 MODE1/2048\n'))
	assert(valid("demo.cue", 'FILE "track01.bin" BINARY\nTRACK 01 MODE1/2048\nINDEX 01 00:00:00\n'))
	local gdi = '3\n1 0 4 2352 track01.bin 0\n2 450 0 2352 track02.raw 0\n3 45000 4 2352 "track 03.bin" 0\n'
	assert(not valid("demo.gdi", gdi))
	native.write(folder .. "/track02.raw", string.rep("\0", 2352))
	native.write(folder .. "/track 03.bin", string.rep("\0", 2352))
	assert(valid("demo.gdi", gdi))
	local header = "\127ELF\1\1\1" .. string.rep("\0", 9) ..
		string.pack("<I2I2I4I4I4I4I4I2I2I2I2I2I2", 2, 42, 1, 0x8c010000, 52, 84, 9, 52, 32, 1, 40, 1, 0)
	local program = string.pack("<I4I4I4I4I4I4I4I4", 1, 124, 0x8c010000, 0x8c010000, 4, 4, 7, 4)
	local elf = header .. program .. string.rep("\0", 40) .. "\xfe\xaf\9\0"
	assert(valid("test.elf", elf))
	assert(not valid("arm.elf", elf:sub(1, 18) .. "\x28" .. elf:sub(20)))
	assert(not valid("short.elf", elf:sub(1, -2)))
	assert(not valid("bad.chd", "MComprHD"))
	assert(valid("demo.chd", "MComprHD" .. string.pack(">I4I4", 124, 5) .. string.rep("\0", 200)))
	assert(valid("Probe PAL_only.cdi", cdi_probe(4)))
	local args, cwd = commands.build(home, key, {"Probe PAL_only.cdi"})
	assert(cwd == dir and args[1] == dir .. "/flycast.exe" and args[2] == "-config")
	assert(args[3]:find("fullscreen=yes") and args[3]:find("UseReios=yes") and args[3]:find("Dreamcast%.Broadcast=1"))
	assert(args[4] == folder .. "/Probe PAL_only.cdi")
	args = commands.build(home, key, {"test.elf"}, "7405")
	assert(args[3]:find("Cable=0") and args[3]:find("EmulateFramebuffer=yes"))
end)

test("Dreamcast streams ZIPs atomically and resumes existing Pouet downloads offline", function()
	local home = paths.new(p.project, root .. "/Dreamcast downloads")
	local key = "sega_dreamcast"
	local folder, rel = home.roms .. key .. "/", "_pouet/12-multi/multi.zip"
	local inner = zip({["IP.BIN"] = "unused", ["../disc.cdi"] = cdi_probe(6)})
	local outer = zip({["demo-dreamcast.zip"] = inner, ["windows.zip"] = "ignore", ["test.exe"] = "unused"})
	native.write(folder .. rel, outer)
	local entry = {id = "12", title = "Multi", filename = {rel}, launchable = false,
		download = {local_archive = rel}, launch = {status = media.no_emulator}}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = {entry}}}))
	local data = pouet.load(home)
	local dc = by_scene.sega_dreamcast
	assert(dc.launcher and catalog.load(home, {dc}, data)[key] == 1)
	local target = folder .. dc.entries[1].filename[1]
	assert(target == folder .. "_pouet/12-multi/media/disc.cdi" and native.read(target) == cdi_probe(6))
	assert(native.read(folder .. rel) == outer and not hg.IsFile(folder .. "_pouet/12-multi/disc.cdi"))
	native.write(folder .. "broken.zip", (zip({["demo.cdi"] = "original"}):gsub("original", "modified", 1)))
	assert(not pcall(native.zip, folder .. "broken.zip", "demo.cdi", target))
	assert(native.read(target) == cdi_probe(6))
	local dump, state = home.cache .. "prods.json", nil
	local prods = {}
	for id = 12, 14 do
		prods[#prods + 1] = {id = id, name = "Test" .. id, platforms = {{name = "Dreamcast"}},
			download = "https://example.invalid/" .. id .. ".zip", voteup = 20 - id}
	end
	native.write(dump, native.encode({prods = prods}))
	local opts = {dump = dump, keys = {key}, limit = 2, progress = function(s) state = s end,
		get = function(url, staging, disc)
			assert(disc and not url:match("12%.zip$"))
			local bytes = url:match("13%.zip$") and zip({["levels.bin"] = "wrong port"}) or inner
			native.write(staging, bytes)
			return bytes:sub(1, 32), "application/zip", "", url, true
		end}
	data = pouet.update(home, opts)
	assert(state.ready == 2 and state.cached == 1 and state.failed == 1)
	assert(data.platforms[key][2].id == "14" and catalog.load(home, {dc}, data)[key] == 2)
end)

test("NES validates iNES and NES 2.0 cartridges and starts puNES in full screen", function()
	local home = paths.new(p.project, root .. "/NES local")
	local key, nes = "nintendo_nes", require("nes")
	local dir, folder = home.emulators .. "punes", home.roms .. key
	local rom = nes_probe()
	assert(nes.decode(rom) == rom and not nes.decode(rom:sub(1, -2)))
	assert(not nes.decode("NESM" .. rom) and not nes.decode(nes_probe(0, 0, 0, 0)))
	assert(not nes.decode(nes_probe(4)) and nes.decode(nes_probe(4) .. string.rep("\0", 512)))
	assert(not nes.decode(nes_probe(0, 8, 1)) and not nes.decode(nes_probe(0, 8, 0x10)))
	assert(nes.decode(nes_probe(0, 8, 15, 14 << 2)))
	assert(not nes.decode(nes_probe(0, 8, 15, (14 << 2) + 1)))
	assert(nes.mode("demo.nes") == "auto" and nes.mode("demo.nes", 26485) == "pal")
	assert(nes.mode("ntsc/intro-PAL.nes") == "pal" and nes.mode("demo-Dendy.nes") == "dendy")
	assert(nes.mode("demo_ntsc.nes", 26485) == "ntsc")
	local data = zip({["pack/demo.nes"] = rom, ["demo_n8.nes"] = rom,
		["demo_vrc6.nes"] = rom, ["__MACOSX/._demo.nes"] = rom, ["song.nsf"] = rom})
	native.write(folder .. "/Local test.zip", data)
	native.write(folder .. "/Intro 60hz.bin", rom)
	native.write(dir .. "/punes64.exe", "")
	local args, cwd = commands.build(home, key, {"Local test.zip"}, "31326")
	assert(cwd == dir and args[1] == dir .. "/punes64.exe")
	assert(table.concat(args, " ", 2, #args - 1) ==
		"--portable --fullscreen yes --fullscreen-window no --txt-on-screen no --mode pal")
	assert(args[#args] == home.cache .. key .. "/demo.nes" and native.read(args[#args]) == rom)
	args = commands.build(home, key, {"Local test.zip"}, "91816")
	assert(table.concat(args, " ", 9, #args - 1) == "--mode pal --filter palcrtlmp")
	args = commands.build(home, key, {"Intro 60hz.bin"})
	assert(args[#args - 1] == "ntsc" and args[#args] == home.cache .. key .. "/Intro 60hz.nes")
	assert(native.read(folder .. "/Local test.zip") == data)
end)

test("NES upgrades the cache offline and skips tools, sound files and disk images", function()
	local key = "nintendo_nes"
	local home = paths.new(p.project, root .. "/NES library")
	local function entry(id, contents)
		local rel = "_pouet/" .. id .. "-test/demo.zip"
		native.write(home.roms .. key .. "/" .. rel, zip(contents))
		return {id = tostring(id), title = "Test", filename = {rel}, launchable = false,
			download = {local_archive = rel}, launch = {status = media.no_emulator}}
	end
	local entries = {entry(1, {["Demo.NES"] = nes_probe()}), entry(2, {["tool.exe"] = "unused"})}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = entries}}))
	local data = pouet.load(home)
	assert(data.platforms[key][1].launchable and not data.platforms[key][2].launchable)
	assert(catalog.load(home, catalog.machines(), data)[key] == 1)
	local prods = {}
	for id, ext in ipairs({"zip", "zip", "fds", "nsf", "nsfe", "nes"}) do
		prods[id] = {id = id, name = "Test", platforms = {{name = "NES/Famicom"}},
			download = "https://example.invalid/" .. id .. "." .. ext}
	end
	local dump, state, calls = home.cache .. "prods.json", nil, 0
	native.write(dump, native.encode({prods = prods}))
	local opts = {dump = dump, keys = {key}, limit = 2,
		progress = function(s) state = s end,
		get = function(url)
			calls = calls + 1
			assert(url == "https://example.invalid/6.nes")
			return nes_probe(), "application/octet-stream", "", url
		end}
	pouet.update(home, opts)
	assert(calls == 1 and state.ready == 2 and state.cached == 1)
	pouet.update(home, opts)
	assert(calls == 1 and state.ready == 2 and state.cached == 2)
end)

test("SNES validates reset vectors, strips copier headers and passes timing to bsnes", function()
	local key = "nintendo_snes"
	assert(by_scene[key].launcher and by_scene[key].folder == key)
	local home = paths.new(p.project, root .. "/Super Nintendo")
	local folder, dir = home.roms .. key, home.emulators .. "bsnes"
	local function prepare(name, bytes)
		native.write(folder .. "/" .. name, bytes)
		return media.prepare(key, folder .. "/" .. name, home.cache .. key)
	end
	local lo, hi = snes_probe(), snes_probe(true)
	assert(prepare("raw.sfc", lo) == folder .. "/raw.sfc")
	assert(native.read(prepare("raw.bin", hi)) == hi)
	local prefixed = string.rep("\xaa", 512) .. lo .. string.rep("\0", 8192)
	assert(native.read(prepare("old.dem", prefixed)) == prefixed:sub(513))
	assert(native.read(folder .. "/old.dem") == prefixed)
	assert(not prepare("empty.smc", string.rep("\0", 32768)))
	assert(not prepare("wrong.bin", string.rep("\xff", 32768)))
	assert(not prepare("Game Boy.gb", lo))
	local archive = zip({["pack/Intro NTSC.smc"] = hi, ["pack/Intro PAL.smc"] = prefixed,
		["__MACOSX/._fake.sfc"] = hi, ["track.spc"] = "unused", ["unrelated.exe"] = "unused"})
	native.write(folder .. "/Local test.zip", archive)
	native.write(dir .. "/bsnes.exe", "")
	native.write(dir .. "/settings.bml", "original")
	local args, cwd = commands.build(home, key, {"Local test.zip"})
	assert(cwd == dir and args[1] == dir .. "/bsnes.exe" and args[2] == "--fullscreen")
	local profile = home.home .. "/bsnes.bml"
	assert(args[3] == "--settings=" .. profile and native.read(profile) == "original")
	assert(args[4] == "PAL;" .. home.cache .. key .. "/Intro PAL.sfc")
	assert(native.read(args[4]:sub(5)) == prefixed:sub(513))
	native.write(profile, "custom")
	native.write(folder .. "/Probe-NTSC.sfc", hi)
	assert(commands.build(home, key, {"Probe-NTSC.sfc"})[4] == "NTSC;" .. folder .. "/Probe-NTSC.sfc")
	assert(commands.build(home, key, {"raw.sfc"})[4] == folder .. "/raw.sfc")
	assert(native.read(profile) == "custom")
end)

test("SNES upgrades LZH archives offline, checks CRC and skips Super Game Boy", function()
	local key = "nintendo_snes"
	local home = paths.new(p.project, root .. "/SNES library")
	local rom, name = snes_probe(), "test.smc"
	-- Construct an uncompressed level 0 LHA member.
	local crc = 0
	for i = 1, #rom do
		crc = crc ~ rom:byte(i)
		for bit = 1, 8 do crc = (crc >> 1) ~ ((crc & 1) == 1 and 0xa001 or 0) end
	end
	local header = "-lh0-" .. string.pack("<I4I4I4BBB", #rom, #rom, 0, 0x20, 0, #name)
		.. name .. string.pack("<I2", crc)
	local sum = 0
	for i = 1, #header do sum = sum + header:byte(i) end
	local archive = string.char(#header, sum & 255) .. header .. rom .. "\0"
	local rel = "_pouet/23-test/old.lzh"
	local file = home.roms .. key .. "/" .. rel
	native.write(file, archive)
	assert(native.lha(file)[1] == name and native.lha(file, name) == rom)
	assert(not pcall(native.lha, file, "missing.smc"))
	local entry = {id = "23", title = "Test", filename = {rel}, launchable = false,
		download = {local_archive = rel}, launch = {status = "Downloaded. No emulator configured."}}
	native.write(home.manifest, native.encode({version = 2, platforms = {[key] = {entry}}}))
	local reader = native.lha
	native.lha = nil
	local pending = pouet.load(home).platforms[key][1]
	native.lha = reader
	assert(pending.launch.status == entry.launch.status and not pending.launchable)
	local data = pouet.load(home)
	entry = data.platforms[key][1]
	assert(entry.launchable and entry.filename[1] == "_pouet/23-test/media/test.sfc")
	assert(native.read(file) == archive)
	local dump = home.cache .. "prods.json"
	local function prod(id, ext)
		return {id = id, name = "Test", platforms = {{name = "SNES/Super Famicom"}},
			download = "https://example.invalid/" .. id .. "." .. ext}
	end
	native.write(dump, native.encode({prods = {prod(22, "gb"), prod(23, "lzh"), prod(24, "zip")}}))
	local state, calls = nil, 0
	data = pouet.update(home, {dump = dump, keys = {key}, limit = 2,
		progress = function(s) state = s end,
		get = function(url)
			calls = calls + 1
			assert(url == "https://example.invalid/24.zip")
			return zip({["test.sfc"] = rom}), "application/zip", "", url
		end})
	assert(calls == 1 and state.cached == 1 and state.ready == 2 and state.failed == 0)
	native.write(file, archive:sub(1, -3) .. "\xff\0")
	assert(not pcall(native.lha, file, name))
end)

test("Master System selects SMS cartridges, strips copier headers and launches Gearsystem", function()
	local key = "sega_master_system"
	local machine = by_scene[key]
	assert(machine.launcher and machine.folder == key)
	local home = paths.new(p.project, root .. "/Master System")
	local folder, dir = home.roms .. key, home.emulators .. "gearsystem"
	local function rom(size, region)
		return string.rep("\0", size - 16) .. "TMR SEGA" .. string.rep("\0", 7) .. string.char(region)
	end
	local function prepare(name, bytes)
		native.write(folder .. "/" .. name, bytes)
		return media.prepare(key, folder .. "/" .. name, home.cache .. key)
	end
	for _, size in ipairs({0x2000, 0x4000, 0x8000}) do
		local prepared = prepare("header.bin", rom(size, 0x4c))
		assert(prepared == home.cache .. key .. "/header.sms" and native.read(prepared) == rom(size, 0x4c))
	end
	local bytes = rom(0x8000, 0x3c)
	local prefixed = string.rep("\0", 512) .. bytes
	assert(native.read(prepare("copier.ROM", prefixed)) == bytes)
	assert(native.read(folder .. "/copier.ROM") == prefixed)
	assert(not prepare("Game Gear.bin", rom(0x8000, 0x6c)))
	assert(not prepare("Data.bin", string.rep("\0", 0x8000)))
	assert(not prepare("Invalid.sms", string.rep("\0", 0x8000)))
	assert(not prepare("Demo.md", string.rep("\0", 256) .. "SEGA"))
	local intro = "\xf3" .. string.rep("\0", 254)
	local aligned = native.read(prepare("tiny.SMS", intro))
	assert(#aligned == 32768 and aligned:sub(1, #intro) == intro and aligned:byte(-1) == 255)
	assert(native.read(folder .. "/tiny.SMS") == intro)
	local archive = zip({["manual.txt"] = "Read me", ["smaller.bin"] = bytes,
		["a/demo (3D).sms"] = intro, ["roms/demo (Normal).SMS"] = rom(0x8000, 0x6c),
		["a/._demo.sms"] = bytes, ["source/test.gg"] = bytes})
	native.write(dir .. "/Gearsystem.exe", "")
	native.write(dir .. "/SDL3.dll", "")
	native.write(folder .. "/Local test.zip", archive)
	local args, cwd = commands.build(home, key, {"Local test.zip"})
	assert(cwd == dir and args[1] == dir .. "/Gearsystem.exe")
	assert(args[2] == "--portable" and args[3] == "--fullscreen")
	assert(args[#args] == home.cache .. key .. "/demo (Normal).sms")
	assert(native.read(args[#args]) == rom(0x8000, 0x6c))
	local ini = dir .. "/config.ini"
	assert(native.read(ini):find("Region = 2") and native.read(ini):find("Version = 10"))
	native.write(ini, "[Emulator]\nRegion = 1\n")
	commands.build(home, key, {"tiny.SMS"})
	assert(native.read(ini) == "[Emulator]\nRegion = 1\n")
end)

test("Master System upgrades archived titles offline and skips tools when resuming", function()
	local key = "sega_master_system"
	local home = paths.new(p.project, root .. "/SMS upgrade")
	local folder = home.roms .. key .. "/"
	local entries, prods = {}, {}
	local intro = "\xc3\0\0" .. string.rep("\0", 252)
	for id = 1, 4 do
		local name = "Title " .. id
		local uri = "https://example.invalid/" .. id .. ".zip"
		prods[id] = {id = id, name = name, platforms = {{name = "SEGA Master System"}},
			download = uri, voteup = 10 - id}
		if id <= 2 then
			local file = "_pouet/" .. id .. "-title-" .. id .. "/" .. id .. ".zip"
			local archive = id == 1 and zip({["tool.exe"] = "tool"}) or zip({["folder/sms.sms"] = intro})
			native.write(folder .. file, archive)
			entries[id] = {source = "pouet", title = name, id = tostring(id), filename = {file},
				launchable = false, launch = {status = "Downloaded. No emulator configured."},
				download = {local_archive = file, status = "downloaded", url = uri}}
		end
	end
	local original = native.encode({version = 2, platforms = {[key] = entries}})
	native.write(home.manifest, original)
	local data = pouet.load(home)
	local list = data.platforms[key]
	assert(not list[1].launchable and list[2].launchable)
	assert(list[2].filename[1] == "_pouet/2-title-2/media/sms.sms")
	assert(native.read(folder .. list[2].filename[1]):sub(1, #intro) == intro)
	assert(native.zip(folder .. list[2].download.local_archive, "folder/sms.sms") == intro)
	assert(native.decode(native.read(home.manifest)).platforms[key][2].launchable)
	native.write(folder .. "manual.txt", "notes")
	native.write(folder .. "other.gen", "other console")
	local machine = {name = "SMS", folder = key, launcher = true}
	assert(catalog.load(home, {machine}, data)[key] == 1 and #machine.entries == 1)
	local dump = home.cache .. "prods.json"
	native.write(dump, native.encode({prods = prods}))
	native.write(home.manifest, original) -- CLI resume can precede the first GUI launch.
	local calls, status = 0
	local opts = {dump = dump, keys = {key}, limit = 2, ranking = "thumbs",
		progress = function(s) status = s end,
		get = function(url)
			calls = calls + 1
			assert(url:find("/3.zip", 1, true) or url:find("/4.zip", 1, true))
			local member = url:find("/3.zip", 1, true) and "bad.gg" or "good.SMS"
			return zip({[member] = intro}), "application/zip", "", url
		end}
	list = pouet.update(home, opts).platforms[key]
	assert(calls == 2 and status.cached == 1 and status.ready == 2 and status.failed == 2)
	assert(#list == 3 and list[1].id == "2" and list[2].id == "4" and list[3].id == "1")
	assert(hg.IsFile(folder .. list[3].download.local_archive))
end)

test("Mega Drive ranks Pouet downloads, skips invalid archives and launches hardware ROMs", function()
	local key = "sega_megadrive"
	local home = paths.new(p.project, root .. "/Mega Drive library")
	local folder, dir = home.roms .. key, home.emulators .. "blastem"
	local filename = "pouetdatadump-prods-20261230.json"
	local dump = home.cache .. filename
	local function prod(id, file, votes, place, system)
		return {id = id, name = "Demo " .. id, releaseDate = "2017-01-01",
			platforms = {{name = system or "SEGA Genesis/Mega Drive"}}, voteup = votes,
			party_place = place, download = "https://example.invalid/" .. file}
	end
	native.write(dump, native.encode({prods = {
		prod(1, "other.bin", 99, 1, "SEGA Master System"), prod(2, "video.wmv", 80, 2),
		prod(3, "bad.zip", 70, 5), prod(4, "demo.zip", 60, 4), prod(5, "direct.GEN", 35, 1)
	}}))
	native.write(home.dump, native.encode({filename = filename}))
	native.write(dump .. ".index.json", native.encode({version = 2, amstrad_cpc = {}, amiga = {}, mame = {}}))
	local rom = string.rep("\0", 256) .. "SEGA MEGA DRIVE " .. string.rep("\0", 256)
	local archive = zip({["README.md"] = "# Notes", ["A Emulator.bin"] = rom .. "patch",
		["folder name/Real Hardware.bin"] = rom, ["../evil.exe"] = "ignored"})
	local data = {["bad.zip"] = zip({["docs.md"] = "read me please", ["data.bin"] = "bad",
		["expansion.bin"] = rom:gsub("SEGA MEGA", "SEGA 32X")}), ["demo.zip"] = archive, ["direct.GEN"] = rom}
	local calls, status = 0
	local opts = {resume = true, keys = {key}, limit = 2, ranking = "thumbs",
		progress = function(s) status = s end,
		get = function(url)
			calls = calls + 1
			return assert(data[download.filename(url)]), "application/octet-stream", "", url
		end}
	local list = pouet.update(home, opts).platforms[key]
	assert(#list == 2 and list[1].id == "4" and list[2].id == "5")
	assert(calls == 3 and status.failed == 1 and status.ready == 2)
	assert(list[1].launchable and list[1].year == "2017" and list[1].filename[1] == "_pouet/4-demo-4/media/Real Hardware.bin")
	assert(native.read(folder .. "/" .. list[1].filename[1]) == rom)
	assert(list[2].launchable and list[2].filename[1] == "_pouet/5-demo-5/direct.GEN")
	opts.ranking = "party"
	list = pouet.update(home, opts).platforms[key]
	assert(calls == 3 and status.cached == 2 and list[1].id == "5" and list[2].id == "4")
	native.write(dir .. "/blastem.exe", "")
	native.write(folder .. "/Local test.zip", archive)
	native.write(folder .. "/README.md", "notes")
	local machine = {name = "Sega Mega Drive", folder = key, launcher = true}
	assert(catalog.load(home, {machine}, pouet.load(home))[key] == 2 and #machine.entries == 3)
	local args, cwd = commands.build(home, key, {"Local test.zip"})
	assert(cwd == dir and args[1] == dir .. "/blastem.exe" and args[2] == "-m" and args[3] == "gen")
	assert(args[#args] == home.cache .. "sega_megadrive/Real Hardware.bin" and native.read(args[#args]) == rom)
	local sega = require("sega")
	native.write(dir .. "/default.cfg", "video {\n\tfullscreen off\n}")
	assert(not sega.blastem_fullscreen(dir, home.home))
	native.write(home.home .. "/blastem/blastem.cfg", "video {\n\tfullscreen on\n}")
	assert(sega.blastem_fullscreen(dir, home.home))
end)

test("Mega Drive keeps raw intros and decodes each SMD block on a copy", function()
	local dir = root .. "/cartridges"
	local function prepare(name, bytes)
		native.write(dir .. "/" .. name, bytes)
		return media.prepare("sega_megadrive", dir .. "/" .. name, dir .. "/media")
	end
	assert(prepare("intro.md", string.pack(">I4I4", 0xff0000, 8) .. "\x60\xfe") == dir .. "/intro.md")
	assert(not prepare("bad.bin", string.rep("\0", 512)))
	local header = "\1\0\0" .. string.rep("\0", 5) .. "\xaa\xbb\6" .. string.rep("\0", 501)
	local function half(signature)
		return string.rep("\0", 128) .. signature .. string.rep("\0", 0x2000 - 130)
	end
	local old = header .. half("EA") .. half("SG") .. half("24") .. half("13")
	local current = "\1\3" .. old:sub(3)
	assert(prepare("demo.smd", current) == dir .. "/media/demo.bin")
	assert(prepare("legacy.SMD", old) == dir .. "/media/legacy.bin")
	local bin = native.read(dir .. "/media/legacy.bin")
	assert(#bin == 0x8000 and bin:sub(257, 260) == "SEGA" and bin:sub(0x4101, 0x4104) == "1234")
	assert(native.read(dir .. "/legacy.SMD") == old and native.read(dir .. "/media/demo.bin") == bin)
	assert(native.read(prepare("test.zip", zip({["sub/sample.smd"] = current}))) == bin)
	assert(not prepare("split.smd", "\1\3\1" .. old:sub(4)))
end)

test("Arcade imports only curated IDs, upgrades old indices and checks local colour PROMs", function()
	local arcade = require("arcade")
	assert(native.crc32("123456789") == 0xcbf43926)
	local home = paths.new(p.project, root .. "/arcade library")
	local filename = "pouetdatadump-prods-20261230.json"
	local dump = home.cache .. filename
	local function wild(id)
		return {id = id, name = "Cruisin 5", platforms = {{name = "Wild"}},
			download = "https://example.invalid/" .. id .. ".zip"}
	end
	native.write(dump, native.encode({prods = {wild(123), wild(94113), wild("94113")}}))
	native.write(home.dump, native.encode({filename = filename}))
	native.write(dump .. ".index.json", native.encode({amstrad_cpc = {}, amiga = {}}))
	local list = pouet.select(dump, {"mame"}, "party").mame
	assert(#list == 1 and list[1].id == "94113")
	assert(not pouet.select(dump, pouet.keys).mame)
	local original = arcade.rules["94113"]
	local roms, checks, palette, specs = {}, {}, {}, {}
	for name in pairs(original.roms) do
		roms[name] = string.rep(name, 8192):sub(1, 32768)
		checks[name] = native.crc32(roms[name])
	end
	local aliases = {["ic73.11e"] = "a75-07.ic24", ["ic74.12e"] = "a75-08.ic23", ["ic75.13e"] = "merged/a75-09.ic22"}
	for name, alias in pairs(aliases) do
		assert(original.proms[name])
		local bytes = string.rep(name, 74):sub(1, 512)
		palette[alias] = bytes
		specs[name] = native.crc32(bytes)
	end
	arcade.rules["94113"] = {set = original.set, member = original.member, roms = checks, proms = specs}
	local inner = zip(roms)
	local response, calls, state = zip({["roms/arkcrsn5.zip"] = "bad"}), 0
	local opts = {resume = true, keys = {"mame"}, ranking = "party", limit = 50,
		progress = function(s) state = s end,
		get = function(url)
			assert(url == "https://example.invalid/94113.zip")
			calls = calls + 1
			return response, "application/zip", "", url
		end}
	local dir = home.roms .. "mame"
	local folder = dir .. "/_pouet/94113-cruisin-5/media"
	assert(#pouet.update(home, opts).platforms.mame == 0)
	assert(state.failed == 1 and not hg.IsFile(folder .. "/cruisin5.zip"))
	response = zip({["roms/arkcrsn5.zip"] = inner, ["roms/other.zip"] = "ignore", ["../bad"] = "ignore"})
	local entry = pouet.update(home, opts).platforms.mame[1]
	assert(calls == 2 and state.total == 1 and state.done == 1 and state.ready == 0)
	assert(not entry.launchable and state.notice:find("arkanoid.zip", 1, true))
	assert(native.read(folder .. "/cruisin5.zip") == inner and #paths.files(folder) == 1)
	assert(not media.prepare("mame", "tests/fixtures/disks.zip", folder, "94113"))
	assert(not pcall(media.prepare, "mame", "tests/fixtures/disks.zip", folder, "123"))
	assert(native.read(folder .. "/cruisin5.zip") == inner)
	local machine = {name = "Arcade", folder = "mame", launcher = true}
	assert(catalog.load(home, {machine}, pouet.load(home)).mame == 1)
	entry = machine.entries[1]
	local bad = zip({["a75-07.ic24"] = palette["a75-07.ic24"], ["a75-08.ic23"] = string.rep("x", 512)})
	native.write(dir .. "/arkanoid.zip", bad)
	assert(commands.unavailable(home, machine, entry) == state.notice)
	assert(not hg.IsFile(folder .. "/cruisin5/ic73.11e"))
	local donor = zip(palette)
	native.write(dir .. "/arkanoid.zip", donor)
	assert(not commands.unavailable(home, machine, entry) and entry.launchable)
	assert(native.read(dir .. "/arkanoid.zip") == donor)
	for name, alias in pairs(aliases) do
		assert(native.read(folder .. "/cruisin5/" .. name) == palette[alias])
	end
	native.write(home.emulators .. "mame/mame.exe", "")
	local args = commands.build(home, "mame", entry.filename)
	assert(args[3] == folder and args[6] == "cruisin5")
	native.write(folder .. "/cruisin5.zip", "interrupted")
	native.write(dir .. "/arkanoid.zip", bad)
	native.write(folder .. "/cruisin5/ic74.12e", "truncated")
	native.write(dir .. "/cruisin5.zip", zip({["ic74.12e"] = palette["a75-08.ic23"]}))
	assert(pouet.update(home, opts).platforms.mame[1].launchable)
	assert(calls == 2 and state.ready == 1 and state.cached == 1 and not state.notice)
	assert(pouet.update(home, opts).platforms.mame[1].launchable and calls == 2)
	arcade.rules["94113"] = original
end)

test("Pouet settings preserve other INI options and handle keyboard input", function()
	local settings = require("settings")
	local Menu = require("library_menu")
	local home = paths.new(p.project, root .. "/menu")
	local custom = "\239\187\191[display]\r\nfullscreen = false\r\n[Pouet]\r\nLimit = 49 ; keep\r\n[other]\r\nx = y\r\n"
	native.write(home.settings, custom)
	local m = Menu.new(home, true)
	local function press(key)
		local function down(_, code) return code == key end
		return m:update({Pressed = down, Down = down}, 0.02)
	end
	press(hg.K_Return)
	assert(m.message:find("Offline") and not m.worker)
	press(hg.K_Down)
	press(hg.K_Right)
	assert(m.config.platform == "all" and m:rows()[4][1] == "Productions per platform")
	assert(m:platform_hint():find("18 machines"))
	m:save()
	assert(settings.load(home).pouet.platform == "all")
	for _, machine in ipairs(machines) do
		press(hg.K_Right)
		assert(m.config.platform == machine.folder and m:rows()[2][2])
		if not machine.launcher then assert(m:platform_hint():find("browse only")) end
		m:save()
		assert(settings.load(home).pouet.platform == machine.folder)
	end
	press(hg.K_Right)
	assert(m.config.platform == "both")
	press(hg.K_Left)
	assert(m.config.platform == machines[#machines].folder)
	local function select_target(key)
		for i = 1, #machines + 2 do
			if m.config.platform == key then return end
			press(hg.K_Right)
		end
		error("missing target " .. key)
	end
	select_target("mame")
	assert(m.config.platform == "mame")
	assert(m:rows()[3][2] == "Cruisin 5" and m:rows()[4][2] == "MAME 0.277+")
	press(hg.K_Down)
	assert(m.row == 5)
	press(hg.K_Up)
	assert(m.row == 2 and m.config.limit == 49 and m.config.ranking == "thumbs")
	m:save()
	assert(settings.load(home).pouet.platform == "mame")
	select_target("nec_pcfx")
	assert(m:rows()[3][2] == "PCNICCC-FX" and m:rows()[4][2]:find("Mednafen"))
	assert(m:platform_hint():find("pcfx.rom", 1, true))
	press(hg.K_Down)
	assert(m.row == 5)
	press(hg.K_Up)
	assert(m.row == 2 and m.config.limit == 49)
	select_target("sega_megadrive")
	assert(m.config.platform == "sega_megadrive" and m:rows()[2][2] == "Sega Mega Drive")
	m:save()
	assert(settings.load(home).pouet.platform == "sega_megadrive")
	select_target("amiga")
	press(hg.K_Down)
	press(hg.K_Right)
	press(hg.K_Down)
	press(hg.K_Enter)
	assert(press(hg.K_Escape) == "close")
	local cfg = settings.load(home)
	assert(not cfg.display.fullscreen and cfg.pouet.platform == "amiga")
	assert(cfg.pouet.limit == 50 and cfg.pouet.ranking == "party")
	local file = native.read(home.settings)
	assert(file:find("Limit = 50 ; keep\r\n", 1, true) and file:find("[other]\r\nx = y\r\n", 1, true))
	assert(file:sub(1, 3) == custom:sub(1, 3))
	m = Menu.new(home, true)
	press(hg.K_Up)
	assert(m.row == 5 and press(hg.K_F10) == "close")
end)

test("Pouet screenshots survive resume, corrupt transfers and offline selection changes", function()
	local home = paths.new(p.project, root .. "/previews")
	local url = "https://content.pouet.net/files/screenshots/00069/00069724.png"
	local media_url = "https://example.invalid/demo.dsk"
	local dump = home.cache .. "prods.json"
	local prod = {id = 69724, name = "Demo", download = media_url, platforms = {{name = "Amstrad CPC"}},
		screenshot = url:gsub("^https:", "http:")}
	native.write(dump, native.encode({prods = {prod}}))
	local image = native.read("project/resources/screens/amstrad_cpc_464/boot.png")
	local calls, response = {}, "<html>not an image</html>"
	local options = {dump = dump, keys = {"amstrad_cpc"}, limit = 1, get = function(request)
		calls[#calls + 1] = request
		if request == media_url then return "disk", "application/octet-stream", "", request end
		assert(request == url)
		return response
	end}
	local entry = pouet.update(home, options).platforms.amstrad_cpc[1]
	assert(entry.screenshot == url and entry.launchable and not screenshots.cached(home, entry.id))
	assert(#calls == 2 and calls[1] == media_url and calls[2] == url)
	response = image
	pouet.update(home, options)
	pouet.update(home, options)
	assert(#calls == 3 and calls[3] == url)
	local file = assert(screenshots.cached(home, entry.id))
	assert(native.read(file) == image and not hg.IsFile(home.screenshots .. entry.id .. ".pending"))

	local machine = {name = "CPC", folder = "amstrad_cpc"}
	native.write(home.roms .. "amstrad_cpc/A.dsk", "local disk")
	catalog.load(home, {machine}, pouet.load(home))
	assert(machine.default_selection == 1 and machine.entries[1].id == entry.id)
	local preview = screenshots.new(home, true)
	local changed, pic = preview:update(machine.entries[1], 0)
	assert(changed and pic and not preview:update(machine.entries[1], 1))
	changed, pic = preview:update(machine.entries[2], 0)
	assert(changed and not pic)
	changed, pic = preview:update(nil, 0)
	assert(changed and not pic)
	native.write(file, "broken")
	changed, pic = preview:update(entry, 0)
	assert(changed and not pic)
	preview:update(entry, 1)
	assert(not preview.worker and not next(preview.tried))
	pouet.update(home, options)
	assert(#calls == 4 and native.read(file) == image)
end)

test("A late screenshot never replaces the next selection", function()
	local home = paths.new(root .. "/worker/project", root .. "/async previews")
	local image = native.read("project/resources/screens/amstrad_cpc_464/boot.png")
	native.write(home.home .. "/fixture.png", image)
	-- Exercise the real child process and poll loop without an HTTP request.
	native.write(home.project .. "/fetch_screenshot.lua", [[
		local native = require("owl_native")
		assert(arg[3] == "https://content.pouet.net/files/screenshots/00000/00000012.png")
		native.write(arg[1] .. "/db/screenshots/" .. arg[2] .. ".png", native.read(arg[1] .. "/fixture.png"))
	]])
	local preview = screenshots.new(home, false)
	local demo = {id = "12", screenshot = "http://content.pouet.net/files/screenshots/00000/00000012.png"}
	local other = {title = "Local"}
	preview:update(demo, 0)
	preview:update(demo, 0.07)
	assert(not preview.worker)
	preview:update(demo, 0.1)
	assert(preview.worker)
	local changed, pic = preview:update(other, 0)
	assert(changed and not pic)
	for _ = 1, 200 do
		if not preview.worker then break end
		hg.Sleep(hg.time_from_ms(10))
		assert(not preview:update(other, 0.01))
	end
	assert(not preview.worker and screenshots.cached(home, demo.id))
	changed, pic = preview:update(demo, 0)
	assert(changed and pic)
end)

test("Pouet previews require a matching ID and can recover a missing dump URL", function()
	local home = paths.new(p.project, root .. "/legacy previews")
	local url = "https://content.pouet.net/files/screenshots/00000/00000012.png"
	assert(not screenshots.url(13, url) and not screenshots.url("../12", url))
	assert(not screenshots.url(12, url .. ".exe") and not screenshots.url(12, url:gsub("net/", "net.invalid/")))
	local calls = {}
	local file = screenshots.fetch(home, 12, nil, function(request)
		calls[#calls + 1] = request
		if request == url then return native.read("project/resources/screens/amstrad_cpc_464/boot.png") end
		return native.encode({prod = {screenshot = url}})
	end)
	assert(file == home.screenshots .. "12.png" and #calls == 2)
	assert(calls[1] == "https://api.pouet.net/v1/prod/?id=12" and calls[2] == url)
end)

test("Pouet years and screenshot URLs migrate offline from the local dump", function()
	local home = paths.new(p.project, root .. "/years")
	local filename = "pouetdatadump-prods-20261230.json"
	local dump = home.cache .. filename
	local prods = {
		{releaseDate = "1992-08-03", party_year = 1993, party_place = 98, voteup = 132,
			placings = {{ranking = 99}, {ranking = 3}, {ranking = 2}},
			screenshot = "http://content.pouet.net/files/screenshots/00000/00000001.gif"},
		{releaseDate = "0000-00-00", party_year = "2001"},
		{placings = {{year = 2018}, {year = "2014"}}},
		{addedDate = "2024-01-01", party_year = "0000"}
	}
	local entries = {}
	for id, prod in ipairs(prods) do
		prod.id, prod.rank, prod.platforms = id, id, {{name = "Amiga OCS/ECS"}}
		prod.download = "https://example.invalid/" .. id .. ".adf"
		entries[id] = {id = tostring(id), title = "Demo", filename = {id .. ".adf"}}
		native.write(home.roms .. "amiga/" .. id .. ".adf", "disk")
	end
	native.write(home.manifest, native.encode({version = 1, platforms = {amiga = entries},
		source = {dump = {filename = filename}}}))
	assert(pouet.load(home).version == 1)
	native.write(dump, native.encode({prods = prods}))
	native.write(dump .. ".index.json", native.encode({amiga = {}, amstrad_cpc = {}, mame = {}}))
	local old = pouet.load(home).platforms.amiga
	assert(old[1].year == "1992" and old[2].year == "2001" and old[3].year == "2014" and not old[4].year)
	assert(old[1].title == "Demo" and old[1].filename[1] == "1.adf")
	assert(old[1].released == "1992-08-03" and old[1].party_place == 2 and old[1].voteup == 132)
	assert(old[1].screenshot == "https://content.pouet.net/files/screenshots/00000/00000001.gif")
	assert(not hg.IsDir(home.screenshots))
	assert(native.decode(native.read(home.manifest)).platforms.amiga[1].year == "1992")
	prods[3].releaseDate = "2013"
	native.write(dump, native.encode({prods = prods}))
	local requested = false
	local refreshed = pouet.update(home, {dump = dump, keys = {"amiga"}, limit = 1, offline = true,
		get = function() requested = true end})
	assert(not requested)
	assert(#refreshed.platforms.amiga == 4 and refreshed.platforms.amiga[3].year == "2013")
end)

test("party downloads fill 50 slots after missing links, including unranked and zero-vote demos", function()
	local home = paths.new(p.project, root .. "/party fallback")
	local dump, prods = home.cache .. "prods.json", {}
	for i = 1, 51 do
		prods[i] = {id = i, rank = i, name = "Test " .. i, platforms = {{name = "Amstrad CPC"}},
			party_place = i == 1 and 4 or i == 2 and 1 or i == 3 and 5 or 0,
			voteup = i == 4 and 10 or 0, download = "https://example.invalid/" .. i .. ".dsk"}
	end
	prods[#prods + 1] = prods[1]
	native.write(dump, native.encode({prods = prods}))
	local calls, state = 0
	local opts = {dump = dump, keys = {"amstrad_cpc"}, ranking = "party",
		progress = function(s) state = s end,
		get = function(url)
			calls = calls + 1
			if url == prods[2].download then error("missing production") end
			return "test disk", "application/octet-stream", "", url
		end}
	local entries = pouet.update(home, opts).platforms.amstrad_cpc
	assert(#entries == 50 and calls == 51 and state.done == 50 and state.failed == 1)
	assert(entries[1].id == "1" and entries[2].id == "4" and entries[3].id == "3")
	assert(entries[50].id == "51" and entries[50].voteup == 0)
end)

test("Pouet top four, thumbs, index refresh, cancellation and non-destructive resume", function()
	local home = paths.new(p.project, root .. "/pouet jobs")
	local function prod(id, votes, place, rank)
		return {id = id, voteup = tostring(votes), party_place = tostring(place), rank = rank,
			platforms = {{name = "Amstrad CPC"}}, download = "https://example.invalid/" .. id .. ".dsk"}
	end
	local list = {prod(1, 20, 1, 2), prod(2, 45, 4, 1), prod(3, 60, 5, 5),
		prod(4, 30, 1, 4), prod(5, 60, 0, 3), prod(6, 40, 0, 6), prod(1, 20, 1, 2)}
	list[6].placings = {{ranking = "9"}, {ranking = "2"}}
	list[4].releaseDate = "1994-12-01"
	local data = native.encode({prods = list})
	local filename = "pouetdatadump-prods-20261230.json"
	local info = {filename = filename, url = "https://data.pouet.net/" .. filename, size_in_bytes = #data}
	local function get(url)
		if url == pouet.index then return native.encode({latest = {prods = info}}) end
		assert(url == info.url)
		return data
	end
	pouet.update(home, {get = get, dump_only = true})
	assert(not hg.IsFile(home.manifest) and pouet.current(home).filename == filename)
	local keys = {"amstrad_cpc"}
	local function ids(mode)
		local result = {}
		for _, prod in ipairs(pouet.select(home.cache .. filename, keys, mode).amstrad_cpc) do
			table.insert(result, prod.id)
		end
		return table.concat(result, ",")
	end
	assert(ids("party") == "4,1,6,2,5,3")
	assert(ids("thumbs") == "5,3,2,6,4,1")
	local calls = {}
	local opts = {keys = keys, resume = true, ranking = "party", limit = 2,
		get = function(url)
			calls[#calls + 1] = url
			return "test disk", "application/octet-stream", "", url
		end,
		progress = function(s)
			if s.done == 1 then error("simulated interruption") end
		end}
	assert(not pcall(pouet.update, home, opts))
	assert(#calls == 1 and pouet.load(home).platforms.amstrad_cpc[1].id == "4")
	assert(pouet.load(home).platforms.amstrad_cpc[1].year == "1994")
	opts.progress = nil
	local result = pouet.update(home, opts).platforms.amstrad_cpc
	assert(#calls == 2 and #result == 2 and result[2].id == "1")
	opts.limit, opts.ranking = 1, "thumbs"
	result = pouet.update(home, opts).platforms.amstrad_cpc
	assert(#calls == 3 and #result == 3 and result[1].id == "5")
	local saved = native.read(home.manifest)
	info.filename = "pouetdatadump-prods-20270101.json"
	info.url = "https://data.pouet.net/" .. info.filename
	info.size_in_bytes = #data + 1
	assert(not pcall(pouet.update, home, {get = get, dump_only = true}))
	assert(native.read(home.manifest) == saved and pouet.current(home).filename == filename)
end)

test("only managed downloads can be cancelled", function()
	local normal = native.spawn({paths.absolute(arg[-1]), "-e", "os.exit(0)"}, root)
	assert(not pcall(native.cancel_worker, normal))
	local process = native.spawn({paths.absolute(arg[-1]), "-e", "require('harfang').Sleep(10000000000)"}, root, true)
	native.cancel_worker(process)
	local deadline = hg.time_now() + hg.time_from_ms(2000)
	local code
	repeat
		hg.Sleep(hg.time_from_ms(5))
		code = native.poll(process)
	until code or hg.time_now() > deadline
	assert(code and code ~= 0 and not pcall(native.cancel_worker, process))
end)

test("Binary capture keeps large cartridge images separate from diagnostics", function()
	local exe = paths.absolute(arg[-1])
	local script = root .. "/binary output.lua"
	native.write(script, [[io.stderr:write("diagnostic") io.write(string.rep("\0\xff", 1024 * 1024))]])
	assert(native.capture({exe, script}, root, true) == string.rep("\0\xff", 1024 * 1024))
end)

test("Windows argv quoting and nonblocking exit status", function()
	local exe = paths.absolute(arg[-1])
	local script = root .. "/test command.lua"
	native.write(script, "io.write(arg[1])")
	local text = 'run"PHX test & space\\'
	assert(native.capture({exe, script, text}, root) == text)
	native.write(script, "io.write(table.concat(arg, '|'))")
	assert(native.capture({exe, script, "-d2", "", "-d1", "two words.dsk"}, root) == "-d2||-d1|two words.dsk")
	local process = native.spawn({exe, "-e", "os.exit(17)"}, root, true)
	local code
	repeat
		hg.Sleep(hg.time_from_ms(5))
		code = native.poll(process)
	until code
	assert(code == 17)
end)

print("Passed", passed, "test groups")
