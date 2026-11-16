@echo off
rem Starts a DragonLife dedicated server: no window, no player of its own.
rem   server.bat [--port=24555] [--seed=1] [--save=<name>] [--start=<stage>]
rem Type quit and Enter to save and stop (help lists the other commands).
rem Saves go to %APPDATA%\Godot\app_userdata\DragonLife\saves\<name> (default seed<n>).
rem Players join with Join game in the start menu.
cd /d "%~dp0"
DragonLife.console.exe --headless -- --server %*
pause
