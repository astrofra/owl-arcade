local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}

local packed = {zip = true, ["7z"] = true, rar = true, tgz = true, lha = true, lzh = true}

local function extension(name)
	return name:lower():match("%.([%w]+)$") or ""
end

function M.supports(system, name)
	local ext = extension(name)
	if name:lower() == "readme.md" then return false end
	return system.extensions[ext] or packed[ext] or name:lower():match("%.tar%.gz$") ~= nil
end

local function save(destination, name, data, bytes, system)
	if data ~= bytes or system.normalize then name = name:gsub("%.[%w]+$", system.raw) end
	local output = destination .. "/" .. name
	native.write(output, bytes)
	return output
end

local function archive_reader(file)
	local ext = extension(file)
	local reader
	if ext == "zip" then
		reader = native.zip
	elseif ext == "lha" or ext == "lzh" then
		if not native.lha then return nil, "Run 0-build_native.bat to enable LHA archives" end
		reader = native.lha
	end
	if reader then
		return reader(file), function(member) return reader(file, member) end
	end
	-- Windows bsdtar streams the chosen member to stdout. Archive paths are
	-- never passed to a shell or used as output paths.
	local dir = paths.absolute(native.env("SystemRoot") .. "/System32")
	local tar = dir .. "/tar.exe"
	if not hg.IsFile(tar) then return nil, "Windows tar.exe required for this archive" end
	local names = {}
	for name in native.capture({tar, "-tf", file}, dir):gmatch("[^\r\n]+") do
		if not name:find("[*?%[%]]") then names[#names + 1] = name end
	end
	return names, function(member)
		return native.capture({tar, "-xOf", file, "--", member}, dir, true)
	end
end

function M.prepare(system, file, destination)
	local ext = extension(file)
	if system.extensions[ext] then
		local original = native.read(file)
		local bytes = system.decode(original, ext)
		if not bytes then return nil, "Invalid " .. system.name .. " cartridge" end
		if bytes == original and (not system.normalize or "." .. ext == system.raw) then return file end
		return save(destination, file:match("[^/\\]+$"), original, bytes, system)
	end
	if not M.supports(system, file) then return nil, "Unsupported " .. system.name .. " archive" end
	local names, read = archive_reader(file)
	if not names then return nil, read end
	local candidates = {}
	for _, path in ipairs(names) do
		local name = path:match("[^/\\]+$")
		if paths.safe_name(name) and system.extensions[extension(name)] and not name:match("^%._") then
			candidates[#candidates + 1] = {path = path, name = name, score = system.priority(path, extension(name))}
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score < b.score end
		return a.path < b.path
	end)
	for _, item in ipairs(candidates) do
		local ok, data = pcall(read, item.path)
		local bytes = ok and system.decode(data, extension(item.name))
		if bytes then return save(destination, item.name, data, bytes, system) end
	end
	return nil, "No " .. system.name .. " cartridge in archive"
end

return M
