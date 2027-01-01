@echo off
setlocal
cd /d "%~dp0"
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
cmake -S native -B build\native -A x64 -DHARFANG_ROOT="%HARFANG_ROOT%" %* || exit /b 1
cmake --build build\native --config Release --parallel
exit /b %errorlevel%
