local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")

return function(file)
	local ext = file:lower():match("%.([%w]+)$")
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
