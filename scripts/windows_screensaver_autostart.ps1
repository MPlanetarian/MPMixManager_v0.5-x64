# ==============================================================================
# windows_screensaver_autostart.ps1 - logon shortcut for the MP Visualizer saver
#
# Linux uses ~/.config/autostart/*.desktop. Windows uses a Startup-folder
# shortcut to pythonw.exe, so no console appears at login. The saver itself
# polls GetLastInputInfo and only opens the visualizer after the idle
# threshold, so this shortcut is just the daemon's login hook.
# ==============================================================================
param(
    [ValidateSet("Install", "Remove")]
    [string]$Action = "Install",
    [string]$Python = "",
    [string]$Script = "",
    [int]$Idle = 300,
    [int]$Dwell = 45
)

$ErrorActionPreference = "SilentlyContinue"
$startup = [Environment]::GetFolderPath("Startup")
$link = Join-Path $startup "MP Visualizer Screensaver.lnk"

if ($Action -eq "Remove") {
    Remove-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
    Write-Output "Removed: $link"
    exit 0
}

if (-not $Python -or -not (Test-Path -LiteralPath $Python)) {
    Write-Error "Python interpreter not found: $Python"
    exit 1
}
if (-not $Script -or -not (Test-Path -LiteralPath $Script)) {
    Write-Error "Idle saver script not found: $Script"
    exit 1
}
if ($Python -like "*python.exe") {
    $windowless = $Python -replace "python.exe$", "pythonw.exe"
    if (Test-Path -LiteralPath $windowless) { $Python = $windowless }
}

New-Item -ItemType Directory -Force -Path $startup | Out-Null
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($link)
$shortcut.TargetPath = $Python
$shortcut.Arguments = "`"$Script`" --idle $Idle --dwell $Dwell --saver-pools all"
$shortcut.WorkingDirectory = Split-Path -Parent $Script
$shortcut.WindowStyle = 7
$shortcut.Description = "MP Visualizer idle screen saver"
$shortcut.Save()
Write-Output "Installed: $link"
