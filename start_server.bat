 @echo off
title Novaria Dedicated Server

rem Godot executable
set "GODOT=G:\Sandbox\sandbox\Novaria Sandbox MMO.console.exe"

rem Switch to the Novaria project directory
cd /d "%~dp0"

echo =====================================
echo       NOVARIA DEDICATED SERVER
echo =====================================
echo.

rem Start server
"%GODOT%" --headless -- --server --data="%~dp0server_data"

echo.
echo Server stopped.
pause