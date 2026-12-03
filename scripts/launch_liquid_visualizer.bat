@echo off
setlocal enabledelayedexpansion

:: ==============================================================================
:: MP Liquid Visualizer - Windows Launcher (Windows 10 & 11)
:: Launches the 1400x1400 borderless 3D audio-reactive raymarching visualizer.
:: ==============================================================================

cd /d "%~dp0\.."
set "BASE_DIR=%CD%"

:: Check for Python. windows_find_python.cmd skips the Microsoft Store alias.
set "PYTHON_BIN="
for /f "delims=" %%P in ('call "%~dp0windows_find_python.cmd"') do (
    if not defined PYTHON_BIN set "PYTHON_BIN=%%P"
)

if not defined PYTHON_BIN (
    echo [ERROR] Python was not found in PATH or standard installation folders.
    echo Please install Python 3.10+ from python.org or the Microsoft Store.
    call "%~dp0windows_launch_pause.bat" "Python was not found. Install Python 3.10+ from python.org."
    exit /b 1
)
:: pythonw keeps the launcher from allocating a visible console next to the
:: borderless visualizer window.
set "PYTHONW_BIN=%PYTHON_BIN%"
if /I "%PYTHON_BIN:~-10%"=="python.exe" (
    set "PYTHONW_TRY=!PYTHON_BIN:python.exe=pythonw.exe!"
    if exist "!PYTHONW_TRY!" set "PYTHONW_BIN=!PYTHONW_TRY!"
)

set "TARGET_PY=%BASE_DIR%\MP_Liquid_Visualizer.py"
if not exist "%TARGET_PY%" set "TARGET_PY=%BASE_DIR%\scripts\mp_liquid_visualizer_vulkan.py"

if not exist "%TARGET_PY%" (
    echo [ERROR] MP Liquid Visualizer script could not be found in "%BASE_DIR%".
    call "%~dp0windows_launch_pause.bat" "MP Liquid Visualizer could not find its script."
    exit /b 1
)

set "MP_LIQUID_VISUALIZER=1"
set "PYTHONIOENCODING=utf-8"
:: A shortcut the user clicked is a standalone window, not the companion the
:: player owns. Without this the renderer honours a stale "active": true in
:: liquid_player_visualizer.json and opens unfocused, bonded "behind" a player
:: that is not running. Same flag the player uses for its free windows.
set "MP_VISUALIZER_DETACHED=1"

start "" "%PYTHONW_BIN%" "%TARGET_PY%" %*
exit /b 0
