#pragma once
#include <lua.hpp>
#include <filesystem>
#include <functional>
#include <iosfwd>
#include <stdexcept>
#include <string>

namespace fs = std::filesystem;

inline void check(bool ok, const std::string &message) {
	if (!ok)
		throw std::runtime_error(message);
}

inline void push(lua_State *L, const std::string &s) {
	lua_pushlstring(L, s.data(), s.size());
}

inline std::string string_arg(lua_State *L, int index) {
	check(lua_type(L, index) == LUA_TSTRING, "string expected");
	size_t size = 0;
	const char *data = lua_tolstring(L, index, &size);
	return {data, size};
}

int spawn(lua_State *);
int spawn_emulator(lua_State *);
int capture(lua_State *);
int poll(lua_State *);
int cancel_worker(lua_State *);
int close_process(lua_State *);
int get_url(lua_State *);
int join_url(lua_State *);
int write_file(lua_State *);
void write_atomic(const fs::path &path, const std::function<void(std::ostream &)> &write);
int publish_file(lua_State *);
int env(lua_State *);
