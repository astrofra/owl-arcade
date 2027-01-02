local M = {
	name = "Atari VCS", raw = ".a26",
	extensions = {a26 = true, bin = true, rom = true, f8 = true, f6 = true, f4 = true, e7 = true}
}

local banked = {f8 = 8192, f6 = 16384, f4 = 32768}
local other_sizes = {[12288] = true, [24576] = true, [28672] = true, [29696] = true, [61440] = true}

-- Raw VCS cartridges have no signature. The 6507 sees 13 address bits,
-- with A12 high for cartridge reads. Check the reset vector at $1FFC in
-- each possible startup bank, including mirrored sub-4K size intros.
function M.decode(bytes, ext)
	local size = #bytes
	if size < 32 or size > 512 * 1024 then return end
	if banked[ext] and size ~= banked[ext] then return end
	if ext == "e7" and size ~= 8192 and size ~= 12288 and size ~= 16384 then return end
	if size & (size - 1) ~= 0 and not other_sizes[size] then return end
	local magic = bytes:sub(1, 4)
	if magic == "\x89PNG" or magic == "NES\x1a" or magic == "PK\3\4" or bytes:sub(1, 2) == "MZ" then return end
	for offset = size - 3, 1, -4096 do
		local reset = string.unpack("<I2", bytes, offset)
		if reset & 0x1000 ~= 0 and reset ~= 0xffff then return bytes end
	end
end

function M.priority(path, ext)
	local name = path:lower():match("[^/\\]+$")
	local score = ext == "bin" and 1 or 0
	if path:lower():find("__macosx/", 1, true) then score = score + 100 end
	-- hectoByte, Doctor and Tricade ship distinct emulator builds.
	if name:match("%f[%w]stella%f[%W]") then score = score - 30 end
	if name:match("%f[%w]emu%f[%W]") then score = score - 20 end
	if name:match("%f[%w]real%f[%W]") or name:match("%f[%w]vcs%f[%W]") then score = score + 10 end
	if name:match("%f[%w]pal%f[%W]") then score = score - 3 end
	if name:match("%f[%w]ntsc") or name:match("%f[%w]secam") then score = score + 3 end
	return score
end

function M.arguments(p, exe, file)
	-- Keep the original basename for Stella's TV format and mapper detection.
	return {exe, "-basedir", p.home .. "/stella", "-fullscreen", "1",
		"-exitlauncher", "0", "-confirmexit", "0", "-uimessages", "0", "-grabmouse", "0", file}
end

return M
