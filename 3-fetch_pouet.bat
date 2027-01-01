@echo off
call "%~dp02-start_app.bat" --fetch %*
exit /b %errorlevel%
