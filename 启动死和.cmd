@echo off
cd /d "%~dp0"
set "engine=.tools\Godot_v4.5.1-stable_win64.exe"
if exist "%engine%" (
    start "" "%engine%" --path .
    exit /b
)
where godot.exe >nul 2>&1
if not errorlevel 1 (
    start "" godot.exe --path .
    exit /b
)
echo Please open project.godot in Godot 4.5.1 and press F5.
pause
