local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local media = require("media")
local arcade = require("arcade")
local pcfx = require("pcfx")
local download = require("download")
local screenshots = require("screenshots")
local catalog = require("catalog")
local M = {index = "https://data.pouet.net/json.php", limit = 50, keys = {"amstrad_cpc", "amiga"}}
local manifest_version, index_version = 4, 7

-- Use the carousel order for both the keyboard selector and batch jobs.
M.all, M.labels = {}, {both = "CPC + Amiga", all = "All machines"}
M.launchers = {}
local curated = {}
for _, machine in ipairs(catalog.machines()) do
	local key = machine.folder
	local spec = assert(media.platforms[key], "missing Pouet mapping for " .. key)
	M.all[#M.all + 1] = key
	M.labels[key] = machine.name
	M.launchers[key] = machine.launcher
	for id in pairs(spec.ids or {}) do curated[id] = key end
end
for _, key in ipairs({"amstrad_cpc", "amiga", "mame"}) do M.labels[key] = media.platforms[key].name end

local function expand(keys)
	local result, seen = {}, {}
	for _, target in ipairs(keys) do
		local group = target == "all" and M.all or target == "both" and M.keys or {target}
		for _, key in ipairs(group) do
			assert(media.platforms[key], "unknown Pouet platform " .. key)
			if not seen[key] then
				result[#result + 1], seen[key] = key, true
			end
		end
	end
	return result
end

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
	local best = media.placing(prod.party_place)
	for _, placing in pairs(prod.placings or {}) do
		local n = media.placing(placing.ranking)
		if n and (not best or n < best) then best = n end
	end
	return best or 0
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

-- Skip direct links to recordings, stills and documents.
local excluded = {avi = true, mpg = true, mp4 = true, wmv = true, gif = true,
	png = true, pdf = true, sid = true, mp3 = true, wav = true}

-- Visit the dump once for all platforms.
local function collect(file, keys, on_index)
	local selected, platforms = {}, {}
	for _, key in ipairs(keys) do
		selected[key] = {}
		local spec = media.platforms[key]
		if not spec.ids then platforms[spec.name] = key end
	end
	local function add(key, prod)
		local ext = media.ext(download.filename(prod.download) or "")
		if excluded[ext] then return end
		-- Only self-contained NES cartridges. Famicom Disk System needs a BIOS.
		if key == "nintendo_nes" and (ext == "fds" or ext == "nsf" or ext == "nsfe") then return end
		-- Super Game Boy releases need an adapter cartridge and its own firmware.
		if key == "nintendo_snes" and (ext == "gb" or ext == "gbc") then return end
		table.insert(selected[key], {
			id = tostring(prod.id), name = prod.name, year = release_year(prod), download = prod.download,
			released = media.year(prod.releaseDate) and tostring(prod.releaseDate),
			screenshot = screenshots.url(prod.id, prod.screenshot),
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
		-- A CD32 disc may also carry an Amiga OCS/ECS tag.
		local specific = curated[tostring(prod.id)]
		if specific then
			if selected[specific] then add(specific, prod) end
			return
		end
		for _, platform in pairs(prod.platforms or {}) do
			local key = platforms[platform.name]
			if key then add(key, prod) end
		end
	end)
	return selected
end

-- Keep all candidates available if the first four places do not fill the batch.
local function party_priority(prod)
	local place = prod.party_place
	return place >= 1 and place <= 4 and place or 5
end

local function ranked(key, entries, mode)
	if key == "mame" then mode = "rank" end
	assert(mode == "thumbs" or mode == "party" or mode == "rank", "Unknown Pouet ranking")
	local list, seen = {}, {}
	for _, item in ipairs(entries) do
		if not seen[item.id] then
			list[#list + 1], seen[item.id] = item, true
		end
	end
	table.sort(list, function(a, b)
		if mode == "party" then
			local ap, bp = party_priority(a), party_priority(b)
			if ap ~= bp then return ap < bp end
		end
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
	local selected = collect(file, expand(keys))
	for key, list in pairs(selected) do selected[key] = ranked(key, list, mode or "rank") end
	return selected
end

local function valid_index(index)
	if type(index) ~= "table" or index.version ~= index_version then return false end
	for _, key in ipairs(M.all) do
		if type(index[key]) ~= "table" then return false end
	end
	return true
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
		if ok and valid_index(index) then return index, info end
	end
	notify(options, {phase = "Indexing productions", title = info.filename})
	local index = collect(file, M.all, options.on_index)
	index.version = index_version
	local count = 0
	for _, key in ipairs(M.all) do count = count + #index[key] end
	assert(count > 0, "Empty Pouet database")
	if pending then
		native.write(dest, pending)
		os.remove(file)
	end
	native.write(cache, native.encode(index))
	native.write(p.dump, native.encode(info))
	return index, info
end

local function update_metadata(manifest, index)
	for key in pairs(media.platforms) do
		local entries = manifest.platforms[key]
		if entries and index[key] then
			local by_id = {}
			for _, prod in ipairs(index[key]) do by_id[prod.id] = prod end
			for _, entry in ipairs(entries) do
				local prod = by_id[tostring(entry.id)]
				if prod then
					entry.year = prod.year or entry.year
					entry.released = prod.released
					entry.voteup, entry.party_place, entry.rank = prod.voteup, prod.party_place, prod.rank
					entry.screenshot = prod.screenshot
				end
			end
		end
	end
	manifest.version = manifest_version
end

local function prepare_launch(root, key, file, entry)
	local destination = file:match("^(.+)/[^/]+$") .. "/media"
	local ok, prepared, reason, second = pcall(media.prepare, key, file, destination, entry.id)
	if ok and prepared then
		entry.launchable = true
		local files = type(prepared) == "table" and prepared or {prepared, second}
		entry.filename = {}
		for i, path in ipairs(files) do entry.filename[i] = path:sub(#root + 1) end
		entry.launch = {status = "ready", media = entry.filename[1]}
	else
		entry.launchable = false
		entry.launch = {status = ok and reason or prepared}
	end
	return ok
end

-- Older libraries stored some downloads as browse-only archives. Prepare them
-- offline, retaining the original archive even when it contains only tools.
local function upgrade_media(p, manifest)
	local changed = false
	for key in pairs(media.platforms) do
		local needs_slice = key == "sega_dreamcast" or key == "nec_pcfx"
		if media.requires_media(key) and (not needs_slice or native.slice) then
			local root = p.roms .. key .. "/"
			for _, entry in ipairs(manifest.platforms[key] or {}) do
				local archive = entry.download and entry.download.local_archive
				local file = paths.media_path(p.roms .. key, archive)
				-- Keep the upgrade pending if a checkout still has the old native module.
				local ext = file and media.ext(file)
				local needs_lhasa = (ext == "lha" or ext == "lzh") and not native.lha
				local repair = false
				if key == "nec_pcfx" and media.prepared(key, entry) then
					local cue = paths.media_path(p.roms .. key, entry.launch.media)
					local ok, valid = pcall(pcfx.valid, cue)
					repair = not ok or not valid
				elseif key == "commodore_64" and media.prepared(key, entry) then
					local files = type(entry.filename) == "table" and entry.filename or {}
					repair = #files == 0
					for _, name in ipairs(files) do
						local path = paths.media_path(p.roms .. key, name)
						if not path or not hg.IsFile(path) then repair = true break end
					end
				end
				if file and entry.launch and (entry.launch.status == media.no_emulator or repair)
					and not needs_lhasa and archive:match("^_pouet/%d+%-[%w%-]+/[^/]+$") and hg.IsFile(file) then
					prepare_launch(root, key, file, entry)
					changed = true
				elseif repair then
					entry.launchable = false
					entry.launch = {status = key == "nec_pcfx" and "Missing PC-FX tracks. Resume the download."
						or "Missing C64 media. Resume the download."}
					changed = true
				end
				if key == "nec_pcfx" and media.prepared(key, entry) then
					local prior = entry.launch.status
					pcfx.refresh(p, entry)
					if prior ~= entry.launch.status then changed = true end
				end
			end
		end
	end
	return changed
end

function M.load(p, on_index)
	local manifest = read_manifest(p)
	local changed = upgrade_media(p, manifest)
	-- Upgrade an existing library once from its local dump, including titles
	-- outside the current ranking and download limit.
	if (tonumber(manifest.version) or 1) < manifest_version and next(manifest.platforms) then
		local ok, err = pcall(function()
			local index = candidates(p, {local_only = true, on_index = on_index})
			if not index then return end
			update_metadata(manifest, index)
			changed = true
		end)
		if not ok then print("Cannot update Pouet metadata", err) end
	end
	if changed then
		local ok, err = pcall(function() native.write(p.manifest, native.encode(manifest)) end)
		if not ok then print("Cannot save upgraded Pouet library", err) end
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
		screenshot = prod.screenshot, released = prod.released,
		rank = tonumber(prod.rank) or 0, popularity = tonumber(prod.popularity) or 0,
		voteup = tonumber(prod.voteup) or 0, party_place = prod.party_place,
		platforms = prod.platforms, groups = prod.groups,
		download = {url = prod.download, local_archive = archive, status = "not downloaded"},
		launch = {status = "not prepared"}
	}
	if options.metadata then
		return entry, true
	end

	local ok, file, status = pcall(download.fetch, prod.download, folder, fallback, options.get, refresh,
		media.platforms[key].disc)
	if not ok or not file then
		entry.download.status = ok and status or file
		entry.launch.status = "download failed"
		return entry, false
	end
	archive = file:sub(#root + 1)
	entry.download.local_archive = archive
	entry.download.status = status
	entry.filename = {archive}
	local ok = prepare_launch(root, key, file, entry)
	if not entry.launchable and (key == "mame" or media.requires_media(key)) then
		-- A readable archive can still lack a usable ROM.
		if ok and status == "cached" then return prepare(p, key, prod, options, true) end
		return entry, false
	end
	return entry, true
end

local function stored(p, key, entry)
	if key == "mame" then return arcade.stored(p.roms .. key, entry) end
	if (key == "nec_pcfx" or key == "commodore_64") and not media.prepared(key, entry) then return false end
	local file = type(entry.filename) == "table" and entry.filename[1]
	local path = paths.media_path(p.roms .. key, file)
	return path and hg.IsFile(path)
end

function M.update(p, options)
	local keys, limit = expand(options.keys or M.keys), options.limit or M.limit
	local ranking = options.ranking or "rank"
	assert(math.type(limit) == "integer" and limit > 0, "expected a positive --limit")
	local index, info
	if options.dump then
		index = collect(options.dump, M.all)
		info = {filename = options.dump:match("[^/\\]+$"), url = options.dump}
	else
		index, info = candidates(p, options)
	end
	if options.dump_only then
		notify(options, {phase = "Database up to date", title = info.filename})
		return
	end
	local manifest = read_manifest(p)
	upgrade_media(p, manifest)
	update_metadata(manifest, index)
	manifest.generated_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
	manifest.source = {index_url = M.index, dump = info}
	local total, lists = 0, {}
	for _, key in ipairs(keys) do
		lists[key] = ranked(key, index[key], ranking)
		total = total + math.min(limit, #lists[key])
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
		state.platform = M.labels[key]
		state.title = nil
		for _, prod in ipairs(lists[key]) do
			if #entries == limit then break end
			local entry = by_id[prod.id]
			state.title = prod.name or ("Pouet #" .. prod.id)
			local available = true
			if entry then
				if media.requires_media(key) then available = media.prepared(key, entry) end
				if available then state.cached = state.cached + 1 end
				if entry.download then entry.download.status = "cached" end
			else
				notify(options, state)
				entry, available = prepare(p, key, prod, options)
				if entry.download.status == "cached" then state.cached = state.cached + 1 end
			end
			if available and key == "mame" and not options.metadata then state.notice = arcade.refresh(p, entry) end
			if available and key == "nec_pcfx" and not options.metadata then state.pcfx_notice = pcfx.refresh(p, entry) end
			if not by_id[prod.id] or key == "mame" then
				print(key, prod.id, entry.title, entry.download and entry.download.status, entry.launch.status)
			end
			if available then
				entries[#entries + 1], used[prod.id] = entry, true
				state.done = state.done + 1
				if entry.launchable then state.ready = state.ready + 1 end
				if not by_id[prod.id] and not options.metadata then checkpoint() end
				if prod.screenshot and not options.metadata and not options.offline then
					if not screenshots.cached(p, prod.id) then
						state.phase = "Downloading screenshot"
						notify(options, state)
						state.phase = "Downloading"
					end
					screenshots.fetch(p, prod.id, prod.screenshot, options.get)
				end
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
