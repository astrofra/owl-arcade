local hg = require("harfang")
local native = require("owl_native")
local media = require("media")
local download = require("download")
local M = {index = "https://data.pouet.net/json.php", limit = 50}

function M.load(p)
	if hg.IsFile(p.manifest) then
		local ok, manifest = pcall(function()
			local data = native.decode(native.read(p.manifest))
			assert(type(data.platforms) == "table", "missing platforms")
			for key in pairs(media.platforms) do
				local list = data.platforms[key] or {}
				assert(type(list) == "table", "invalid list")
				for _, item in ipairs(list) do
					assert(type(item) == "table", "invalid entry")
				end
			end
			return data
		end)
		if ok then
			return manifest
		end
		print("Ignoring invalid Pouet cache", manifest)
	end
	return {platforms = {}}
end

local function latest(p)
	local index = native.decode(native.get(M.index))
	local dump = index.latest and index.latest.prods
	if not dump then
		local date = ""
		for key in pairs(index.dumps or {}) do
			if key > date then
				date = key
			end
		end
		dump = index.dumps and index.dumps[date] and index.dumps[date].prods
	end
	assert(dump and dump.filename:match("^[%w_%.%-]+%.json%.?[gx]?[z]?$"), "invalid Pouet dump metadata")
	local file = p.cache .. dump.filename
	if not hg.IsFile(file) then
		print("Downloading", dump.url)
		native.write(file, native.get(dump.url))
	end
	return file, dump
end

local function ranked_before(a, b)
	for _, field in ipairs({"rank", "popularity", "voteup"}) do
		local left, right = tonumber(a[field]) or 0, tonumber(b[field]) or 0
		if field == "rank" then
			left = left > 0 and left or math.huge
			right = right > 0 and right or math.huge
		else
			left, right = -left, -right
		end
		if left ~= right then
			return left < right
		end
	end
	return (a.name or ""):lower() < (b.name or ""):lower()
end

function M.select(file, keys)
	local selected = {}
	for _, key in ipairs(keys) do
		selected[key] = {}
	end
	native.visit_dump(file, function(prod)
		if type(prod.download) ~= "string" or prod.download == "" then
			return
		end
		for key, entries in pairs(selected) do
			for _, platform in pairs(prod.platforms or {}) do
				if platform.name == media.platforms[key].name then
					table.insert(entries, prod)
					break
				end
			end
		end
	end)
	for _, entries in pairs(selected) do
		table.sort(entries, ranked_before)
	end
	return selected
end

local function names(items)
	local list = {}
	for _, item in pairs(items or {}) do
		if item.name then
			table.insert(list, item.name)
		end
	end
	table.sort(list)
	return list
end

local function prepare(p, key, prod, options)
	local id = tostring(prod.id)
	local title = prod.name or ("Pouet #" .. id)
	local slug = title:lower():gsub("[^a-z0-9]+", "-"):sub(1, 64):gsub("^%-", ""):gsub("%-$", "")
	local prefix = "_pouet/" .. id:gsub("%D", "") .. "-" .. (slug ~= "" and slug or "prod")
	local root = p.roms .. key .. "/"
	local folder = root .. prefix
	local fallback = id:gsub("%D", "") .. ".bin"
	local archive = prefix .. "/" .. (download.filename(prod.download) or fallback)
	local entry = {
		id = id, title = title, filename = {archive}, source = "pouet", launchable = false,
		rank = tonumber(prod.rank) or 0, popularity = tonumber(prod.popularity) or 0,
		voteup = tonumber(prod.voteup) or 0, platforms = names(prod.platforms), groups = names(prod.groups),
		download = {url = prod.download, local_archive = archive, status = "not downloaded"},
		launch = {status = "not prepared"}
	}
	if options.metadata then
		return entry, true
	end

	local ok, file, status = pcall(download.fetch, prod.download, folder, fallback, options.get)
	if not ok or not file then
		entry.download.status = ok and status or file
		entry.launch.status = "download failed"
		return entry, false
	end
	archive = file:sub(#root + 1)
	entry.download.local_archive = archive
	entry.download.status = status
	entry.filename = {archive}
	local ready, prepared, reason = pcall(media.prepare, key, file, folder .. "/media")
	if ready and prepared then
		entry.launchable = true
		entry.launch = {status = "ready", media = prepared:sub(#root + 1)}
		entry.filename = {entry.launch.media}
	else
		entry.launch.status = ready and reason or prepared
	end
	return entry, true
end

function M.update(p, options)
	local keys = options.keys or {"amstrad_cpc", "amiga"}
	local limit = options.limit or M.limit
	assert(math.type(limit) == "integer" and limit > 0, "expected a positive --limit")
	for _, key in ipairs(keys) do
		assert(media.platforms[key], "unknown Pouet platform " .. key)
	end
	local file, info = options.dump
	if file then
		info = {filename = file:match("[^/\\]+$"), url = file}
	else
		file, info = latest(p)
	end
	print("Ranking", file)
	local selected = M.select(file, keys)
	local manifest = M.load(p)
	manifest.version = 1
	manifest.generated_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
	manifest.source = {index_url = M.index, dump = info}

	for _, key in ipairs(keys) do
		local entries, failed = {}, {}
		for i, prod in ipairs(selected[key]) do
			if #entries == limit or i > limit * 3 then
				break
			end
			local entry, available = prepare(p, key, prod, options)
			table.insert(available and entries or failed, entry)
			print(key, i, entry.title, entry.download.status, entry.launch.status)
		end
		for _, entry in ipairs(failed) do
			if #entries >= limit then
				break
			end
			table.insert(entries, entry)
		end
		manifest.platforms[key] = entries
		native.write(p.manifest, native.encode(manifest))
	end
	return manifest
end

return M
