@echo off
setlocal
cd /d "%~dp0.."
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
set "RUNTIME=%HARFANG_ROOT%\install\lua_bullet\hg_lua"
set "LUA_CPATH=%RUNTIME%\?.dll;%CD%\build\native\Release\?.dll"
"%RUNTIME%\lua.exe" tests\run.lua
exit /b %errorlevel%
