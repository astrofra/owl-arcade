local hg = require("harfang")
local native = require("owl_native")
local M = {}

function M.absolute(path)
	path = path:gsub("\\", "/")
	if not hg.IsPathAbsolute(path) then
		path = hg.GetCurrentWorkingDirectory():gsub("\\", "/") .. "/" .. path
	end
	return hg.FactorizePath(path):gsub("/$", "")
end

function M.new(project, home)
	project = M.absolute(project)
	local installed = project:match("/data$") ~= nil
	local root = M.absolute(project .. "/..")
	local default_home = installed and (native.env("LOCALAPPDATA") .. "/Owl Arcade") or root
	home = M.absolute(home or native.env("OWL_ARCADE_HOME") or default_home)
	return {
		project = project, root = root, home = home, installed = installed,
		settings = home .. "/owl-arcade.ini",
		assets = project .. "/assets_compiled", xml = project .. "/mame.xml",
		roms = home .. "/roms/", emulators = (installed and root or home) .. "/bin/emulators/",
		cache = home .. "/_temp/", manifest = home .. "/db/pouet-library.json",
		screenshots = home .. "/db/screenshots/",
		dump = home .. "/_temp/pouet-current.json", progress = home .. "/_temp/pouet-progress.json"
	}
end

function M.files(dir)
	local names = {}
	if hg.IsDir(dir) then
		local entries = hg.ListDir(dir, hg.DE_File)
		for index = 1, #entries do
			local name = entries[index].name
			if name:sub(1, 1) ~= "." then
				names[#names + 1] = name
			end
		end
	end
	table.sort(names)
	return names
end

function M.safe_name(name)
	if type(name) ~= "string" or name == "" or name:find('[%c<>:"/\\|?*]') or name:find("[%. ]$") then
		return false
	end
	local base = name:lower():match("^[^.]*"):gsub(" +$", "")
	return not (base == "aux" or base == "con" or base == "nul" or base == "prn"
		or base:match("^com%d$") or base:match("^lpt%d$"))
end

function M.media_path(dir, relative)
	if type(relative) ~= "string" or relative == "" or relative:match("^/") then
		return nil
	end
	for name in (relative .. "/"):gmatch("(.-)/") do
		if not M.safe_name(name) then
			return nil
		end
	end
	return dir .. "/" .. relative
end

return M
