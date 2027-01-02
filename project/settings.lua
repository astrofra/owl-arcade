local hg = require("harfang")
local native = require("owl_native")
local media = require("media")
local M = {}

local defaults = [[
[display]
; Use true for borderless desktop mode or false for a 1280x720 window.
; Restart Owl Arcade after changing settings.
fullscreen = true

[pouet]
platform = both
ranking = thumbs
limit = 50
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
	local sections = parse(text)
	local display = sections.display or {}
	local fullscreen = display.fullscreen and booleans[display.fullscreen:lower()]
	if display.fullscreen and fullscreen == nil then
		print("Invalid display.fullscreen in " .. p.settings .. ", using true")
	end
	local config = sections.pouet or {}
	local target = (config.platform or ""):lower()
	local count = math.tointeger(config.limit or "")
	return {
		display = {fullscreen = fullscreen ~= false},
		pouet = {
			platform = (target == "all" or media.platforms[target]) and target or "both",
			ranking = (config.ranking or ""):lower() == "party" and "party" or "thumbs",
			limit = count and math.min(999, math.max(1, count)) or 50
		}
	}
end

-- Patch only our three keys, preserving comments, other sections and line endings.
function M.save_pouet(p, config)
	local text = hg.IsFile(p.settings) and native.read(p.settings) or defaults
	local newline = text:find("\r\n", 1, true) and "\r\n" or "\n"
	local lines, found, active, last = {}, {}
	local bom = text:match("^\239\187\191") or ""
	for line in (text:sub(#bom + 1):gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do
		local header = line:match("^%s*%[([%w_]+)%]")
		if line:match("^%s*%[") then active = header and header:lower() == "pouet" end
		if active then
			last = #lines + 1
			local key = line:match("^%s*([%w_]+)%s*=")
			key = key and key:lower()
			if key and config[key] then
				found[key] = true
				line = line:gsub("^(%s*[%w_]+%s*=%s*)[^;#%s]*", function(prefix)
					return prefix .. config[key]
				end)
			end
		end
		lines[#lines + 1] = line
	end
	if not last then
		lines[#lines + 1] = "[pouet]"
		last = #lines
	end
	for _, key in ipairs({"platform", "ranking", "limit"}) do
		if not found[key] then
			table.insert(lines, last + 1, key .. " = " .. config[key])
			last = last + 1
		end
	end
	local updated = table.concat(lines, newline)
	if updated:sub(-1) ~= "\n" then updated = updated .. newline end
	native.write(p.settings, bom .. updated)
end

return M
