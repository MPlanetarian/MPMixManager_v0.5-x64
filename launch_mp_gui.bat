@echo off
rem A double-clicked .bat opens a black console before the app. Hand off to
rem wscript, which has no console, so the only window is MP Gui.
if not defined MP_QUIET_LAUNCH if exist "%~dp0scripts\windows_quiet_launch.vbs" (
    wscript //nologo "%~dp0scripts\windows_quiet_launch.vbs" gui %*
    exit /b 0
)
setlocal
cd /d "%~dp0"
if exist "%~dp0scripts\launch_mp_gui.bat" (
    call "%~dp0scripts\launch_mp_gui.bat" %*
) else (
    echo Error: scripts\launch_mp_gui.bat not found.
    pause
    exit /b 1
)
exit /b %ERRORLEVEL%
