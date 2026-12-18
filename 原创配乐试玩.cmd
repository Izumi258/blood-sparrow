@echo off
cd /d "%~dp0"
set "engine=.tools\Godot_v4.5.1-stable_win64.exe"
if not exist "%engine%" set "engine=E:\AIgame\.tools\Godot_v4.5.1-stable_win64.exe"
if not exist "%engine%" set "engine=godot.exe"
start "" "%engine%" --path . -- --original-audio
