-- Bake the static footprints in machine space. Only the carousel displays this layer.
local hg, native = require("harfang"), require("owl_native")
local scene = native.decode(native.read(arg[1]))
local transforms = {}
for _, node in ipairs(scene.nodes) do
	transforms[node.name] = scene.transforms[node.components[1] + 1]
end

-- Measured underside dimensions and offsets in millimetres. Rotate each footprint
-- with its machine node, then blend a tight contact edge into a softer falloff.
local function footprint(name, width, depth, radius, offset_z)
	local t = transforms[name]
	local angle = math.rad(t.rot[2])
	local c, s = math.cos(angle), math.sin(angle)
	local x0, z0 = t.pos[1] * 1000, t.pos[3] * 1000
	return function(x, z)
		local u, v = x - x0, z - z0
		local dx = math.max(0, math.abs(c * u - s * v) - width * 0.5 + radius)
		local dz = math.max(0, math.abs(s * u + c * v - offset_z) - depth * 0.5 + radius)
		local d = math.max(0, math.sqrt(dx * dx + dz * dz) - radius)
		return 0.64 * math.exp(-d / 5) + 0.28 * math.exp(-d / 24)
	end
end

local computer = footprint("a500_cpu", 458, 316, 6, -3)
local monitor = footprint("monitor", 360, 302, 8, 38)
local joystick = footprint("joystick", 82, 98, 12, 0)
local plane = transforms.floor_contact
local size = 1024
local map = hg.Picture(size, size, hg.PF_RGBA32)
-- ground.geo spans one metre, with v = 0 at the back.
for j = 0, size - 1 do
	local z = (plane.pos[3] + (0.5 - (j + 0.5) / size) * plane.scl[3]) * 1000
	for i = 0, size - 1 do
		local x = (plane.pos[1] + ((i + 0.5) / size - 0.5) * plane.scl[1]) * 1000
		local opacity = math.max(computer(x, z), monitor(x, z), joystick(x, z))
		map:SetPixelRGBA(i, j, hg.Color(0, 0, 0, opacity))
	end
end
assert(hg.SavePNG(map, arg[2]))
