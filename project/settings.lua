local hg = require("harfang")
local native = require("owl_native")
local M = {}

local defaults = [[
[display]
; Use true for borderless desktop mode or false for a 1280x720 window.
; Restart Owl Arcade after changing settings.
fullscreen = true
]]

local function parse(text)
	local sections, section = {}, nil
	text = text:gsub("^\239\187\191", "") -- UTF-8 BOM
	for line in text:gmatch("[^\r\n]+") do
		line = line:gsub("[;#].*$", "")
		local name = line:match("^%s*%[([%w_]+)%]%s*$")
		if name then
			name = name:lower()
			sections[name] = sections[name] or {}
			section = sections[name]
		elseif line:match("^%s*%[") then
			section = nil
		elseif section then
			local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
			if key then
				section[key:lower()] = value
			end
		end
	end
	return sections
end

local booleans = {["true"] = true, ["false"] = false, ["1"] = true, ["0"] = false, on = true, off = false}

function M.load(p)
	local text = defaults
	if hg.IsFile(p.settings) then
		local ok, result = pcall(native.read, p.settings)
		if ok then
			text = result
		else
			print("Cannot read settings", p.settings, result)
		end
	else
		local ok, err = pcall(native.write, p.settings, defaults)
		if not ok then
			print("Cannot create settings", p.settings, err)
		end
	end
	local display = parse(text).display or {}
	local fullscreen = display.fullscreen and booleans[display.fullscreen:lower()]
	if display.fullscreen and fullscreen == nil then
		print("Invalid display.fullscreen in " .. p.settings .. ", using true")
	end
	return {display = {fullscreen = fullscreen ~= false}}
end

return M
