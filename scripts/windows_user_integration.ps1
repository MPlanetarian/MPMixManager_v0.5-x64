<#
.SYNOPSIS
    Install MP Mix Manager for the signed-in Windows user.

Shortcuts go on that user's Desktop and Start Menu, never on the Public
desktop. The notification icon is started in this session and again at logon.
Python is not required.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$Root,
    [ValidateSet("Install", "EnsureTray", "Status")]
    [string]$Action = "Install",
    # Comma-separated shortcut names this install should create. Empty means
    # all four, which keeps every older caller working unchanged.
    [string]$Components = "",
    # Launcher repair: ensure the shortcuts and a tray, but never stop a tray
    # the user already has and never wait for the Web Companion. manager.ps1
    # passes this so opening the menu cannot sit on the companion's 40 s start
    # timeout.
    [switch]$Quick
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "windows_liquid_glass_icon.ps1")

function Resolve-MpRoot {
    param([string]$Path)
    $value = $Path.Trim().Trim('"')
    if ($value -match '^/mnt/([A-Za-z])/(.*)$') {
        $value = "{0}:\{1}" -f $Matches[1].ToUpper(), ($Matches[2] -replace '/', '\')
    } elseif ($value -match '^/([A-Za-z])/(.*)$') {
        $value = "{0}:\{1}" -f $Matches[1].ToUpper(), ($Matches[2] -replace '/', '\')
    }
    return [System.IO.Path]::GetFullPath($value)
}

function Test-MpPublicDesktop {
    param([string]$Path)
    if (-not $Path) { return $false }
    $norm = $Path.Replace("/", "\").TrimEnd("\").ToLowerInvariant()
    return $norm.EndsWith("\users\public\desktop")
}

function Expand-MpShellPath {
    param([string]$Raw, [string]$Profile)
    if (-not $Raw) { return "" }
    $value = $Raw.Replace("%USERPROFILE%", $Profile).Replace("%userprofile%", $Profile)
    return [Environment]::ExpandEnvironmentVariables($value).Trim()
}

function Get-MpInteractiveContext {
    # An elevated installer can be a different account from the person sitting
    # at the desktop. The shortcuts belong to the user who owns explorer.exe.
    $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $chosenSid = $currentSid
    $chosenProfile = $env:USERPROFILE
    try {
        $found = @()
        $explorers = @(Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue)
        foreach ($proc in $explorers) {
            try {
                $owner = Invoke-CimMethod -InputObject $proc -MethodName GetOwner
            } catch {
                continue
            }
            if ($owner.ReturnValue -ne 0 -or -not $owner.User) { continue }
            if ($owner.User -match '^(SYSTEM|LOCAL SERVICE|NETWORK SERVICE)$') { continue }
            try {
                $account = New-Object System.Security.Principal.NTAccount("$($owner.Domain)\$($owner.User)")
                $sid = $account.Translate([System.Security.Principal.SecurityIdentifier]).Value
            } catch {
                continue
            }
            $listKey = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid"
            if (-not (Test-Path -LiteralPath $listKey)) { continue }
            $profile = [string](Get-ItemProperty -LiteralPath $listKey).ProfileImagePath
            if (-not $profile) { continue }
            $found += [pscustomobject]@{ Sid = $sid; Profile = $profile }
        }
        $match = $found | Where-Object { $_.Sid -eq $currentSid } | Select-Object -First 1
        if ($match) {
            $chosenSid = [string]$match.Sid
            $chosenProfile = [string]$match.Profile
        } elseif ($found.Count -gt 0) {
            $chosenSid = [string]$found[0].Sid
            $chosenProfile = [string]$found[0].Profile
        }
    } catch {
    }
    return [pscustomobject]@{
        Sid = $chosenSid
        Profile = $chosenProfile
        IsCurrent = ($chosenSid -eq $currentSid)
    }
}

function Get-MpRegistryShellFolder {
    param([string]$Sid, [string]$Profile, [string]$ValueName, [string]$Fallback)
    $reg = "Registry::HKEY_USERS\$Sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
    if (Test-Path -LiteralPath $reg) {
        $raw = (Get-Item -LiteralPath $reg).GetValue($ValueName)
        if ($raw) {
            $expanded = Expand-MpShellPath -Raw ([string]$raw) -Profile $Profile
            if ($expanded -and -not (Test-MpPublicDesktop $expanded)) {
                return $expanded
            }
        }
    }
    return Join-Path $Profile $Fallback
}

function Get-MpUserShellFolder {
    param([pscustomobject]$Context, [string]$Kind)
    $valueName = $Kind
    $fallback = switch ($Kind) {
        "Desktop" { "Desktop" }
        "Programs" { "AppData\Roaming\Microsoft\Windows\Start Menu\Programs" }
        "Startup" { "AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup" }
        default { $Kind }
    }
    # DesktopDirectory is the filesystem folder. SpecialFolder.Desktop is the
    # virtual desktop and GetFolderPath often returns an empty string for it.
    if ($Context.IsCurrent) {
        $special = switch ($Kind) {
            "Desktop" { [Environment+SpecialFolder]::DesktopDirectory }
            "Programs" { [Environment+SpecialFolder]::Programs }
            "Startup" { [Environment+SpecialFolder]::Startup }
            default { $null }
        }
        if ($null -ne $special) {
            $live = [Environment]::GetFolderPath($special)
            if ($live -and -not (Test-MpPublicDesktop $live)) {
                return $live
            }
        }
    }
    return Get-MpRegistryShellFolder -Sid $Context.Sid -Profile $Context.Profile -ValueName $valueName -Fallback $fallback
}

function New-MpFolder {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Remove-MpStaleShortcut {
    param([string]$Directory)
    if (-not (Test-Path -LiteralPath $Directory)) { return }
    $stale = @(
        "MP_Liquid.lnk",
        "MP Liquid.lnk",
        "MP_Liquid_Glass_Audio_Player.lnk",
        "MP Liquid Glass Audio Player.lnk",
        "Mix_Archive_Manager.lnk",
        "Mix Archive Manager.lnk"
    )
    foreach ($name in $stale) {
        $path = Join-Path $Directory $name
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        }
    }
}

function New-MpShortcut {
    param(
        [string]$Path,
        [string]$Target,
        [string]$Arguments,
        [string]$WorkDir,
        [string]$Description,
        [string]$Icon
    )
    New-MpFolder -Path (Split-Path -Parent $Path)
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut($Path)
    $link.TargetPath = $Target
    $link.Arguments = $Arguments
    $link.WorkingDirectory = $WorkDir
    $link.Description = $Description
    if ($Icon -and (Test-Path -LiteralPath $Icon)) {
        $link.IconLocation = "$Icon,0"
    }
    $link.WindowStyle = 1
    $link.Save()
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Shortcut was not created: $Path"
    }
}

function Set-MpShortcutAppId {
    param(
        [string]$Path,
        [string]$Name,
        [string]$InstallRoot
    )
    # The taskbar pairs a window with a shortcut by this id, and then draws
    # the shortcut icon. Only the five desktop apps are passed in. The tray
    # and the web companion stay on their own icons.
    $python = Join-Path $InstallRoot "venv\Scripts\pythonw.exe"
    if (-not (Test-Path -LiteralPath $python)) {
        $python = Join-Path $InstallRoot "venv\Scripts\python.exe"
    }
    $scripts = Join-Path $InstallRoot "scripts"
    if (-not (Test-Path -LiteralPath $python)) { return }
    if (-not (Test-Path -LiteralPath (Join-Path $scripts "windows_taskbar_icon.py"))) { return }
    $code = 'import sys; sys.path.insert(0, sys.argv[1]); from windows_taskbar_icon import app_id_for_shortcut, stamp_shortcut; app_id = app_id_for_shortcut(sys.argv[3]); stamp_shortcut(sys.argv[2], app_id) if app_id else None'
    try {
        & $python -c $code $scripts $Path $Name | Out-Null
    } catch {
    }
}

function Get-MpDesktopIconsHidden {
    $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    try {
        return ([int](Get-ItemProperty -LiteralPath $regPath -Name HideIcons -ErrorAction Stop).HideIcons -eq 1)
    } catch {
        return $false
    }
}

function Set-MpDesktopIconsVisibleState {
    # Toggle "Show desktop icons" through the shell so Explorer repaints without
    # a logoff. 0x7402 is the menu command behind View > Show desktop icons.
    param([bool]$Visible)
    if (-not ("MpDesktopIconToggle" -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class MpDesktopIconToggle {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindow(string className, string windowName);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string className, string windowName);
    [DllImport("user32.dll")]
    public static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
}
"@
    }
    $defview = [IntPtr]::Zero
    # Do not rely on the window title: it is localized, and on some builds
    # FindWindow("Progman", "Program Manager") returns 0 even though Progman
    # exists. Match the class names only.
    $progman = [MpDesktopIconToggle]::FindWindow("Progman", $null)
    if ($progman -ne [IntPtr]::Zero) {
        $defview = [MpDesktopIconToggle]::FindWindowEx($progman, [IntPtr]::Zero, "SHELLDLL_DefView", $null)
    }
    if ($defview -eq [IntPtr]::Zero) {
        $worker = [IntPtr]::Zero
        do {
            $worker = [MpDesktopIconToggle]::FindWindowEx([IntPtr]::Zero, $worker, "WorkerW", $null)
            if ($worker -eq [IntPtr]::Zero) { break }
            $defview = [MpDesktopIconToggle]::FindWindowEx($worker, [IntPtr]::Zero, "SHELLDLL_DefView", $null)
        } while ($defview -eq [IntPtr]::Zero)
    }
    if ($defview -ne [IntPtr]::Zero) {
        [MpDesktopIconToggle]::SendMessage($defview, 0x0111, [IntPtr]0x7402, [IntPtr]::Zero) | Out-Null
        return $true
    }
    return $false
}

function Show-MpDesktopIcons {
    # A shortcut file on Disk is invisible while Explorer's "Show desktop icons"
    # setting is off. Turn that setting on so the four new shortcuts appear.
    # Returns $true when the setting was changed, so the caller can put it back:
    # the user hid their icons on purpose and must not get them back for good.
    $hidden = Get-MpDesktopIconsHidden
    if (-not $hidden) { return $false }

    if (-not (Set-MpDesktopIconsVisibleState -Visible $true)) {
        # No desktop view to talk to. Fall back to the registry, which Explorer
        # reads the next time it paints the desktop.
        $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        Set-ItemProperty -LiteralPath $regPath -Name HideIcons -Type DWord -Value 0
    }
    Write-Host "Desktop icons were hidden. They are visible again so the new shortcuts show."
    return $true
}

function Restore-MpDesktopIcons {
    # Undo Show-MpDesktopIcons. Called after the shortcuts have been written so
    # a user who keeps the desktop bare keeps it bare.
    param([bool]$WasHidden)
    if (-not $WasHidden) { return }
    # Re-check instead of toggling blindly: the 0x7402 command is a toggle, so
    # firing it twice would leave the icons visible, which is the bug this
    # function exists to prevent.
    if (Get-MpDesktopIconsHidden) { return }
    if (-not (Set-MpDesktopIconsVisibleState -Visible $false)) {
        $regPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        Set-ItemProperty -LiteralPath $regPath -Name HideIcons -Type DWord -Value 1
    }
    Write-Host "Desktop icons are hidden again, as they were before the install."
}

function Update-MpDesktopView {
    param([string]$Desktop)
    if (-not ("MpShellNotify" -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class MpShellNotify {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, string dwItem1, System.IntPtr dwItem2);
}
"@
    }
    # SHCNE_UPDATEDIR = 0x1000, SHCNF_PATHW = 0x5, SHCNF_FLUSH = 0x1000
    [MpShellNotify]::SHChangeNotify(0x00001000, 0x1005, $Desktop, [IntPtr]::Zero)
    [MpShellNotify]::SHChangeNotify(0x08000000, 0x1000, $null, [IntPtr]::Zero)
}

function Get-MpTrayProcess {
    foreach ($name in @("powershell.exe", "pwsh.exe")) {
        $procs = @(Get-CimInstance Win32_Process -Filter "Name = '$name'" -ErrorAction SilentlyContinue)
        foreach ($proc in $procs) {
            if ($proc.CommandLine -and $proc.CommandLine -like "*\windows_tray.ps1*") {
                return $proc
            }
        }
    }
    return $null
}

function Start-MpHiddenPowerShell {
    param([string]$Arguments)
    # install.sh runs under Git Bash, which kills child processes when it exits.
    # WMI creates the process in session 0, so the icon never appears on the
    # desktop. Task Scheduler starts it in the signed-in user's session instead.
    $exe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $taskName = "MP Mix Manager Tray Launch"
    $action = New-ScheduledTaskAction -Execute $exe -Argument $Arguments
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
    try {
        Start-ScheduledTask -TaskName $taskName
        $deadline = (Get-Date).AddSeconds(8)
        do {
            if (Get-MpTrayProcess) { break }
            Start-Sleep -Milliseconds 200
        } while ((Get-Date) -lt $deadline)
    } finally {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    }
}

function Get-MpCompanionProcess {
    foreach ($name in @("pythonw.exe", "python.exe")) {
        $procs = @(Get-CimInstance Win32_Process -Filter "Name = '$name'" -ErrorAction SilentlyContinue)
        foreach ($proc in $procs) {
            if ($proc.CommandLine -and $proc.CommandLine -like "*mix_web_companion.py*") {
                return $proc
            }
        }
    }
    return $null
}

function Get-MpCompanionStatus {
    param([string]$InstallRoot)
    $proc = Get-MpCompanionProcess
    if ($proc) { return "RUNNING (pid $($proc.ProcessId))" }
    return "STOPPED"
}

function Get-MpCompanionPort {
    param([string]$InstallRoot)
    $port = 8888
    $config = Join-Path $InstallRoot "config.env"
    if (Test-Path -LiteralPath $config) {
        foreach ($line in Get-Content -LiteralPath $config -ErrorAction SilentlyContinue) {
            if ($line -match '^\s*WEB_COMPANION_PORT\s*=\s*"?(\d+)"?') {
                $port = [int]$Matches[1]
                break
            }
        }
    }
    return $port
}

function Start-MpCompanion {
    param([string]$InstallRoot)
    if (Get-MpCompanionProcess) { return $true }
    $bat = Join-Path $InstallRoot "launch_web_companion.bat"
    if (-not (Test-Path -LiteralPath $bat)) {
        throw "Companion launcher was not found: $bat"
    }
    # Same reasoning as the tray: install.sh runs under Git Bash, which kills
    # child processes when it exits, and WMI creates the process in session 0
    # where it cannot answer the LAN. Task Scheduler starts it in the signed-in
    # user's session and it survives the installer exiting.
    $exe = Join-Path $env:SystemRoot "System32\cmd.exe"
    $taskName = "MP Web Companion Launch"
    $action = New-ScheduledTaskAction -Execute $exe -Argument "/c `"`"$bat`"`"" -WorkingDirectory $InstallRoot
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
    try {
        Start-ScheduledTask -TaskName $taskName
        $port = Get-MpCompanionPort -InstallRoot $InstallRoot
        $deadline = (Get-Date).AddSeconds(20)
        do {
            if (Get-MpCompanionProcess) { break }
            Start-Sleep -Milliseconds 300
        } while ((Get-Date) -lt $deadline)
        # A process is not proof it is serving; wait for the port to answer.
        $deadline = (Get-Date).AddSeconds(20)
        do {
            try {
                $client = New-Object System.Net.Sockets.TcpClient
                $client.Connect("127.0.0.1", $port)
                $client.Close()
                return $true
            } catch {
                Start-Sleep -Milliseconds 400
            }
        } while ((Get-Date) -lt $deadline)
    } finally {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    }
    return ($null -ne (Get-MpCompanionProcess))
}

function Get-MpCompanionHost {
    param([string]$InstallRoot)
    $hostName = "127.0.0.1"
    $config = Join-Path $InstallRoot "config.env"
    if (-not (Test-Path -LiteralPath $config)) {
        $config = Join-Path $env:USERPROFILE ".config\mix-manager\config.env"
    }
    if (Test-Path -LiteralPath $config) {
        foreach ($line in Get-Content -LiteralPath $config -ErrorAction SilentlyContinue) {
            if ($line -match '^\s*WEB_COMPANION_HOST\s*=\s*"?([^"\s]+)"?') {
                $hostName = $Matches[1].Trim()
                break
            }
        }
    }
    return $hostName
}

function Test-MpCompanionEnabled {
    param([string]$InstallRoot)
    $config = Join-Path $InstallRoot "config.env"
    if (-not (Test-Path -LiteralPath $config)) {
        $config = Join-Path $env:USERPROFILE ".config\mix-manager\config.env"
    }
    if (Test-Path -LiteralPath $config) {
        foreach ($line in Get-Content -LiteralPath $config -ErrorAction SilentlyContinue) {
            if ($line -match '^\s*WEB_COMPANION_ENABLED\s*=\s*"?([^"\s]+)"?') {
                $value = $Matches[1].Trim().ToLowerInvariant()
                return -not ($value -in @("0", "false", "no", "off", "disabled"))
            }
        }
    }
    return $true
}

function Test-MpCompanionLanBind {
    param([string]$InstallRoot)
    $bind = Get-MpCompanionHost -InstallRoot $InstallRoot
    if (-not $bind) { return $false }
    if ($bind -eq "0.0.0.0" -or $bind -eq "::") { return $true }
    if ($bind -eq "localhost" -or $bind -eq "127.0.0.1" -or $bind -eq "::1") { return $false }
    return $true
}

function Get-MpCompanionUrl {
    param([string]$InstallRoot)
    $port = Get-MpCompanionPort -InstallRoot $InstallRoot
    if (-not (Test-MpCompanionLanBind -InstallRoot $InstallRoot)) {
        return "http://localhost:$port"
    }
    $lan = ""
    try {
        $lan = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
                Select-Object -First 1 -ExpandProperty IPAddress)
    } catch { $lan = "" }
    if (-not $lan) { $lan = "localhost" }
    return "http://${lan}:$port"
}

function Add-MpCompanionFirewallRule {
    param([string]$InstallRoot)
    # With the loopback default there is no inbound path to open, so do not
    # create a rule at all. Only an explicit LAN bind needs one, and it is
    # scoped to Private networks: a laptop that joins a hotel or cafe Wi-Fi
    # must not expose the dashboard on the Public profile.
    if (-not (Test-MpCompanionLanBind -InstallRoot $InstallRoot)) {
        Remove-MpCompanionFirewallRule -InstallRoot $InstallRoot | Out-Null
        return $true
    }
    $port = Get-MpCompanionPort -InstallRoot $InstallRoot
    $name = "MP Web Companion (TCP $port)"
    try {
        $existing = Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue
        if ($existing) {
            Set-NetFirewallRule -DisplayName $name -Profile Private -ErrorAction SilentlyContinue | Out-Null
            return $true
        }
        New-NetFirewallRule -DisplayName $name -Direction Inbound -Action Allow `
            -Protocol TCP -LocalPort $port -Profile Private -ErrorAction Stop | Out-Null
        return $true
    } catch {
        Write-Host "Web Companion firewall rule needs an elevated shell:"
        Write-Host "  New-NetFirewallRule -DisplayName '$name' -Direction Inbound -Action Allow -Protocol TCP -LocalPort $port -Profile Private"
        return $false
    }
}

function Write-MpIntegrationMarker {
    param([string]$InstallRoot)
    # Written only after the shortcuts exist. manager.ps1 skips the repair on
    # later launches when this file still names the same install path and the
    # same VERSION. A new build re-runs the repair. Uninstall deletes the
    # stamp, and MP_FORCE_INTEGRATION=1 ignores it.
    try {
        $marker = Join-Path $env:USERPROFILE ".config\mix-manager\.windows_integration"
        $dir = Split-Path -Parent $marker
        New-Item -ItemType Directory -Force -Path $dir -ErrorAction SilentlyContinue | Out-Null
        $version = ""
        $versionFile = Join-Path $InstallRoot "VERSION"
        if (Test-Path -LiteralPath $versionFile) {
            try { $version = (Get-Content -LiteralPath $versionFile -Raw -ErrorAction Stop).Trim() } catch { }
        }
        $utf8 = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($marker, "$InstallRoot|$version", $utf8)
    } catch {
    }
}

function Remove-MpCompanionFirewallRule {
    param([string]$InstallRoot)
    $port = Get-MpCompanionPort -InstallRoot $InstallRoot
    $names = @("MP Web Companion (TCP $port)", "MP Web Companion (TCP 8888)")
    foreach ($name in $names) {
        $existing = Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue
        if ($existing) {
            Remove-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue | Out-Null
        }
    }
}

function Stop-MpTrayProcess {
    $deadline = (Get-Date).AddSeconds(5)
    do {
        $proc = Get-MpTrayProcess
        if (-not $proc) { return }
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 200
    } while ((Get-Date) -lt $deadline)
}

function Start-MpTray {
    param([string]$InstallRoot, [switch]$Stay)
    $existing = Get-MpTrayProcess
    if ($existing) { return $true }
    $tray = Join-Path $InstallRoot "scripts\windows_tray.ps1"
    if (-not (Test-Path -LiteralPath $tray)) {
        throw "Tray script was not found: $tray"
    }
    $arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$tray`" -Root `"$InstallRoot`""
    if ($Stay) { $arguments += " -Stay" }
    Start-MpHiddenPowerShell -Arguments $arguments
    $log = Join-Path $env:USERPROFILE ".config\mix-manager\mp_system_tray.log"
    $deadline = (Get-Date).AddSeconds(12)
    do {
        $proc = Get-MpTrayProcess
        if ($proc -and (Test-Path -LiteralPath $log)) {
            $tail = (Get-Content -LiteralPath $log -Tail 20 -ErrorAction SilentlyContinue) -join "`n"
            if ($tail -match ("ready pid=" + $proc.ProcessId + "\b")) {
                return $true
            }
        }
        Start-Sleep -Milliseconds 200
    } while ((Get-Date) -lt $deadline)
    return $null -ne (Get-MpTrayProcess)
}

function New-MpGuiLauncher {
    param([string]$InstallRoot, [string]$Profile)
    $launchers = Join-Path $Profile ".config\mix-manager\launchers"
    New-MpFolder -Path $launchers
    $cmdPath = Join-Path $launchers "MP Gui.cmd"
    $bat = Join-Path $InstallRoot "launch_mp_gui.bat"
    $content = @"
@echo off
setlocal
call "$bat" %*
exit /b %ERRORLEVEL%
"@
    $utf8 = New-Object System.Text.UTF8Encoding $false
    $text = ($content -replace "`r`n", "`n") -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText($cmdPath, $text, $utf8)
    return $cmdPath
}

function Install-MpUserShortcuts {
    param([string]$InstallRoot, [string]$Wanted = "")
    $context = Get-MpInteractiveContext
    $desktop = Get-MpUserShellFolder -Context $context -Kind "Desktop"
    $programs = Get-MpUserShellFolder -Context $context -Kind "Programs"
    $startup = Get-MpUserShellFolder -Context $context -Kind "Startup"
    if (Test-MpPublicDesktop $desktop) {
        $desktop = Join-Path $context.Profile "Desktop"
    }
    New-MpFolder -Path $desktop
    $menu = Join-Path $programs "MP Mix Manager"
    New-MpFolder -Path $menu
    New-MpFolder -Path $startup
    Remove-MpStaleShortcut -Directory $desktop
    Remove-MpStaleShortcut -Directory $programs

    $icon = Get-MpLiquidGlassIconPath -InstallRoot $InstallRoot
    $gui = Join-Path $InstallRoot "launch_mp_gui.bat"
    if (-not (Test-Path -LiteralPath $gui)) {
        $gui = New-MpGuiLauncher -InstallRoot $InstallRoot -Profile $context.Profile
    } else {
        New-MpGuiLauncher -InstallRoot $InstallRoot -Profile $context.Profile | Out-Null
    }

    $player = Join-Path $InstallRoot "launch_liquid_glass.bat"
    if (-not (Test-Path -LiteralPath $player)) { $player = Join-Path $InstallRoot "scripts\launch_liquid_glass.bat" }
    $manager = Join-Path $InstallRoot "manager.bat"
    $visualizer = Join-Path $InstallRoot "launch_liquid_visualizer.bat"
    if (-not (Test-Path -LiteralPath $visualizer)) { $visualizer = Join-Path $InstallRoot "scripts\launch_liquid_visualizer.bat" }
    $mixer = Join-Path $InstallRoot "launch_liquid_mixer.bat"
    if (-not (Test-Path -LiteralPath $mixer)) { $mixer = Join-Path $InstallRoot "scripts\launch_liquid_mixer.bat" }

    # wscript has no console of its own. A shortcut aimed at the .bat opens a
    # black terminal and leaves it up until the app window appears.
    $wscript = Join-Path $env:SystemRoot "System32\wscript.exe"
    $quiet = Join-Path $InstallRoot "scripts\windows_quiet_launch.vbs"
    $useQuiet = (Test-Path -LiteralPath $wscript) -and (Test-Path -LiteralPath $quiet)
    function Get-MpQuietLink {
        param([string]$Role, [string]$Bat)
        if ($useQuiet) {
            return @{ Target = $wscript; Arguments = "//nologo `"$quiet`" $Role" }
        }
        return @{ Target = $Bat; Arguments = "" }
    }
    $playerLink = Get-MpQuietLink -Role "player" -Bat $player
    $managerLink = Get-MpQuietLink -Role "manager" -Bat $manager
    $guiLink = Get-MpQuietLink -Role "gui" -Bat $gui
    $visualizerLink = Get-MpQuietLink -Role "visualizer" -Bat $visualizer
    $mixerLink = Get-MpQuietLink -Role "mixer" -Bat $mixer

    $items = @(
        @{ Name = "MP Liquid Player"; Target = $playerLink.Target; Arguments = $playerLink.Arguments; Comment = "Launch MP Liquid Player" },
        @{ Name = "MP Mix Manager"; Target = $managerLink.Target; Arguments = $managerLink.Arguments; Comment = "Launch MP Mix Manager" },
        @{ Name = "MP Gui"; Target = $guiLink.Target; Arguments = $guiLink.Arguments; Comment = "Launch MP Gui" },
        @{ Name = "MP Liquid Visualizer"; Target = $visualizerLink.Target; Arguments = $visualizerLink.Arguments; Comment = "Launch MP Liquid Visualizer" },
        @{ Name = "MP Liquid Mixer"; Target = $mixerLink.Target; Arguments = $mixerLink.Arguments; Comment = "Launch MP Liquid Mixer" }
    )

    # -Components is a list of ids (manager, gui, liquid, visualizer) or
    # shortcut names, comma or space separated. Empty means every one of them,
    # which is what an older caller (and a plain install) gets. An unselected
    # app also has its shortcut deleted, so switching to "only MP Gui" does
    # not leave three dead icons behind.
    #
    # "mixer" is the native Windows MP Liquid Mixer. A mixer-only answer
    # installs only that shortcut.
    $idToName = @{
        "manager" = "MP Mix Manager"
        "gui" = "MP Gui"
        "liquid" = "MP Liquid Player"
        "visualizer" = "MP Liquid Visualizer"
        "mixer" = "MP Liquid Mixer"
    }
    #
    # This list must NOT be called $wanted. PowerShell variable names are
    # case-insensitive and $Wanted is a typed [string] parameter, so
    # `$wanted = @()` silently coerced the parameter to "" and the parse loop
    # then read nothing. Every shortcut was treated as unselected and deleted:
    # a Windows install created the tray and Web Companion startup entries but
    # no Desktop or Start Menu shortcuts at all.
    $wantedItems = @()
    if ($Wanted) {
        foreach ($part in ($Wanted -split "[,\s]+")) {
            $trimmed = $part.Trim()
            if (-not $trimmed) { continue }
            $key = $trimmed.ToLowerInvariant()
            if ($idToName.ContainsKey($key)) {
                $wantedItems += $idToName[$key]
            } else {
                $wantedItems += $trimmed
            }
        }
    }
    $keepAll = ($wantedItems.Count -eq 0)
    $written = @()
    foreach ($item in $items) {
        $selected = $keepAll -or ($wantedItems -contains $item.Name)
        if (-not $selected) {
            foreach ($dir in @($desktop, $menu)) {
                $staleLink = Join-Path $dir ($item.Name + ".lnk")
                if (Test-Path -LiteralPath $staleLink) {
                    Remove-Item -LiteralPath $staleLink -Force -ErrorAction SilentlyContinue
                }
            }
            continue
        }
        if (-not (Test-Path -LiteralPath $item.Target)) {
            throw "Launcher was not found for $($item.Name): $($item.Target)"
        }
        foreach ($dir in @($desktop, $menu)) {
            $linkPath = Join-Path $dir ($item.Name + ".lnk")
            New-MpShortcut -Path $linkPath -Target $item.Target -Arguments $item.Arguments -WorkDir $InstallRoot -Description $item.Comment -Icon $icon
            Set-MpShortcutAppId -Path $linkPath -Name $item.Name -InstallRoot $InstallRoot
            if ($dir -eq $desktop) { $written += $linkPath }
        }
    }

    $trayScript = Join-Path $InstallRoot "scripts\windows_tray.ps1"
    $powershell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $trayArgs = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$trayScript`" -Root `"$InstallRoot`" -Stay"
    New-MpShortcut -Path (Join-Path $startup "MP Mix Manager Tray.lnk") -Target $powershell -Arguments $trayArgs -WorkDir $InstallRoot -Description "MP Mix Manager tray icon" -Icon $icon

    # The Studio & DJ Booth Mobile Web Companion is a login service on Linux
    # (systemd --user) and macOS (launchd). Windows has neither for a per-user
    # process, so the equivalent is a shortcut in the user's Startup folder,
    # which the shell runs at every sign-in. Without this the phone dashboard
    # only existed on Linux and macOS.
    $companionBat = Join-Path $InstallRoot "launch_web_companion.bat"
    if ((Test-Path -LiteralPath $companionBat) -and (Test-MpCompanionEnabled -InstallRoot $InstallRoot)) {
        $companionIcon = "shell32.dll,21"
        $status = Get-MpCompanionStatus -InstallRoot $InstallRoot
        New-MpShortcut -Path (Join-Path $startup "MP Web Companion.lnk") -Target $companionBat -Arguments "" -WorkDir $InstallRoot -Description "MP Mix Manager Web Companion (phone / tablet dashboard, port 8888)" -Icon $companionIcon
        Write-Host "Web Companion startup: $(Join-Path $startup 'MP Web Companion.lnk')"
        Write-Host "Web Companion status: $status"
    } elseif (Test-Path -LiteralPath $companionBat) {
        # WEB_COMPANION_ENABLED=false is a real opt-out, not just something the
        # Python side reads after login. Remove the Startup entry so a disabled
        # companion does not keep launching.
        Remove-Item -LiteralPath (Join-Path $startup "MP Web Companion.lnk") -Force -ErrorAction SilentlyContinue
        Write-Host "Web Companion startup: disabled by WEB_COMPANION_ENABLED"
    } else {
        Write-Host "Web Companion launcher was not found: $companionBat"
    }

    Update-MpDesktopView -Desktop $desktop
    # Reveal the icons only long enough for Explorer to notice the new .lnk
    # files, then put the user's "Show desktop icons" choice back. The try /
    # finally matters: an exception while writing a later shortcut must not
    # leave the desktop permanently re-shown.
    $iconsWereHidden = $false
    try {
        $iconsWereHidden = Show-MpDesktopIcons
        Update-MpDesktopView -Desktop $desktop
    } finally {
        Restore-MpDesktopIcons -WasHidden $iconsWereHidden
    }
    Write-Host "User desktop: $desktop"
    foreach ($path in $written) { Write-Host "Shortcut: $path" }
    Write-Host "Start Menu: $menu"
    Write-Host "Startup: $startup"
    return $context
}

$Root = Resolve-MpRoot $Root
if (-not (Test-Path -LiteralPath $Root)) {
    Write-Host "Install root was not found: $Root"
    exit 1
}

if ($Action -eq "Status") {
    if (Get-MpTrayProcess) { exit 0 }
    exit 1
}

if ($Action -eq "EnsureTray") {
    if (Start-MpTray -InstallRoot $Root -Stay) { exit 0 }
    Write-Host "The MP Mix Manager tray icon did not start."
    exit 3
}

$context = Install-MpUserShortcuts -InstallRoot $Root -Wanted $Components
if ($Quick) {
    # Called from manager.ps1 while the console is about to hand over to the
    # Bash menu. Leave a running tray alone (restarting it closed the icon the
    # user was using on every launch), and skip the companion entirely: its
    # Startup shortcut starts it at the next sign-in, and a full install already
    # started it now. Start-MpCompanion waits 20 s for a process and another
    # 20 s for the port when Python cannot serve, which is what made
    # manager.bat look hung before the menu appeared.
    if ($context.IsCurrent -and -not (Get-MpTrayProcess)) {
        Start-MpTray -InstallRoot $Root -Stay | Out-Null
    }
    Write-MpIntegrationMarker -InstallRoot $Root
    Write-Host "Quick repair complete."
    exit 0
}
if ($context.IsCurrent) {
    Stop-MpTrayProcess
    if (-not (Start-MpTray -InstallRoot $Root -Stay)) {
        Write-Host "Desktop shortcuts are on the user profile. The tray icon did not start."
        exit 3
    }
    Write-Host "Tray icon: started"

    # Start the companion now as well as at every login, so a fresh install has
    # a working dashboard immediately. A failure here must not fail the whole
    # install: the shortcut is already in Startup and will start it next login.
    if (Test-Path -LiteralPath (Join-Path $Root "launch_web_companion.bat")) {
        Add-MpCompanionFirewallRule -InstallRoot $Root | Out-Null
        if (Start-MpCompanion -InstallRoot $Root) {
            Write-Host "Web Companion: started at $(Get-MpCompanionUrl -InstallRoot $Root)"
        } else {
            Write-Host "Web Companion: installed for next login; it did not start now."
        }
    }
} else {
    Write-Host "Tray icon: will appear the next time this user signs in ($($context.Profile))"
    Write-Host "Web Companion: will start the next time this user signs in ($($context.Profile))"
}
Write-MpIntegrationMarker -InstallRoot $Root
exit 0
