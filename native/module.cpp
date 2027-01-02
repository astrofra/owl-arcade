#include "bridge.h"
#include <json.hpp>
#include <pugixml.hpp>
#include <lzma.h>
#include <zlib.h>
#include <minizip-ng/mz.h>
#include <minizip-ng/mz_strm.h>
#include <minizip-ng/mz_zip.h>
#include <minizip-ng/mz_zip_rw.h>
#include <array>
#include <fstream>
#include <memory>
#include <vector>
#include "third_party/lhasa/public/lhasa.h"
extern "C" {
#include "third_party/lhasa/crc16.h"
}

using Json = nlohmann::json;

static void to_lua(lua_State *L, const Json &value, int depth = 0) {
	check(depth < 64 && lua_checkstack(L, 4), "JSON nesting limit exceeded");
	if (value.is_array() || value.is_object()) {
		lua_newtable(L);
		if (value.is_object())
			luaL_setmetatable(L, "owl.object");
		for (auto it = value.begin(); it != value.end(); ++it) {
			to_lua(L, it.value(), depth + 1);
			if (value.is_object())
				lua_setfield(L, -2, it.key().c_str());
			else
				lua_rawseti(L, -2, it - value.begin() + 1);
		}
	} else if (value.is_string())
		push(L, value.get_ref<const std::string &>());
	else if (value.is_boolean())
		lua_pushboolean(L, value.get<bool>());
	else if (value.is_number_integer())
		lua_pushinteger(L, value.get<lua_Integer>());
	else if (value.is_number())
		lua_pushnumber(L, value.get<double>());
	else
		lua_pushnil(L);
}

static Json from_lua(lua_State *L, int index, int depth = 0) {
	check(depth < 64 && lua_checkstack(L, 4), "Lua table nesting limit exceeded");
	index = lua_absindex(L, index);
	switch (lua_type(L, index)) {
		case LUA_TNIL: return nullptr;
		case LUA_TBOOLEAN: return lua_toboolean(L, index) != 0;
		case LUA_TSTRING: return string_arg(L, index);
		case LUA_TNUMBER:
			if (lua_isinteger(L, index))
				return lua_tointeger(L, index);
			return lua_tonumber(L, index);
		case LUA_TTABLE: {
			Json result = Json::object();
			size_t size = lua_rawlen(L, index);
			if (size) {
				result = Json::array();
				for (size_t n = 1; n <= size; ++n) {
					lua_rawgeti(L, index, n);
					result.push_back(from_lua(L, -1, depth + 1));
					lua_pop(L, 1);
				}
			} else {
				lua_pushnil(L);
				while (lua_next(L, index)) {
					result[string_arg(L, -2)] = from_lua(L, -1, depth + 1);
					lua_pop(L, 1);
				}
				if (result.empty() && !lua_getmetatable(L, index))
					return Json::array();
				if (result.empty())
					lua_pop(L, 1);
			}
			return result;
		}
		default: throw std::runtime_error("unsupported JSON value");
	}
}

static int decode(lua_State *L) {
	to_lua(L, Json::parse(string_arg(L, 1)));
	return 1;
}

static int encode(lua_State *L) {
	push(L, from_lua(L, 1).dump(2));
	return 1;
}

static std::string read(const fs::path &path) {
	std::ifstream in(path, std::ios::binary | std::ios::ate);
	check(bool(in), "cannot open " + path.u8string());
	auto size = in.tellg();
	check(size >= 0 && size <= 512 * 1024 * 1024, "invalid file size");
	std::string data(static_cast<size_t>(size), '\0');
	in.seekg(0);
	check(bool(in.read(data.data(), size)), "read failed");
	return data;
}

static int read_file(lua_State *L) {
	push(L, read(fs::u8path(string_arg(L, 1))));
	return 1;
}

// Probe large images without loading them into Lua. Negative offsets count from EOF.
static int slice(lua_State *L) {
	auto offset = luaL_checkinteger(L, 2);
	auto count = luaL_checkinteger(L, 3);
	check(count >= 0 && count <= 1024 * 1024, "invalid probe size");
	std::ifstream in(fs::u8path(string_arg(L, 1)), std::ios::binary | std::ios::ate);
	std::streamoff size = in.tellg();
	check(size >= 0, "cannot open media");
	if (offset < 0) offset += size;
	if (offset < 0 || offset > size || count > size - offset) {
		lua_pushnil(L);
	} else {
		std::string bytes(static_cast<size_t>(count), '\0');
		check(bool(in.seekg(offset).read(bytes.data(), count)), "media read failed");
		push(L, bytes);
	}
	lua_pushinteger(L, size);
	return 2;
}

static int checksum(lua_State *L) {
	size_t size;
	auto bytes = luaL_checklstring(L, 1, &size);
	lua_pushinteger(L, crc32_z(0, reinterpret_cast<const Bytef *>(bytes), size));
	return 1;
}

static std::string decompress(std::string input, bool xz) {
	constexpr size_t block = 256 * 1024;
	std::string result;
	lzma_stream x = LZMA_STREAM_INIT;
	z_stream z{};
	auto bytes = reinterpret_cast<uint8_t *>(input.data());
	if (xz) {
		check(lzma_stream_decoder(&x, 128 * 1024 * 1024, 0) == LZMA_OK, "XZ initialization failed");
		x.next_in = bytes;
		x.avail_in = input.size();
	} else {
		check(inflateInit2(&z, MAX_WBITS + 16) == Z_OK, "gzip initialization failed");
		z.next_in = bytes;
		z.avail_in = static_cast<uInt>(input.size());
	}
	struct Decoder {
		lzma_stream *x;
		z_stream *z;
		~Decoder() { if (x) lzma_end(x); else inflateEnd(z); }
	} decoder{xz ? &x : nullptr, &z};

	for (;;) {
		size_t pos = result.size();
		check(pos < 512 * 1024 * 1024, "dump exceeds 512 MiB");
		result.resize(pos + block);
		auto out = reinterpret_cast<uint8_t *>(result.data() + pos);
		if (xz) {
			x.next_out = out;
			x.avail_out = block;
			auto status = lzma_code(&x, LZMA_FINISH);
			result.resize(result.size() - x.avail_out);
			if (status == LZMA_STREAM_END)
				break;
			check(status == LZMA_OK, "invalid XZ stream");
		} else {
			z.next_out = out;
			z.avail_out = block;
			int status = inflate(&z, Z_NO_FLUSH);
			result.resize(result.size() - z.avail_out);
			if (status == Z_STREAM_END)
				break;
			check(status == Z_OK, "invalid gzip stream");
		}
	}
	return result;
}

// Discard each production after Lua has inspected it, keeping the DOM small.
static int visit_dump(lua_State *L) {
	auto path = fs::u8path(string_arg(L, 1));
	check(lua_isfunction(L, 2), "expected a production callback");
	auto text = read(path);
	if (path.extension() == ".gz" || path.extension() == ".xz")
		text = decompress(std::move(text), path.extension() == ".xz");
	bool prods = false, found = false;
	auto filter = [&](int depth, Json::parse_event_t event, Json &value) {
		using Event = Json::parse_event_t;
		if (depth == 1 && event == Event::key)
			prods = value == "prods";
		if (prods && depth == 1 && event == Event::array_start)
			found = true;
		if (prods && depth == 2 && event == Event::object_end) {
			lua_pushvalue(L, 2);
			to_lua(L, value);
			if (lua_pcall(L, 1, 0, 0) != LUA_OK)
				throw std::runtime_error(string_arg(L, -1));
			return false;
		}
		return true;
	};
	auto root = Json::parse(text, filter);
	check(found, "missing prods array");
	return 0;
}

static int mame_titles(lua_State *L) {
	pugi::xml_document doc;
	auto status = doc.load_file(fs::u8path(string_arg(L, 1)).c_str());
	check(status, status.description());
	lua_newtable(L); // titles
	lua_newtable(L); // years
	for (auto game : doc.document_element().children()) {
		auto tag = std::string_view(game.name());
		if (tag != "game" && tag != "machine")
			continue;
		auto id = game.attribute("name").value();
		auto title = game.child_value("description");
		lua_pushstring(L, *title ? title : id);
		lua_setfield(L, -3, id);
		auto year = game.child_value("year");
		if (*year) {
			lua_pushstring(L, year);
			lua_setfield(L, -2, id);
		}
	}
	return 2;
}

// Stream a single disc to a caller-selected file. Check both the size and CRC
// before publishing. Keep the smaller limit for members returned to Lua.
static void stream_member(void *handle, int64_t size, const fs::path &path) {
	check(size <= 1536LL * 1024 * 1024, "oversized zip media");
	check(mz_zip_reader_entry_open(handle) == MZ_OK, "cannot open zip media");
	write_atomic(path, [&](std::ostream &out) {
		std::array<char, 65536> buffer;
		int64_t left = size;
		for (;;) {
			auto count = mz_zip_reader_entry_read(handle, buffer.data(), static_cast<int32_t>(buffer.size()));
			check(count >= 0 && count <= left, "invalid zip media size");
			if (count == 0) break;
			out.write(buffer.data(), count);
			left -= count;
		}
		check(mz_zip_reader_entry_close(handle) == MZ_OK && left == 0, "corrupt zip media");
	});
}

// Return names, bytes by name or CRC32, or stream to an explicit destination.
static int zip(lua_State *L) {
	const bool extract = !lua_isnoneornil(L, 2);
	const bool stream = !lua_isnoneornil(L, 3);
	const bool by_crc = lua_isinteger(L, 2);
	const auto crc = by_crc ? lua_tointeger(L, 2) : 0;
	std::string target = extract && !by_crc ? string_arg(L, 2) : "";
	struct Reader {
		void *archive = mz_zip_reader_create();
		~Reader() { mz_zip_reader_delete(&archive); }
	} reader;
	auto handle = reader.archive;
	check(handle && mz_zip_reader_open_file(handle, string_arg(L, 1).c_str()) == MZ_OK, "invalid zip archive");
	int n = 0;
	lua_newtable(L);
	int status = mz_zip_reader_goto_first_entry(handle);
	for (; status == MZ_OK; status = mz_zip_reader_goto_next_entry(handle)) {
		mz_zip_file *info = nullptr;
		check(mz_zip_reader_entry_get_info(handle, &info) == MZ_OK, "invalid zip directory");
		if (mz_zip_reader_entry_is_dir(handle) == MZ_OK)
			continue;
		std::string name(info->filename, info->filename_size);
		if (!extract) {
			push(L, name);
			lua_rawseti(L, -2, ++n);
		} else if (by_crc ? info->crc == crc : target == name) {
			check((!info->linkname || !*info->linkname) && info->uncompressed_size > 0, "invalid zip media");
			if (stream) {
				stream_member(handle, info->uncompressed_size, fs::u8path(string_arg(L, 3)));
				return 0;
			}
			check(info->uncompressed_size <= 64 * 1024 * 1024, "invalid zip media");
			std::string bytes(static_cast<size_t>(info->uncompressed_size), '\0');
			check(mz_zip_reader_entry_save_buffer(handle, bytes.data(), static_cast<int32_t>(bytes.size())) == MZ_OK,
				"cannot extract " + name);
			push(L, bytes);
			return 1;
		}
	}
	check(status == MZ_END_OF_LIST && !extract, "invalid zip directory or missing member");
	return 1;
}

// LHA/LZH, including -lh1- which Windows tar cannot decode. As with ZIP,
// return member names or bytes and never extract to an archive-supplied path.
static int lha(lua_State *L) {
	const bool extract = !lua_isnoneornil(L, 2);
	const std::string target = extract ? string_arg(L, 2) : "";
	auto path = fs::u8path(string_arg(L, 1));
	std::unique_ptr<FILE, decltype(&fclose)> file(_wfopen(path.c_str(), L"rb"), fclose);
	check(bool(file), "cannot open LHA archive");
	std::unique_ptr<LHAInputStream, decltype(&lha_input_stream_free)> stream(
		lha_input_stream_from_FILE(file.get()), lha_input_stream_free);
	check(bool(stream), "cannot read LHA archive");
	std::unique_ptr<LHAReader, decltype(&lha_reader_free)> reader(lha_reader_new(stream.get()), lha_reader_free);
	check(bool(reader), "cannot create LHA reader");
	lua_newtable(L);
	int count = 0;
	while (auto *header = lha_reader_next_file(reader.get())) {
		if (!header->filename || header->symlink_target) continue;
		auto name = std::string(header->path ? header->path : "") + header->filename;
		if (!extract) {
			check(count < 65536, "too many LHA members");
			push(L, name);
			lua_rawseti(L, -2, ++count);
		} else if (name == target) {
			check(header->length > 0 && header->length <= 32 * 1024 * 1024, "invalid LHA media size");
			std::string data(static_cast<size_t>(header->length), '\0');
			size_t pos = 0;
			while (pos < data.size()) {
				size_t n = lha_reader_read(reader.get(), data.data() + pos, data.size() - pos);
				check(n > 0, "incomplete LHA media");
				pos += n;
			}
			uint16_t crc = 0;
			lha_crc16_buf(&crc, reinterpret_cast<uint8_t *>(data.data()), data.size());
			check(crc == header->crc, "invalid LHA media checksum");
			push(L, data);
			return 1;
		}
	}
	check(!extract && count > 0, "invalid LHA archive or missing member");
	return 1;
}

template <int (*fn)(lua_State *)> static int guarded(lua_State *L) {
	try {
		return fn(L);
	} catch (const std::exception &error) {
		lua_pushstring(L, error.what());
	}
	return lua_error(L);
}

extern "C" __declspec(dllexport) int luaopen_owl_native(lua_State *L) {
	luaL_checkversion(L);
	luaL_newmetatable(L, "owl.object");
	lua_pop(L, 1);
	luaL_newmetatable(L, "owl.process");
	lua_pushcfunction(L, close_process);
	lua_setfield(L, -2, "__gc");
	lua_pop(L, 1);
	const luaL_Reg api[] = {
		{"decode", guarded<decode>}, {"encode", guarded<encode>}, {"visit_dump", guarded<visit_dump>},
		{"mame_titles", guarded<mame_titles>}, {"zip", guarded<zip>}, {"lha", guarded<lha>}, {"crc32", checksum},
		{"read", guarded<read_file>}, {"slice", guarded<slice>}, {"publish", guarded<publish_file>},
		{"write", guarded<write_file>}, {"get", guarded<get_url>}, {"join_url", guarded<join_url>},
		{"spawn", guarded<spawn>}, {"poll", guarded<poll>}, {"capture", guarded<capture>}, {"env", guarded<env>},
		{"cancel_worker", guarded<cancel_worker>}, {"spawn_emulator", guarded<spawn_emulator>},
		{nullptr, nullptr}
	};
	luaL_newlib(L, api);
	return 1;
}
