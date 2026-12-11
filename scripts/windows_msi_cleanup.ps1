# ==============================================================================
# windows_msi_cleanup.ps1 - remove per-user integration on MSI uninstall
#
# The MSI is per-machine and only owns the Start Menu shortcut it installs.
# Everything else this suite writes lives in each user's profile: Desktop and
# Start Menu shortcuts, the tray and Web Companion Startup entries, the
# scheduled tasks, the Windows Terminal fragment, and the firewall rule.
#
# This script is run by the MSI's deferred uninstall action as SYSTEM, so it
# enumerates every local profile instead of trusting $env:USERPROFILE (which
# would be the SYSTEM profile). It never touches music, mixes, settings or the
# install tree.
# ==============================================================================
$ErrorActionPreference = "SilentlyContinue"

$shortcutNames = @(
    "MP Mix Manager",
    "MP Gui",
    "MP Liquid Player",
    "MP Liquid Visualizer",
    "MP Liquid Mixer"
)
$startupNames = @("MP Web Companion.lnk", "MP Mix Manager Tray.lnk", "MP Visualizer Screensaver.lnk")

function Remove-MpFile {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Force -Recurse -ErrorAction SilentlyContinue
    }
}

function Get-MpProfileDirectories {
    $profiles = @()
    try {
        $key = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList"
        foreach ($item in @(Get-ChildItem -LiteralPath $key -ErrorAction SilentlyContinue)) {
            $value = (Get-ItemProperty -LiteralPath $item.PSPath -ErrorAction SilentlyContinue).ProfileImagePath
            if ($value -and (Test-Path -LiteralPath $value)) {
                $profiles += $value
            }
        }
    } catch {
    }
    if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE)) {
        $profiles += $env:USERPROFILE
    }
    return @($profiles | Sort-Object -Unique)
}

foreach ($profile in (Get-MpProfileDirectories)) {
    $desktop = Join-Path $profile "Desktop"
    $programs = Join-Path $profile "AppData\Roaming\Microsoft\Windows\Start Menu\Programs"
    $menu = Join-Path $programs "MP Mix Manager"
    $startup = Join-Path $programs "Startup"

    foreach ($name in $shortcutNames) {
        Remove-MpFile (Join-Path $desktop ($name + ".lnk"))
        Remove-MpFile (Join-Path $menu ($name + ".lnk"))
    }
    Remove-MpFile $menu
    foreach ($name in $startupNames) {
        Remove-MpFile (Join-Path $startup $name)
    }
    Remove-MpFile (Join-Path $profile ".config\mix-manager\.windows_integration")
    Remove-MpFile (Join-Path $profile "AppData\Local\Microsoft\Windows Terminal\Fragments\MPMixManager")
}

foreach ($task in @("MP Mix Manager Tray Launch", "MP Web Companion Launch")) {
    & schtasks.exe /Delete /TN $task /F 2>$null | Out-Null
}

try {
    Get-NetFirewallRule -DisplayName "MP Web Companion*" -ErrorAction SilentlyContinue |
        Remove-NetFirewallRule -ErrorAction SilentlyContinue
} catch {
}

exit 0
