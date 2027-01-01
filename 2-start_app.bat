@echo off
setlocal
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
set "RUNTIME=%HARFANG_ROOT%\install\lua_bullet\hg_lua"
if not exist "%RUNTIME%\lua.exe" (
    echo Missing HARFANG Lua runtime at "%RUNTIME%" 1>&2
    exit /b 1
)
if not exist "%~dp0build\native\Release\owl_native.dll" (
    echo Run 0-build_native.bat first. 1>&2
    exit /b 1
)
set "LUA_CPATH=%RUNTIME%\?.dll;%~dp0build\native\Release\?.dll"
"%RUNTIME%\lua.exe" "%~dp0project\main.lua" %*
exit /b %errorlevel%
