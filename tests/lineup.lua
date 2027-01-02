-- Offline check of source geometry. No mesh inspection in the carousel.
local hg = require("harfang")
local native = require("owl_native")
local root = "project/resources/"
local width, height = 640, 360

-- Match the chassis, excluding controllers, cables, drives and monitors.
local shells = {
	amstrad_cpc_464 = {"Amstrad-CPC-464_44"},
	apple_2_e = {"Apple2_Body_96"},
	arcade = {"arcade_42"},
	atari_800_xl = {"XLCaseBottom", "XLFrontCaseUpper", "XLTopCase"},
	atari_vcs_2600 = {"Atari2600_40"},
	commodore_64 = {"Upper_panel_low001_48", "Bottom_panel_low001_49"},
	commodore_amiga_500 = {"Amiga_up_44", "amiga_Down_48"},
	commodore_amiga_cd32 = {"CD32_Plastic"},
	nec_pcfx = {"console_m_PCFX_0"},
	nintendo_nes = {"NES_Upper", "NES_Base"},
	snk_neo_geo_mvs = {"MVS_Cabinet"},
	sega_dreamcast = {"DC_Case"},
	sega_master_system = {"SMS_Console"},
	sega_megadrive = {"MD_Chassis"},
	sharp_x68000 = {"X68_Main_Twin_Tower_Chassis"},
	sinclair_zx_spectrum_128k = {"ZX_Case", "ZX_Details"},
	nintendo_snes = {"SNES_42"},
	tandy_trs_80 = {"Computer_01b"}
}

local function matrix(t)
	return hg.TransformationMat4(hg.Vec3(table.unpack(t.pos)), hg.Vec3(table.unpack(t.rot)) * hg.Deg(1),
		hg.Vec3(table.unpack(t.scl)))
end

local function visit(path, parent, part, draw)
	local scene = native.decode(native.read(root .. path))
	local nodes, world = {}, {}
	for _, node in ipairs(scene.nodes) do
		nodes[node.idx] = node
	end
	local function transform(node)
		if not world[node.idx] then
			local t = scene.transforms[node.components[1] + 1]
			local base = t.parent and transform(nodes[t.parent]) or parent
			world[node.idx] = base * matrix(t)
		end
		return world[node.idx]
	end
	for _, node in ipairs(scene.nodes) do
		if not node.disabled then
			local object = scene.objects and scene.objects[node.components[3] + 1]
			if object then draw(object.name, transform(node), part) end
			if node.instance then
				visit(scene.instances[node.instance + 1].name, transform(node), part or node.name, draw)
			end
		end
	end
end

-- Count each covered pixel once regardless of occlusion or triangle density.
local function triangle(mask, x, y, a, b, c)
	if y[a] > y[c] then a, c = c, a end
	if y[a] > y[b] then a, b = b, a end
	if y[b] > y[c] then b, c = c, b end
	-- The cabinet base extends below the frame. Only visible pixels affect its centre.
	for row = math.ceil(y[a] - 0.5), math.min(height, math.ceil(y[c] - 0.5)) - 1 do
		local scan = row + 0.5
		local i, j = a, b
		if scan >= y[b] then i, j = b, c end
		local left = x[a] + (x[c] - x[a]) * (scan - y[a]) / (y[c] - y[a])
		local right = x[i] + (x[j] - x[i]) * (scan - y[i]) / (y[j] - y[i])
		if left > right then left, right = right, left end
		for col = math.ceil(left - 0.5), math.ceil(right - 0.5) - 1 do
			mask[row * width + col] = true
		end
	end
end

local function check(machine, view, focal)
	local id, tv = machine.scene, machine.tv
	local cabinet = id == "arcade" or id == "snk_neo_geo_mvs"
	local top, bottom, glass_top, glass_bottom = height, 0, height, 0
	local shells_by_name, mask = {}, {}
	for _, name in ipairs(shells[id]) do shells_by_name[name] = true end
	local lo, hi = math.huge, -math.huge
	local function draw(path, world, part)
		local on_tv = tv and (part == tv.node or part == "glass")
		local scale = machine.scale * (machine.display_scale or 1) * (on_tv and tv.scale or 1)
		local origin = hg.Vec3(machine.x, 0, machine.z)
		if tv and not on_tv then
			origin = origin + hg.Vec3(tv.console_x or 0, 0, tv.console_z or 0)
		end

		-- HARFANG Geometry v0–2 stores float3 vertices, byte pairs and uint32 indices.
		local data = native.read(root .. path)
		local magic, version, count, offset = string.unpack("<c5I4I4", data)
		assert(magic == "HGFF " and version <= 2, path)
		local x, y, span = {}, {}, {}
		local shell = shells_by_name[path:match("([^/]+)%.geo$")]
		for index = 0, count - 1 do
			local vx, vy, vz
			vx, vy, vz, offset = string.unpack("<fff", data, offset)
			local p = world * hg.Vec3(vx, vy, vz)
			if shell then
				-- The CPC keyboard is rotated within its mesh. The SNES shares a mesh with accessories.
				if id == "amstrad_cpc_464" then
					span[index] = p.x * math.cos(math.rad(1.773)) + p.z * math.sin(math.rad(1.773))
				elseif id ~= "nintendo_snes" or (math.abs(p.z) < 0.122 and math.abs(p.x) < 0.105) then
					span[index] = machine.height_mm and p.y or p.x
				end
			end
			local q = view * (origin + p * scale)
			x[index] = width / 2 + focal * q.x / q.z
			y[index] = height / 2 - focal * q.y / q.z
			assert(q.z > 0 and x[index] > 0 and x[index] < width and y[index] > 0, path)
			if cabinet then
				top, bottom = math.min(top, y[index]), math.max(bottom, y[index])
				if part == "glass" then
					glass_top, glass_bottom = math.min(glass_top, y[index]), math.max(glass_bottom, y[index])
				end
			else
				assert(y[index] < height * 0.78, path)
			end
		end
		local faces, start = string.unpack("<I4", data, offset)
		local cursor = start + 2 * faces + 4
		for face = start, start + 2 * faces - 1, 2 do
			local size, material = data:byte(face, face + 1)
			local a, b
			for i = 1, size do
				local c
				c, cursor = string.unpack("<I4", data, cursor)
				if span[c] and (id ~= "amstrad_cpc_464" or material == 1) then
					lo, hi = math.min(lo, span[c]), math.max(hi, span[c])
				end
				if i == 1 then a = c end
				if i > 2 then triangle(mask, x, y, a, b, c) end
				b = c
			end
		end
	end
	visit("machines/" .. id .. ".scn", hg.Mat4.Identity, nil, draw)
	draw("screens/" .. id .. "/Screen.geo", hg.Mat4.Identity, "glass")
	local sx, sy, pixels = 0, 0, 0
	for index in pairs(mask) do
		if cabinet then
			assert(index % width > width * 0.32, id .. " covers the selector")
			if index // width > height * 0.60 then
				assert(index % width < width / 2 + height * 0.42, id .. " covers the title")
			end
		end
		sx, sy, pixels = sx + index % width + 0.5, sy + index // width + 0.5, pixels + 1
	end
	local cx, cy = sx / pixels / width, sy / pixels / height
	local mm = (hi - lo) * 1000
	local physical = machine.width_mm or machine.height_mm
	print(("%s  %.1f mm  scale %.6f  centre %.2f%% %.2f%%"):format(id, mm, physical / machine.mesh_mm, cx * 100, cy * 100))
	assert(math.abs(mm - machine.mesh_mm) <= 0.06, id .. " chassis changed")
	assert(math.abs(physical / machine.mesh_mm - machine.scale) <= 0.000001, id .. " scale changed")
	assert(math.abs(cx - 0.565) < 0.002, id .. " horizontal framing changed")
	if cabinet then
		assert(top > 0.05 * height and top < 0.1 * height, id .. " marquee clearance")
		assert(bottom > 1.3 * height and bottom < 1.5 * height, id .. " cabinet crop")
		assert(glass_bottom < 0.66 * height and glass_bottom - glass_top > 0.25 * height, id .. " CRT framing")
		assert(math.abs(cy - 0.543) < 0.005, id .. " visible centre changed")
	else
		assert(math.abs(cy - 0.40) < 0.002, id .. " vertical framing changed")
	end
end

return function(machines)
	local scene = native.decode(native.read(root .. "background.scn"))
	local view = hg.InverseFast(matrix(scene.transforms[1]))
	local focal = height / (2 * math.tan(scene.cameras[1].fov / 2))
	for _, machine in ipairs(machines) do
		check(machine, view, focal)
	end
end
