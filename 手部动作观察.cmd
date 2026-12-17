@echo off
cd /d "%~dp0"
set "engine=.tools\Godot_v4.5.1-stable_win64.exe"
if exist "%engine%" (
    start "" "%engine%" --path . res://demo/hand_lab.tscn
    exit /b
)
where godot.exe >nul 2>&1
if not errorlevel 1 (
    start "" godot.exe --path . res://demo/hand_lab.tscn
    exit /b
)
echo Please open project.godot in Godot 4.5.1 and press F5.
pause
