@echo off
rem Shown when a hidden launcher cannot start. A plain pause would wait
rem forever in a console the user cannot see.
set "MP_LAUNCH_ERROR=%~1"
if not defined MP_LAUNCH_ERROR set "MP_LAUNCH_ERROR=MP could not start."
if defined MP_QUIET_LAUNCH (
    powershell.exe -NoProfile -WindowStyle Hidden -Command "Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.MessageBox]::Show($env:MP_LAUNCH_ERROR, 'MP Mix Manager') | Out-Null"
    exit /b 0
)
echo %MP_LAUNCH_ERROR%
pause
exit /b 0
