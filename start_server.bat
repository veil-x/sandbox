@echo off
rem Put the full path of your Godot 4.8 program between the quotes.
rem Use the file ending in _console.exe so you can read the server's messages.
set GODOT="C:\Godot\Godot_v4.8-stable_win64_console.exe"

%GODOT% --headless --path "%~dp0." -- --server --data="%~dp0server_data"
pause
