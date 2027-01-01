local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local arcade = require("arcade")
local download = require("download")
local M = {index = "https://data.pouet.net/json.php", limit = 50, keys = {"amstrad_cpc", "amiga"}}
local cache_version = 2
local indexed_keys = {"amstrad_cpc", "amiga", "sega_megadrive", "mame"}

local function read_manifest(p)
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

local function notify(options, state)
	if options.progress then options.progress(state) end
end

local function valid_dump(dump)
	return type(dump) == "table" and type(dump.filename) == "string"
		and dump.filename:match("^pouetdatadump%-prods%-%d%d%d%d%d%d%d%d%.json%.?[gx]?[z]?$")
end

function M.current(p)
	if hg.IsFile(p.dump) then
		local ok, info = pcall(function() return native.decode(native.read(p.dump)) end)
		if ok and valid_dump(info) and hg.IsFile(p.cache .. info.filename) then return info end
	end
	-- Libraries created before the settings screen only recorded this in the manifest.
	local source = read_manifest(p).source
	local info = type(source) == "table" and source.dump
	if valid_dump(info) and hg.IsFile(p.cache .. info.filename) then return info end
end

local function latest(p, options)
	notify(options, {phase = "Checking data.pouet.net"})
	local get = options.get or native.get
	local index = native.decode(get(M.index))
	local dump = index.latest and index.latest.prods
	if not dump then
		local date = ""
		for key, item in pairs(index.dumps or {}) do
			if key > date and item.prods then date = key end
		end
		dump = index.dumps and index.dumps[date] and index.dumps[date].prods
	end
	assert(valid_dump(dump) and dump.url:match("^https://data%.pouet%.net/") and
		dump.url:match("[^/]+$") == dump.filename, "Invalid Pouet dump metadata")
	local file = p.cache .. dump.filename
	local size = tonumber(dump.size_in_bytes)
	if not hg.IsFile(file) or (size and #native.read(file) ~= size) then
		notify(options, {phase = "Downloading database", title = dump.filename})
		local bytes = get(dump.url)
		assert(not size or #bytes == size, "Incomplete Pouet dump")
		-- Keep the previous dump usable until parsing succeeds, even on cancellation.
		local staging = p.cache .. "pending-" .. dump.filename
		native.write(staging, bytes)
		return staging, dump, bytes
	end
	return file, dump
end

local function place(prod)
	local best = tonumber(prod.party_place) or 0
	for _, placing in pairs(prod.placings or {}) do
		local n = tonumber(placing.ranking)
		if n and n > 0 and (best <= 0 or n < best) then best = n end
	end
	return best
end

local function release_year(prod)
	local released = media.year(prod.releaseDate) or media.year(prod.party_year)
	if released then return released end
	-- A production may have competed more than once. Ignore the Pouët upload date.
	for _, placing in pairs(prod.placings or {}) do
		local y = media.year(placing.year)
		if y and (not released or y < released) then released = y end
	end
	return released
end

-- Visit the dump once for all platforms.
local function collect(file, keys, on_index)
	local selected, platforms = {}, {}
	for _, key in ipairs(keys) do
		selected[key] = {}
		if key ~= "mame" then platforms[media.platforms[key].name] = key end
	end
	local function add(key, prod)
		-- The Genesis category also lists a video-only 32X demo tape.
		if key == "sega_megadrive" and media.ext(download.filename(prod.download) or "") == "wmv" then return end
		table.insert(selected[key], {
			id = tostring(prod.id), name = prod.name, year = release_year(prod), download = prod.download,
			rank = tonumber(prod.rank) or 0, voteup = tonumber(prod.voteup) or 0,
			popularity = tonumber(prod.popularity) or 0, party_place = place(prod),
			platforms = names(prod.platforms), groups = names(prod.groups)
		})
	end
	local count = 0
	native.visit_dump(file, function(prod)
		count = count + 1
		if on_index and count % 1500 == 0 then on_index() end
		if type(prod.download) ~= "string" or not prod.download:match("^https?://") or
			not tostring(prod.id):match("^%d+$") then return end
		if selected.mame and arcade.rules[tostring(prod.id)] then add("mame", prod) end
		for _, platform in pairs(prod.platforms or {}) do
			local key = platforms[platform.name]
			if key then add(key, prod) end
		end
	end)
	return selected
end

local function ranked(key, entries, mode)
	if key == "mame" then mode = "rank" end
	assert(mode == "thumbs" or mode == "party" or mode == "rank", "Unknown Pouet ranking")
	local list, seen = {}, {}
	for _, item in ipairs(entries) do
		if not seen[item.id] and (mode ~= "party" or (item.party_place >= 1 and item.party_place <= 4)) then
			list[#list + 1], seen[item.id] = item, true
		end
	end
	table.sort(list, function(a, b)
		if mode == "party" and a.party_place ~= b.party_place then return a.party_place < b.party_place end
		if mode ~= "rank" and a.voteup ~= b.voteup then return a.voteup > b.voteup end
		local ar = a.rank > 0 and a.rank or math.huge
		local br = b.rank > 0 and b.rank or math.huge
		if ar ~= br then return ar < br end
		if a.popularity ~= b.popularity then return a.popularity > b.popularity end
		if a.voteup ~= b.voteup then return a.voteup > b.voteup end
		return tonumber(a.id) < tonumber(b.id)
	end)
	return list
end

function M.select(file, keys, mode)
	local selected = collect(file, keys)
	for key, list in pairs(selected) do selected[key] = ranked(key, list, mode or "rank") end
	return selected
end

local function candidates(p, options)
	local current = M.current(p)
	local file, info, pending
	if options.local_only and not current then return end
	if (options.local_only or options.resume) and current then
		file, info = p.cache .. current.filename, current
	else
		file, info, pending = latest(p, options)
	end
	local dest = p.cache .. info.filename
	local cache = dest .. ".index.json"
	if not pending and current and current.filename == info.filename and hg.IsFile(cache) then
		local ok, index = pcall(function() return native.decode(native.read(cache)) end)
		if ok and type(index) == "table" and index.version == cache_version
			and type(index.amstrad_cpc) == "table" and type(index.amiga) == "table"
			and type(index.mame) == "table" and type(index.sega_megadrive) == "table" then
			return index, info
		end
	end
	notify(options, {phase = "Indexing productions", title = info.filename})
	local index = collect(file, indexed_keys, options.on_index)
	index.version = cache_version
	assert(#index.amiga + #index.amstrad_cpc + #index.sega_megadrive + #index.mame > 0, "Empty Pouet database")
	if pending then
		native.write(dest, pending)
		os.remove(file)
	end
	native.write(cache, native.encode(index))
	native.write(p.dump, native.encode(info))
	return index, info
end

local function update_years(manifest, index)
	for key in pairs(media.platforms) do
		local entries = manifest.platforms[key]
		if entries and index[key] then
			local years = {}
			for _, prod in ipairs(index[key]) do years[prod.id] = prod.year end
			for _, entry in ipairs(entries) do
				entry.year = years[tostring(entry.id)] or entry.year
			end
		end
	end
	manifest.version = cache_version
end

function M.load(p, on_index)
	local manifest = read_manifest(p)
	-- Upgrade an existing library once from its local dump, including titles
	-- outside the current ranking and download limit.
	if (tonumber(manifest.version) or 1) < cache_version and next(manifest.platforms) then
		local ok, err = pcall(function()
			local index = candidates(p, {local_only = true, on_index = on_index})
			if not index then return end
			update_years(manifest, index)
			native.write(p.manifest, native.encode(manifest))
		end)
		if not ok then print("Cannot update Pouet years", err) end
	end
	return manifest
end

local function prepare(p, key, prod, options, refresh)
	local id = tostring(prod.id)
	local title = prod.name or ("Pouet #" .. id)
	local slug = title:lower():gsub("[^a-z0-9]+", "-"):sub(1, 64):gsub("^%-", ""):gsub("%-$", "")
	local prefix = "_pouet/" .. id .. "-" .. (slug ~= "" and slug or "prod")
	local root = p.roms .. key .. "/"
	local folder = root .. prefix
	local fallback = id .. ".bin"
	local archive = prefix .. "/" .. (download.filename(prod.download) or fallback)
	local entry = {
		id = id, title = title, year = prod.year, filename = {archive}, source = "pouet", launchable = false,
		rank = tonumber(prod.rank) or 0, popularity = tonumber(prod.popularity) or 0,
		voteup = tonumber(prod.voteup) or 0, party_place = prod.party_place,
		platforms = prod.platforms, groups = prod.groups,
		download = {url = prod.download, local_archive = archive, status = "not downloaded"},
		launch = {status = "not prepared"}
	}
	if options.metadata then
		return entry, true
	end

	local ok, file, status = pcall(download.fetch, prod.download, folder, fallback, options.get, refresh)
	if not ok or not file then
		entry.download.status = ok and status or file
		entry.launch.status = "download failed"
		return entry, false
	end
	archive = file:sub(#root + 1)
	entry.download.local_archive = archive
	entry.download.status = status
	entry.filename = {archive}
	local ready, prepared, reason = pcall(media.prepare, key, file, folder .. "/media", id)
	if ready and prepared then
		entry.launchable = true
		entry.launch = {status = "ready", media = prepared:sub(#root + 1)}
		entry.filename = {entry.launch.media}
	else
		entry.launch.status = ready and reason or prepared
		if key == "mame" or key == "sega_megadrive" then
			-- A readable archive can still lack a usable ROM.
			if ready and status == "cached" then return prepare(p, key, prod, options, true) end
			return entry, false
		end
	end
	return entry, true
end

local function stored(p, key, entry)
	if key == "mame" then return arcade.stored(p.roms .. key, entry) end
	local file = type(entry.filename) == "table" and entry.filename[1]
	local path = paths.media_path(p.roms .. key, file)
	return path and hg.IsFile(path)
end

function M.update(p, options)
	local keys, limit = options.keys or M.keys, options.limit or M.limit
	local ranking = options.ranking or "rank"
	assert(math.type(limit) == "integer" and limit > 0, "expected a positive --limit")
	for _, key in ipairs(keys) do
		assert(media.platforms[key], "unknown Pouet platform " .. key)
	end
	local index, info
	if options.dump then
		index = collect(options.dump, indexed_keys)
		info = {filename = options.dump:match("[^/\\]+$"), url = options.dump}
	else
		index, info = candidates(p, options)
	end
	if options.dump_only then
		notify(options, {phase = "Database up to date", title = info.filename})
		return
	end
	local manifest = read_manifest(p)
	update_years(manifest, index)
	manifest.generated_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
	manifest.source = {index_url = M.index, dump = info}
	local total, lists = 0, {}
	for _, key in ipairs(keys) do
		lists[key] = ranked(key, index[key], ranking)
		total = total + ((key == "mame" or key == "sega_megadrive") and math.min(limit, #lists[key]) or limit)
	end
	local state = {phase = "Downloading", total = total, done = 0, failed = 0, cached = 0, ready = 0}
	local function save()
		native.write(p.manifest, native.encode(manifest))
	end
	for _, key in ipairs(keys) do
		local prior, by_id, entries, used = {}, {}, {}, {}
		for _, entry in ipairs(manifest.platforms[key] or {}) do
			if stored(p, key, entry) then
				prior[#prior + 1] = entry
				if entry.id then by_id[tostring(entry.id)] = entry end
			end
		end
		-- An interruption must leave every previously indexed file reachable.
		local function checkpoint()
			local merged = {table.unpack(entries)}
			for _, old in ipairs(prior) do
				if not used[tostring(old.id)] then merged[#merged + 1] = old end
			end
			manifest.platforms[key] = merged
			save()
		end
		state.platform = media.platforms[key].name
		for _, prod in ipairs(lists[key]) do
			if #entries == limit then break end
			local entry = by_id[prod.id]
			state.title = prod.name or ("Pouet #" .. prod.id)
			local available = true
			if entry then
				state.cached = state.cached + 1
				entry.voteup, entry.party_place, entry.rank = prod.voteup, prod.party_place, prod.rank
				if entry.download then entry.download.status = "cached" end
			else
				notify(options, state)
				entry, available = prepare(p, key, prod, options)
				if entry.download.status == "cached" then state.cached = state.cached + 1 end
			end
			if available and key == "mame" and not options.metadata then state.notice = arcade.refresh(p, entry) end
			if not by_id[prod.id] or key == "mame" then
				print(key, prod.id, entry.title, entry.download and entry.download.status, entry.launch.status)
			end
			if available then
				entries[#entries + 1], used[prod.id] = entry, true
				state.done = state.done + 1
				if entry.launchable then state.ready = state.ready + 1 end
				if not by_id[prod.id] and not options.metadata then checkpoint() end
			else
				state.failed = state.failed + 1
			end
		end
		checkpoint()
		notify(options, state)
	end
	state.phase = state.total > 0 and state.done == state.total and "Library updated" or "No more matching productions"
	notify(options, state)
	return manifest
end

return M
