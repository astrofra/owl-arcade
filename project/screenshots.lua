local hg = require("harfang")
local native = require("owl_native")
local paths = require("paths")
local M = {}
M.__index = M

local signatures = {png = "\137PNG\r\n\26\n", gif = "GIF8", jpg = "\xff\xd8\xff", jpeg = "\xff\xd8\xff"}

local function valid_id(value)
	local id = tostring(value)
	if #id <= 8 and id:match("^[1-9]%d*$") then return id end
end

-- The dump still uses HTTP. Only accept this production's Pouët image.
function M.url(id, url)
	id = valid_id(id)
	if not id or type(url) ~= "string" then return end
	local base = ("content.pouet.net/files/screenshots/%05d/%08d."):format(tonumber(id) // 1000, tonumber(id))
	local path = url:match("^https?://(.+)$")
	for ext in pairs(signatures) do
		if path == base .. ext then return "https://" .. path end
	end
end

function M.cached(p, id)
	id = valid_id(id)
	if not id then return end
	for ext in pairs(signatures) do
		local file = p.screenshots .. id .. "." .. ext
		if hg.IsFile(file) then return file end
	end
end

function M.picture(file)
	local pic = hg.Picture()
	if hg.LoadPicture(pic, file) and pic:GetWidth() <= 2048 and pic:GetHeight() <= 2048 then return pic end
end

-- Run in a download worker only. A missing preview must never fail a media job.
function M.fetch(p, id, url, get)
	id = valid_id(id)
	if not id then return end
	get = get or native.get
	local pending = p.screenshots .. id .. ".pending"
	local ok, result = pcall(function()
		local cached = M.cached(p, id)
		if cached and M.picture(cached) then return cached end
		if cached then os.remove(cached) end
		if not url then
			-- A library copied without its original dump can still resolve the selected ID.
			local data = native.decode(get("https://api.pouet.net/v1/prod/?id=" .. id))
			url = data.prod and data.prod.screenshot
		end
		local source = M.url(id, url)
		if not source then return end
		local bytes = get(source)
		assert(#bytes <= 4 * 1024 * 1024, "oversized screenshot")
		local ext = source:match("%.(%a+)$")
		local signature = signatures[ext]
		assert(bytes:sub(1, #signature) == signature, "invalid screenshot format")
		local file = p.screenshots .. id .. "." .. ext
		native.write(pending, bytes)
		assert(M.picture(pending), "invalid screenshot")
		native.publish(pending, file)
		return file
	end)
	if ok then return result end
	os.remove(pending)
	print("Cannot cache Pouet screenshot", id, result)
end

function M.new(p, offline)
	return setmetatable({p = p, offline = offline, tried = {}, entry = false}, M)
end

function M:stop()
	if self.worker then
		native.cancel_worker(self.worker)
		self.worker, self.tried[self.pending] = nil, nil
	end
	self.entry = false
end

-- A late download can populate the cache, but only the current selection may
-- change the glass. Hold off on starting a job while the arrow keys repeat.
function M:update(entry, dt, node)
	if self.worker and native.poll(self.worker) then
		self.worker = nil
		if self.id == self.pending then self.entry = false end
	end
	if self.entry ~= entry or self.node ~= node then
		self.entry, self.delay, self.node = entry, 0.14, node
		self.id = entry and valid_id(entry.id)
		local file = M.cached(self.p, self.id)
		local pic = file and M.picture(file)
		if pic then self.id = nil end
		return true, pic
	end
	if self.offline or not self.id or self.worker or self.tried[self.id] then return end
	self.delay = self.delay - dt
	if self.delay > 0 then return end

	local p = self.p
	local lua = p.installed and p.root .. "/lua.exe" or paths.absolute(arg[-1])
	local args = {lua, p.project .. "/fetch_screenshot.lua", p.home, self.id, M.url(self.id, entry.screenshot)}
	self.tried[self.id] = true
	local ok, child = pcall(native.spawn, args, p.root, true)
	if ok then
		self.worker, self.pending = child, self.id
	else
		print("Cannot start screenshot download", child)
	end
end

return M
