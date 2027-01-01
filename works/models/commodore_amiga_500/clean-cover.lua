-- Remove collapsed triangles from the FBX cover, keeping its authored normals and UV seams.
-- HARFANG Geometry v2 stores positions separately from the per-corner attribute streams.
local file = assert(io.open(arg[1], "rb"))
local data = file:read("a")
file:close()
assert(data:sub(1, 5) == "HGFF " and string.unpack("<I4", data, 6) == 2, "Expected HARFANG Geometry v2")

local cursor = 10
local function stream(stride)
	local count, start = string.unpack("<I4", data, cursor)
	cursor = start + count * stride
	return data:sub(start, cursor - 1), count
end

local positions = stream(12)
local polygons, count = stream(2)
local indices, corners = stream(4)
assert(corners == count * 3 and polygons == ("\3\0"):rep(count), "Expected a triangulated single-material cover")

local function position(offset)
	local vertex = string.unpack("<I4", indices, offset)
	return positions:sub(vertex * 12 + 1, vertex * 12 + 12)
end

local removed = {}
for i = 0, count - 1 do
	local offset = 12 * i + 1
	local a, b, c = position(offset), position(offset + 4), position(offset + 8)
	if a == b or a == c or b == c then
		removed[#removed + 1] = i
	end
end

local function filtered(bytes, stride, per_face)
	local pieces = {string.pack("<I4", (#bytes // stride) - #removed * per_face)}
	local start = 1
	for _, i in ipairs(removed) do
		local offset = i * stride * per_face
		pieces[#pieces + 1] = bytes:sub(start, offset)
		start = offset + stride * per_face + 1
	end
	pieces[#pieces + 1] = bytes:sub(start)
	return table.concat(pieces)
end

local output = {data:sub(1, 13 + #positions), filtered(polygons, 2, 1), filtered(indices, 4, 3)}
-- Normals, colors, tangent frames and eight UV sets.
for _, stride in ipairs({12, 16, 24, 8, 8, 8, 8, 8, 8, 8, 8}) do
	local bytes, n = stream(stride)
	assert(n == 0 or n == corners, "Unexpected cover stream size")
	output[#output + 1] = n == 0 and string.pack("<I4", 0) or filtered(bytes, stride, 3)
end
output[#output + 1] = data:sub(cursor)
file = assert(io.open(arg[1], "wb"))
assert(file:write(table.concat(output)))
assert(file:close())
print("Removed collapsed cover triangles", #removed)
