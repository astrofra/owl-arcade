@echo off
setlocal
cd /d "%~dp0"
if not defined HARFANG_ROOT set "HARFANG_ROOT=C:\works\dev\harfang"
set "ASSETC=%HARFANG_ROOT%\install\assetc\assetc.exe"
if not exist "%ASSETC%" (
    echo Missing HARFANG 4.0.0 asset compiler at "%ASSETC%" 1>&2
    exit /b 1
)
"%ASSETC%" -j 8 project\resources project\assets_compiled
exit /b %errorlevel%
