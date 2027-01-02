#include "bridge.h"
#include <windows.h>
#include <winhttp.h>
#include <shlwapi.h>
#include <array>
#include <fstream>
#include <memory>

using Handle = std::unique_ptr<void, decltype(&CloseHandle)>;
using Http = std::unique_ptr<void, decltype(&WinHttpCloseHandle)>;

static void win_check(bool ok, const char *context) {
	if (!ok)
		throw std::system_error(GetLastError(), std::system_category(), context);
}

static std::wstring wide(const std::string &value) {
	check(value.find('\0') == std::string::npos, "embedded NUL");
	return fs::u8path(value).wstring();
}

static std::string utf8(const std::wstring &value) {
	return fs::path(value).u8string();
}

int env(lua_State *L) {
	auto value = _wgetenv(wide(string_arg(L, 1)).c_str());
	if (!value)
		return 0;
	push(L, utf8(value));
	return 1;
}

// Quote one argument according to the Microsoft C runtime argv rules.
static std::wstring quote(const std::wstring &arg) {
	// AppleWin parses WinMain's raw command line and rejects quoted switches.
	if (!arg.empty() && arg.find_first_of(L" \t\r\n\"") == std::wstring::npos)
		return arg;
	std::wstring result = L"\"";
	size_t slashes = 0;
	for (wchar_t c : arg) {
		if (c == L'\\') {
			++slashes;
			continue;
		}
		result.append(c == L'"' ? 2 * slashes + 1 : slashes, L'\\');
		result += c;
		slashes = 0;
	}
	return result.append(2 * slashes, L'\\') + L'"';
}

static Handle start(lua_State *L, HANDLE output, bool background = false, bool binary = false) {
	check(lua_istable(L, 1) && lua_rawlen(L, 1), "expected a command array");
	std::wstring exe, command;
	for (size_t i = 1; i <= lua_rawlen(L, 1); ++i) {
		lua_rawgeti(L, 1, i);
		auto arg = wide(string_arg(L, -1));
		lua_pop(L, 1);
		if (i == 1)
			exe = fs::path(arg).make_preferred().wstring();
		else
			command += L' ';
		command += quote(i == 1 ? exe : arg);
	}
	const auto cwd = fs::path(wide(string_arg(L, 2))).make_preferred();
	check(fs::path(exe).is_absolute() && cwd.is_absolute(), "absolute executable and working directory required");
	STARTUPINFOW info{};
	info.cb = sizeof(info);
	if (output) {
		info.dwFlags = STARTF_USESTDHANDLES;
		info.hStdOutput = output;
		// Diagnostic text must never become part of a cartridge image.
		info.hStdError = binary ? nullptr : output;
	}
	PROCESS_INFORMATION process{};
	win_check(CreateProcessW(exe.c_str(), command.data(), nullptr, nullptr, output != nullptr,
		(output || background) ? CREATE_NO_WINDOW : 0,
		nullptr, cwd.c_str(), &info, &process), "CreateProcess");
	CloseHandle(process.hThread);
	return Handle(process.hProcess, CloseHandle);
}

struct Process {
	HANDLE handle;
	HANDLE job;
	DWORD emulator_pid;
	ULONGLONG close_deadline;
	bool escape_armed;
};

enum class Launch { normal, worker, emulator };

static int spawn_process(lua_State *L, Launch mode) {
	const bool worker = mode == Launch::worker;
	auto process = static_cast<Process *>(lua_newuserdatauv(L, sizeof(Process), 0));
	*process = {};
	luaL_setmetatable(L, "owl.process");
	// Tie only background downloads to the front end's lifetime.
	if (worker) {
		process->job = CreateJobObjectW(nullptr, nullptr);
		win_check(process->job != nullptr, "CreateJobObject");
		JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
		limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
		win_check(SetInformationJobObject(process->job, JobObjectExtendedLimitInformation, &limits, sizeof(limits)), "SetInformationJobObject");
	}
	process->handle = start(L, nullptr, mode != Launch::normal).release();
	if (mode == Launch::emulator)
		process->emulator_pid = GetProcessId(process->handle);
	if (worker && !AssignProcessToJobObject(process->job, process->handle)) {
		TerminateProcess(process->handle, 1);
		throw std::runtime_error("could not attach background worker");
	}
	return 1;
}

int spawn(lua_State *L) {
	return spawn_process(L, lua_toboolean(L, 3) ? Launch::worker : Launch::normal);
}

int spawn_emulator(lua_State *L) {
	return spawn_process(L, Launch::emulator);
}

int close_process(lua_State *L) {
	auto process = static_cast<Process *>(luaL_checkudata(L, 1, "owl.process"));
	if (process->job)
		CloseHandle(process->job);
	if (process->handle)
		CloseHandle(process->handle);
	*process = {};
	return 0;
}

static bool owns_window(DWORD pid, HWND window) {
	DWORD owner = 0;
	return window && GetWindowThreadProcessId(window, &owner) && owner == pid;
}

static void check_emulator_exit(Process &process) {
	if (process.close_deadline) {
		if (GetTickCount64() >= process.close_deadline) {
			// TerminateProcess is asynchronous. A process already exiting can
			// return ERROR_ACCESS_DENIED before its handle becomes signalled.
			process.close_deadline = MAXULONGLONG;
			if (!TerminateProcess(process.handle, ERROR_CANCELLED) && GetLastError() != ERROR_ACCESS_DENIED)
				win_check(false, "stop emulator");
		}
		return;
	}
	// No global hook or hotkey. Leave Escape alone after Alt+Tab.
	HWND window = GetForegroundWindow();
	if (!owns_window(process.emulator_pid, window)) {
		process.escape_armed = false;
		return;
	}
	// A held Escape may have just dismissed a different foreground window.
	if (!(GetAsyncKeyState(VK_ESCAPE) & 0x8000)) {
		process.escape_armed = true;
		return;
	}
	if (!process.escape_armed)
		return;
	HWND root = GetAncestor(window, GA_ROOTOWNER);
	if (owns_window(process.emulator_pid, root))
		window = root;
	PostMessageW(window, WM_CLOSE, 0, 0);
	process.close_deadline = GetTickCount64() + 1500;
}

int poll(lua_State *L) {
	auto process = static_cast<Process *>(luaL_checkudata(L, 1, "owl.process"));
	auto handle = process->handle;
	if (WaitForSingleObject(handle, 0) == WAIT_TIMEOUT) {
		if (process->emulator_pid)
			check_emulator_exit(*process);
		return 0;
	}
	DWORD code;
	win_check(GetExitCodeProcess(handle, &code), "GetExitCodeProcess");
	const bool emulator = process->emulator_pid != 0, stopped = process->close_deadline != 0;
	close_process(L);
	lua_pushinteger(L, code);
	if (emulator) {
		lua_pushboolean(L, stopped);
		return 2;
	}
	return 1;
}

// Interrupt even a blocked DNS lookup or read. Only a managed download job can be cancelled.
int cancel_worker(lua_State *L) {
	auto process = static_cast<Process *>(luaL_checkudata(L, 1, "owl.process"));
	check(process->job && process->handle, "expected a running worker");
	win_check(TerminateJobObject(process->job, ERROR_CANCELLED), "cancel worker");
	return 0; // poll() reaps the process before the library is reopened.
}

// Bounded capture for disk listings and individual archive members.
int capture(lua_State *L) {
	const bool binary = lua_toboolean(L, 3) != 0;
	const size_t max_size = (binary ? 32 : 1) * 1024 * 1024;
	SECURITY_ATTRIBUTES sa{sizeof(sa), nullptr, TRUE};
	HANDLE r, w;
	win_check(CreatePipe(&r, &w, &sa, binary ? 256 * 1024 : 0), "CreatePipe");
	Handle reader(r, CloseHandle), writer(w, CloseHandle);
	win_check(SetHandleInformation(r, HANDLE_FLAG_INHERIT, 0), "SetHandleInformation");
	auto process = start(L, w, false, binary);
	writer.reset();
	std::string output;
	auto deadline = GetTickCount64() + (binary ? 15000 : 4000);
	for (;;) {
		DWORD count = 0;
		if (GetTickCount64() > deadline || output.size() > max_size) {
			TerminateProcess(process.get(), 1);
			throw std::runtime_error("catalog tool exceeded its limit");
		}
		if (PeekNamedPipe(r, nullptr, 0, nullptr, &count, nullptr) && count) {
			char buf[65536];
			win_check(ReadFile(r, buf, sizeof(buf), &count, nullptr), "catalog read");
			output.append(buf, count);
		} else if (WaitForSingleObject(process.get(), 10) == WAIT_OBJECT_0) {
			if (!PeekNamedPipe(r, nullptr, 0, nullptr, &count, nullptr) || !count)
				break;
		}
	}
	DWORD code;
	win_check(GetExitCodeProcess(process.get(), &code), "catalog exit");
	check(code == 0, "catalog tool failed");
	push(L, output);
	return 1;
}

int join_url(lua_State *L) {
	std::array<wchar_t, 8192> url{};
	DWORD size = DWORD(url.size());
	check(SUCCEEDED(UrlCombineW(wide(string_arg(L, 1)).c_str(), wide(string_arg(L, 2)).c_str(),
		url.data(), &size, 0)), "invalid URL");
	push(L, utf8(url.data()));
	return 1;
}

static std::string header(HINTERNET request, DWORD key) {
	wchar_t buf[4096]{};
	DWORD bytes = sizeof(buf);
	if (!WinHttpQueryHeaders(request, key, nullptr, buf, &bytes, nullptr))
		return {};
	return utf8(buf);
}

int get_url(lua_State *L) {
	auto url = wide(string_arg(L, 1));
	URL_COMPONENTS u{};
	u.dwStructSize = sizeof(u);
	u.dwHostNameLength = u.dwUrlPathLength = u.dwExtraInfoLength = DWORD(-1);
	win_check(WinHttpCrackUrl(url.c_str(), 0, 0, &u), "invalid URL");
	check(u.nScheme == INTERNET_SCHEME_HTTP || u.nScheme == INTERNET_SCHEME_HTTPS, "HTTP(S) required");
	const auto host = std::wstring(u.lpszHostName, u.dwHostNameLength);
	std::wstring path(u.lpszUrlPath, u.dwUrlPathLength);
	if (u.dwExtraInfoLength)
		path.append(u.lpszExtraInfo, u.dwExtraInfoLength);
	Http session(WinHttpOpen(L"OwlArcade/" OWL_VERSION, WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, nullptr, nullptr, 0), WinHttpCloseHandle);
	win_check(session != nullptr, "WinHttpOpen");
	WinHttpSetTimeouts(session.get(), 10000, 10000, 15000, 30000);
	Http conn(WinHttpConnect(session.get(), host.c_str(), u.nPort, 0), WinHttpCloseHandle);
	win_check(conn != nullptr, "WinHttpConnect");
	Http req(WinHttpOpenRequest(conn.get(), L"GET", path.c_str(), nullptr, nullptr, nullptr,
		u.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0), WinHttpCloseHandle);
	win_check(req != nullptr, "WinHttpOpenRequest");
	win_check(WinHttpSendRequest(req.get(), nullptr, 0, nullptr, 0, 0, 0) && WinHttpReceiveResponse(req.get(), nullptr), "HTTP request");
	auto status = header(req.get(), WINHTTP_QUERY_STATUS_CODE);
	check(status == "200", "HTTP " + status);
	auto type = header(req.get(), WINHTTP_QUERY_CONTENT_TYPE);
	auto disposition = header(req.get(), WINHTTP_QUERY_CONTENT_DISPOSITION);
	wchar_t final_url[8192]{};
	DWORD bytes = sizeof(final_url);
	win_check(WinHttpQueryOption(req.get(), WINHTTP_OPTION_URL, final_url, &bytes), "redirect URL");
	// Keep landing pages in Lua. Spool larger media responses to a private file
	// so disc images never need a second, in-memory copy.
	constexpr size_t page_limit = 512 * 1024;
	const bool media = !lua_isnoneornil(L, 2);
	const bool disc = media && lua_toboolean(L, 3);
	const size_t max_size = type.find("text/html") != std::string::npos ? page_limit :
		(disc ? 1024 : 128) * 1024 * 1024;
	auto length = header(req.get(), WINHTTP_QUERY_CONTENT_LENGTH);
	auto expected = length.empty() ? 0 : std::stoull(length);
	check(expected <= max_size, "HTTP response too large");
	std::string body;
	fs::path staging;
	size_t total = 0;
	char buf[32768];
	try {
		std::ofstream out;
		for (;;) {
			win_check(WinHttpReadData(req.get(), buf, sizeof(buf), &bytes), "HTTP read");
			if (!bytes) break;
			total += bytes;
			check(total <= max_size, "HTTP response too large");
			if (media && !out.is_open() && total > page_limit) {
				staging = fs::u8path(string_arg(L, 2));
				fs::create_directories(staging.parent_path());
				out.exceptions(std::ios::failbit | std::ios::badbit);
				out.open(staging, std::ios::binary | std::ios::trunc);
				out.write(body.data(), body.size());
				body.resize(32); // Signature for Lua's response checks.
			}
			if (out.is_open()) out.write(buf, bytes);
			else body.append(buf, bytes);
		}
		check(total > 0, "empty HTTP response");
		check(length.empty() || total == expected, "incomplete HTTP response");
		if (out.is_open()) out.close();
	} catch (...) {
		if (!staging.empty()) DeleteFileW(staging.c_str());
		throw;
	}
	push(L, body);
	push(L, type);
	push(L, disposition);
	push(L, utf8(final_url));
	if (!media) return 4;
	lua_pushboolean(L, !staging.empty());
	return 5;
}

// Windows readers can briefly lock the manifest or progress file during a batch.
static void replace_file(const std::wstring &tmp, const std::wstring &path) {
	for (int attempt = 0; ; ++attempt) {
		if (MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING)) return;
		auto error = GetLastError();
		if (attempt == 5 || (error != ERROR_SHARING_VIOLATION && error != ERROR_ACCESS_DENIED))
			throw std::system_error(error, std::system_category(), "replace file");
		Sleep(10 << attempt);
	}
}

int publish_file(lua_State *L) {
	replace_file(wide(string_arg(L, 1)), wide(string_arg(L, 2)));
	return 0;
}

void write_atomic(const fs::path &path, const std::function<void(std::ostream &)> &write) {
	fs::create_directories(path.parent_path());
	auto tmp = path.wstring() + L"." + std::to_wstring(GetCurrentProcessId()) + L".part";
	try {
		std::ofstream out(tmp, std::ios::binary);
		out.exceptions(std::ios::failbit | std::ios::badbit);
		write(out);
		out.close();
		replace_file(tmp, path.native());
	} catch (...) {
		DeleteFileW(tmp.c_str());
		throw;
	}
}

int write_file(lua_State *L) {
	size_t len;
	auto data = lua_tolstring(L, 2, &len);
	check(data != nullptr, "bytes expected");
	write_atomic(fs::path(wide(string_arg(L, 1))), [&](std::ostream &out) { out.write(data, len); });
	return 0;
}
