local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local M = {}

local archives = {}
for ext in ([[
	zip lha lzh rar 7z gz tgz tar bz2 xz bin rom
	dsk cpr adf adz ipf dms bxy do po woz nib atr xex atx car a26 e7 f4 f6 f8
	d64 d71 d81 g64 t64 tap prg p00 crt lnx dfi nes fds sms gen md smd sfc smc fig swc dem
	scl sna spg szx trd tzx z80 cas cdi gdi iso chd cue elf vms hdm dim xdf
]]):gmatch("%w+") do
	archives[ext] = true
end

local function basename(text)
	text = text:gsub("%%(%x%x)", function(code)
		return string.char(tonumber(code, 16))
	end)
	local name = text:match("[^:/\\]+$")
	if paths.safe_name(name) and #name <= 180 then
		return name
	end
end

function M.filename(url)
	local query = url:match("%?([^#]+)") or ""
	for key, value in query:gmatch("([^=&]+)=([^&]+)") do
		if key == "filename" or key == "file" or key == "media" then
			return basename(value:gsub("%+", " "))
		end
	end
	return basename(url:match("^https?://[^/]+(/[^?#]*)") or "")
end

local function host(url)
	return url:lower():match("^https?://([^/]+)")
end

local function is_archive(url)
	return archives[media.ext(M.filename(url) or "")]
end

local function mirrors(url)
	local path = url:match("^https?://files%.scene%.org/view/(.+)") or url:match("^https?://files%.scene%.org/get/(.+)")
	if not path then
		return {url}
	end
	local list = {}
	for _, prefix in ipairs({"get", "get:de-https", "get:fi-https", "get:hu-https", "get:jp-https", "get:us-http"}) do
		list[#list + 1] = "https://files.scene.org/" .. prefix .. "/" .. path
	end
	return list
end

-- Resolve landing pages lazily. A direct download requires just one GET.
function M.fetch(url, folder, fallback, get, refresh, disc)
	get = get or native.get
	-- A job can stop after writing an archive but before publishing its manifest.
	-- This directory belongs to one production, including redirects with a new filename.
	for _, name in ipairs(refresh and {} or paths.files(folder)) do
		local file = folder .. "/" .. name
		if (archives[media.ext(name)] or name == fallback) and
			(media.ext(name) ~= "zip" or pcall(native.zip, file)) then
			return file, "cached"
		end
	end
	local queue, seen, pages = {}, {}, 0
	local function enqueue(link, depth)
		if not host(link) or depth > 3 or #queue >= 64 then
			return
		end
		for _, candidate in ipairs(mirrors(link)) do
			if not seen[candidate] then
				seen[candidate] = true
				table.insert(queue, {url = candidate, depth = depth})
			end
		end
	end

	enqueue(url, 0)
	local staging = folder .. "/.download.part"
	local last = "no supported download link"
	for _, item in ipairs(queue) do
		local candidate = item.url
		local name = M.filename(candidate) or fallback
		if pages >= 12 and not is_archive(candidate) then
			goto continue
		end
		local ok, body, mime, disposition, final, staged = pcall(get, candidate, staging, disc)
		if not ok then
			last = body
		elseif mime:lower():find("text/html", 1, true) or body:sub(1, 32):lower():match("^%s*<!doctype html")
			or body:sub(1, 32):lower():match("^%s*<html") then
			if staged then os.remove(staging) end
			pages = pages + 1
			for href in body:gmatch("<[aA]%s+[^>]-[hH][rR][eE][fF]%s*=%s*['\"]([^'\"]+)['\"]") do
				local resolved, link = pcall(native.join_url, final, (href:gsub("&amp;", "&")))
				if resolved and (is_archive(link) or link:find("/get", 1, true)
					or (host(link) == host(final) and not link:match("/$"))) then
					enqueue(link, item.depth + 1)
				end
			end
		else
			local header = disposition:match('[Ff]ilename="?([^";]+)')
			name = header and basename(header) or M.filename(final) or name
			-- Never store executable or configuration extensions from an HTTP header.
			if not archives[media.ext(name)] then
				name = fallback
			end
			local file = folder .. "/" .. name
			if not staged then native.write(staging, body) end
			-- A cancelled transfer must never replace a complete archive.
			if media.ext(name) ~= "zip" or (body:sub(1, 2) == "PK" and pcall(native.zip, staging)) then
				native.publish(staging, file)
				return file, "downloaded"
			end
			os.remove(staging)
			last = "invalid zip response"
		end
		::continue::
	end
	return nil, "download failed: " .. last
end

return M
