-- Build one temporary mesh in millimetres so adjacent parts occlude one another.
-- Keep the 23 object transforms, slot indices and authored UV0 on the actual model.
local hg = require("harfang")
local native = require("owl_native")
local mode, folder, path, shell_path = arg[1], arg[2], arg[3], arg[4]
local scene = native.decode(native.read(folder .. "/a500_cpu.scn"))
local header = "HGFF " .. string.pack("<I4", 2)
-- HARFANG Geometry v2: positions, polygons, bindings, normals, colors, tangent frames,
-- eight corner UV streams, then skin weights and bind poses (unused on the A500).
local strides = {12, 2, 4, 12, 16, 24, 8, 8, 8, 8, 8, 8, 8, 8}

local function read_geometry(file)
	local data, mesh = native.read(file), {}
	assert(data:sub(1, #header) == header, file)
	local cursor = #header + 1
	for i, stride in ipairs(strides) do
		local count, start = string.unpack("<I4", data, cursor)
		cursor = start + count * stride
		mesh[i] = data:sub(start, cursor - 1)
	end
	assert(data:sub(cursor) == string.rep("\0", 8), "Expected unskinned geometry")
	return mesh
end

local function write_geometry(file, mesh)
	local data = {header}
	for i, stride in ipairs(strides) do
		local bytes = mesh[i] or ""
		data[#data + 1] = string.pack("<I4", #bytes // stride)
		data[#data + 1] = bytes
	end
	data[#data + 1] = string.rep("\0", 8)
	native.write(file, table.concat(data))
end

-- Match HARFANG's polygon fan when a chart seam cuts across a quad.
local function triangulate(mesh)
	if #mesh[2] * 6 == #mesh[3] then
		return
	end
	local faces, corners, base = {}, {}, 0
	for f = 1, #mesh[2], 2 do
		local count, slot = mesh[2]:byte(f, f + 1)
		for i = 1, count - 2 do
			faces[#faces + 1] = string.char(3, slot)
			table.insert(corners, base)
			table.insert(corners, base + i)
			table.insert(corners, base + i + 1)
		end
		base = base + count
	end
	mesh[2] = table.concat(faces)
	for i = 3, #strides do
		if #mesh[i] > 0 then
			local data, stride = {}, strides[i]
			for j, k in ipairs(corners) do
				data[j] = mesh[i]:sub(k * stride + 1, (k + 1) * stride)
			end
			mesh[i] = table.concat(data)
		end
	end
end

local function transform(bytes, matrix, is_normal)
	local values = {}
	for i = 1, #bytes, 12 do
		local x, y, z = string.unpack("<fff", bytes, i)
		local v = matrix * hg.Vec3(x, y, z)
		v = is_normal and hg.Normalize(v) or v * 1000
		values[#values + 1] = string.pack("<fff", v.x, v.y, v.z)
	end
	return table.concat(values)
end

local matrices, merged = {}, {{}, {}, {}, {}}
local offset, cursor = 0, 1
local baked = mode == "split" and read_geometry(path)
local atlas = baked and baked[8]
local shell = {}
for _, node in ipairs(scene.nodes) do
	local obj = scene.objects[node.components[3] + 1]
	local file = folder .. "/" .. obj.name:match("[^/]+$")
	local mesh = read_geometry(file)
	triangulate(mesh)
	assert(#mesh[4] == 3 * #mesh[3], "Missing corner normals")
	if atlas then
		local length = #mesh[3] * 2
		mesh[8] = atlas:sub(cursor, cursor + length - 1)
		assert(#mesh[8] == length, "Incomplete AO atlas")
		-- Pass only the shell triangles to the finish bake, in assembly millimetres.
		-- Each corner stores XYZ and UV1 so a stain can cross an atlas seam.
		for _, uniform in ipairs(obj.materials[1].values) do
			if uniform.name == "uOpenPBRSurface" and uniform.value[3] == 1 then
				assert(#obj.materials == 1, "Expected a single shell material")
				local first = (cursor - 1) // 8
				for corner = first, first + length // 8 - 1 do
					local index = string.unpack("<I4", baked[3], corner * 4 + 1)
					local xyz = baked[1]:sub(index * 12 + 1, index * 12 + 12)
					shell[#shell + 1] = xyz .. atlas:sub(corner * 8 + 1, corner * 8 + 8)
				end
			end
		end
		-- glTF requires consecutive TEXCOORD sets, including on the two untextured labels.
		if #mesh[7] == 0 then
			mesh[7] = string.rep("\0", length)
		end
		cursor = cursor + length
		write_geometry(file, mesh)
	else
		assert(mode == "merge")
		local t = scene.transforms[node.components[1] + 1]
		local m = hg.TransformationMat4(hg.Vec3(table.unpack(t.pos)), hg.Vec3(table.unpack(t.rot)) * hg.Deg(1), hg.Vec3(table.unpack(t.scl)))
		if t.parent then
			m = matrices[t.parent] * m
		end
		matrices[node.idx] = m
		local ok, inv = hg.Inverse(hg.Mat3(m))
		assert(ok)
		local indices = {}
		for i = 1, #mesh[3], 4 do
			indices[#indices + 1] = string.pack("<I4", offset + string.unpack("<I4", mesh[3], i))
		end
		offset = offset + #mesh[1] // 12
		table.insert(merged[1], transform(mesh[1], m, false))
		table.insert(merged[2], mesh[2])
		table.insert(merged[3], table.concat(indices))
		table.insert(merged[4], transform(mesh[4], hg.Transpose(inv), true))
	end
end
if atlas then
	assert(cursor == #atlas + 1, "Unexpected AO atlas size")
	assert(#shell > 0, "Missing A500 shell")
	native.write(shell_path, table.concat(shell))
else
	for i, blocks in ipairs(merged) do
		merged[i] = table.concat(blocks)
	end
	write_geometry(path, merged)
end
