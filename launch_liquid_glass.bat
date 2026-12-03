@echo off
rem A double-clicked .bat opens a black console before the app. Hand off to
rem wscript, which has no console, so the only window is MP Liquid Player.
if not defined MP_QUIET_LAUNCH if exist "%~dp0scripts\windows_quiet_launch.vbs" (
    wscript //nologo "%~dp0scripts\windows_quiet_launch.vbs" player %*
    exit /b 0
)
setlocal
cd /d "%~dp0"
if exist "%~dp0scripts\launch_liquid_glass.bat" (
    call "%~dp0scripts\launch_liquid_glass.bat" %*
) else (
    echo Error: scripts\launch_liquid_glass.bat not found.
    pause
    exit /b 1
)
exit /b %ERRORLEVEL%
