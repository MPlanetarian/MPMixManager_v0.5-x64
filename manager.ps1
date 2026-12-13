<#
.SYNOPSIS
    MP_Mix_Manager_v0.3 - Windows PowerShell Launcher
.DESCRIPTION
    Launches MP Mix Archive Manager within Git Bash, MSYS2, or WSL2.
#>

# The tray asks for a fullscreen window. It passes this on the command line
# as well as the environment, because the tray clears the environment value
# as soon as the hand-off returns and that races the child process.
param(
    [switch]$FullScreen
)
$ErrorActionPreference = "Stop"
$Dir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not $Dir) { $Dir = (Get-Location).Path }
Set-Location $Dir
$UnixDir = $Dir.Replace('\', '/')

function Find-MpBash {
    $found = @(
        "$env:ProgramFiles\Git\bin\bash.exe",
        "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
        "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe",
        "C:\msys64\usr\bin\bash.exe"
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if (-not $found) {
        $found = (Get-Command bash.exe -All -ErrorAction SilentlyContinue |
            Where-Object { $_.Source -notmatch 'WindowsApps' } |
            Select-Object -First 1).Source
    }
    return $found
}

function Add-MpPythonToPath {
    $pythonHomes = @(
        "$env:LOCALAPPDATA\Programs\Python\Python312",
        "$env:LOCALAPPDATA\Programs\Python\Python313",
        "$env:ProgramFiles\Python312",
        "$env:ProgramFiles\Python313",
        "$env:USERPROFILE\miniconda3",
        "$env:USERPROFILE\anaconda3",
        "$env:LOCALAPPDATA\anaconda3",
        "$env:ProgramData\anaconda3"
    )
    foreach ($pythonHome in $pythonHomes) {
        if (Test-Path -LiteralPath (Join-Path $pythonHome "python.exe")) {
            $env:PATH = "$pythonHome;$pythonHome\Scripts;" + $env:PATH
        }
    }
}

# Detect Bash: Git/MSYS2 paths first, then PATH (excluding WindowsApps)
$Bash = Find-MpBash

# Setup Environment: Python PATH & Encoding.
# Skip the Microsoft Store alias. A real interpreter (Anaconda, python.org, py -3)
# has to come first or the launchers call the Store stub.
$env:PYTHONIOENCODING = "utf-8"
Add-MpPythonToPath

# Shortcuts and the tray belong to this user profile even when install.sh ran
# without a working python3. This repair is detached: it used to be waited on
# with WaitForExit(), and on Windows 10 its Web Companion start alone waits up
# to 20 s for a process plus 20 s for the port when the server cannot come up.
# The terminal then sat blank for about a minute before the menu appeared, which
# looked exactly like a hang. -Quick skips that companion start and leaves a
# tray the user already has alone, so the repair is short even in the
# background. A failure here must never block the manager.
$integrate = Join-Path $Dir "scripts\windows_user_integration.ps1"
$integrationMarker = Join-Path $env:USERPROFILE ".config\mix-manager\.windows_integration"
$integrationVersion = ""
$versionFile = Join-Path $Dir "VERSION"
if (Test-Path -LiteralPath $versionFile) {
    try { $integrationVersion = (Get-Content -LiteralPath $versionFile -Raw -ErrorAction Stop).Trim() } catch { }
}
$integrationKey = "$Dir|$integrationVersion"
$needsIntegration = $true
if (($env:MP_FORCE_INTEGRATION -ne "1") -and (Test-Path -LiteralPath $integrationMarker)) {
    try {
        $previous = (Get-Content -LiteralPath $integrationMarker -Raw -ErrorAction Stop).Trim()
        if ($previous -eq $integrationKey) { $needsIntegration = $false }
    } catch {
    }
}
if ($needsIntegration -and (Test-Path -LiteralPath $integrate)) {
    try {
        $powershellExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
        $integrateArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$integrate`" -Root `"$Dir`" -Action Install -Quick"
        # Give the detached repair its own log files. Inheriting the console
        # would let its Write-Host lines land in the middle of the menu frame,
        # and redirecting keeps a failed repair diagnosable without a warning
        # that would also paint over the menu.
        $logDir = Join-Path $env:USERPROFILE ".config\mix-manager"
        New-Item -ItemType Directory -Force -Path $logDir -ErrorAction SilentlyContinue | Out-Null
        Start-Process -FilePath $powershellExe -ArgumentList $integrateArgs `
            -WindowStyle Hidden `
            -RedirectStandardOutput (Join-Path $logDir "windows_integration.out.log") `
            -RedirectStandardError (Join-Path $logDir "windows_integration.err.log") `
            -ErrorAction Stop | Out-Null
        # The marker is written by windows_user_integration.ps1 after the
        # shortcuts exist. Stamping it here would treat a repair that failed
        # after launch as finished, and the next start would not try again.
    } catch {
        Write-Host "[WARNING] Desktop shortcuts or the tray icon could not be repaired for this user." -ForegroundColor Yellow
        Remove-Item -LiteralPath $integrationMarker -Force -ErrorAction SilentlyContinue
    }
}

function Install-MpMixManagerZoomProfile {
    param([string]$AppDir)
    # Windows Terminal has no zoom flag and does not remember Ctrl+/-.
    # The built-in font is 12pt, so 125% is a 15pt profile used only when
    # this launcher asks for it. Other terminals keep the user's font.
    # A running Terminal rereads fragments only when settings reload, so a
    # changed fragment rewrites settings.json with the same bytes.
    try {
        $source = Join-Path $AppDir "scripts\windows_terminal\MPMixManager.json"
        if (-not (Test-Path -LiteralPath $source)) { return }
        $destDir = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\Fragments\MPMixManager"
        $dest = Join-Path $destDir "MPMixManager.json"
        New-Item -ItemType Directory -Force -Path $destDir | Out-Null
        $sourceBytes = [System.IO.File]::ReadAllBytes($source)
        # The profile icon is the tab image. The path is this install's, so it
        # is written into the copied fragment and not into the repo file.
        # Unchanged copies return before the settings reload, which sleeps.
        $payload = $sourceBytes
        $icon = Join-Path $AppDir "assets\MP_Mix_Manager_Icon_Sensorium.ico"
        if (-not (Test-Path -LiteralPath $icon)) {
            $icon = Join-Path $AppDir "assets\mp_liquid_glass_icon.ico"
        }
        if (Test-Path -LiteralPath $icon) {
            $utf8 = New-Object System.Text.UTF8Encoding $false
            $text = $utf8.GetString($sourceBytes)
            if (($text.IndexOf('"icon"') -lt 0) -and $text.Contains('"hidden": true')) {
                $escaped = $icon.Replace('\', '\\').Replace('"', '\"')
                $text = $text.Replace('"hidden": true', '"hidden": true, "icon": "' + $escaped + '"')
                $payload = $utf8.GetBytes($text)
            }
        }
        $changed = $true
        if (Test-Path -LiteralPath $dest) {
            $destBytes = [System.IO.File]::ReadAllBytes($dest)
            if ($destBytes.Length -eq $payload.Length) {
                $changed = $false
                for ($i = 0; $i -lt $payload.Length; $i++) {
                    if ($payload[$i] -ne $destBytes[$i]) { $changed = $true; break }
                }
            }
        }
        if (-not $changed) { return }
        [System.IO.File]::WriteAllBytes($dest, $payload)
        $settingsPaths = @(
            (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"),
            (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"),
            (Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\settings.json")
        )
        foreach ($settings in $settingsPaths) {
            if (-not (Test-Path -LiteralPath $settings)) { continue }
            $settingsBytes = [System.IO.File]::ReadAllBytes($settings)
            [System.IO.File]::WriteAllBytes($settings, $settingsBytes)
        }
        Start-Sleep -Milliseconds 2000
    } catch {
    }
}

function Install-MpLaunchPrerequisites {
    # A clean Windows 10 install has no Git Bash and no Python. The MSI still
    # completes so this first launch can offer both. MP_SKIP_PREREQ_INSTALL=1
    # keeps tests and scripted launches from calling winget.
    if ($env:MP_SKIP_PREREQ_INSTALL -eq "1") { return $false }
    $winget = (Get-Command winget.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -notmatch 'WindowsApps' } |
        Select-Object -First 1).Source
    if (-not $winget) { return $false }
    $prompt = @"
MP Mix Manager needs Git for Windows and Python 3.12 before it can start.

Install both now for this user with winget?
  Git.Git
  Python.Python.3.12

This needs a network connection. Windows may ask for approval.
"@
    $install = $false
    if ($env:MP_QUIET_LAUNCH -eq "1") {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $answer = [System.Windows.Forms.MessageBox]::Show(
                $prompt,
                "MP Mix Manager",
                [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Question)
            $install = ($answer -eq [System.Windows.Forms.DialogResult]::Yes)
        } catch {
            return $false
        }
    } else {
        Write-Host $prompt -ForegroundColor Yellow
        $typed = Read-Host "Install now? [Y/n]"
        $install = ($typed -eq "" -or $typed -match '^[Yy]')
    }
    if (-not $install) { return $false }
    & $winget install --id Git.Git -e --source winget --scope user --accept-package-agreements --accept-source-agreements --disable-interactivity
    & $winget install --id Python.Python.3.12 -e --source winget --scope user --accept-package-agreements --accept-source-agreements --disable-interactivity
    Add-MpPythonToPath
    return [bool](Find-MpBash)
}

function Show-MpBlockedLaunch {
    param([string]$Message)
    # The quiet launcher has no console. Read-Host would wait forever there.
    if ($env:MP_QUIET_LAUNCH -eq "1") {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [System.Windows.Forms.MessageBox]::Show($Message, "MP Mix Manager") | Out-Null
        } catch {
        }
        return
    }
    Write-Host $Message -ForegroundColor Red
    Read-Host "Press [Enter] to exit..." | Out-Null
}

try {
    # Set by windows_quiet_launch.vbs. The parent console is hidden, so the
    # manager has to open its own single window and this process must exit.
    $quiet = $env:MP_QUIET_LAUNCH -eq "1"
    if (-not $Bash -and -not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        if (Install-MpLaunchPrerequisites) {
            $Bash = Find-MpBash
        }
    }
    if ($Bash) {
        # A Bash environment is not enough: every player, mixer and report path
        # needs Python 3.10-3.13. Say so once instead of failing later with a
        # Store-alias error. The quiet launcher has no console, so the message
        # is best-effort there.
        $hasPython = $false
        foreach ($pyName in @("python.exe", "py.exe")) {
            if (Get-Command $pyName -ErrorAction SilentlyContinue) { $hasPython = $true; break }
        }
        if (-not $hasPython) {
            Write-Host "[WARNING] Python 3.10-3.13 was not found. Install it with:" -ForegroundColor Yellow
            Write-Host "          winget install --id Python.Python.3.12 -e --source winget" -ForegroundColor Yellow
        }
        # Windows Terminal (wt.exe) when installed: the .sh runs inside the
        # modern terminal instead of the legacy conhost window. Fall back to
        # a plain console host when wt.exe is absent (Windows 10 without the
        # Terminal app). The bash invocation is identical either way.
        $Wt = (Get-Command wt.exe -ErrorAction SilentlyContinue).Source
        # The tray asks for a fullscreen terminal. A desktop shortcut leaves
        # this unset and the window opens at its normal size. The -FullScreen
        # switch is checked too: the tray clears the environment value as soon
        # as its hand-off returns.
        # Defined before the wt/conhost split, because both branches use it.
        $fullscreen = ($FullScreen -or $env:MP_TRAY_MANAGER_FULLSCREEN -eq "1")
        if ($Wt) {
            # wt consumes the rest of its command line; give bash a login
            # shell running the manager script in the app directory.
            # The bash executable must be the FULL Git Bash path: a bare
            # `bash` resolves inside wt to C:\Windows\System32\bash.exe (the
            # WSL launcher), which fails with WSL_E_WSL_OPTIONAL_COMPONENT_
            # REQUIRED when the WSL optional component is not installed
            # (hit 2026-12-01). Git Bash needs no WSL.
            # -p selects the 15pt profile (125% of the 12pt default).
            Install-MpMixManagerZoomProfile -AppDir $Dir
            if ($quiet) {
                $wtArgs = "--title `"MP Mix Archive Manager`" -p `"MP Mix Archive Manager`" `"$Bash`" -c `"cd '$UnixDir' && ./scripts/Mix_Archive_Manager.sh`""
                if ($fullscreen) { $wtArgs = "-F " + $wtArgs }
                # -w -1 always opens a new Terminal *window*. Without it the
                # windowing behaviour comes from settings.json, so on a machine
                # set to "useExisting" a launch can become a tab in whichever
                # Terminal window is already open. The manager then shares its
                # lifetime with an unrelated session: closing that window
                # takes the menu with it, with nothing logged, which looks
                # exactly like the program closing by itself.
                $wtArgs = "-w -1 " + $wtArgs
                Start-Process -FilePath $Wt -WorkingDirectory $Dir -ArgumentList $wtArgs | Out-Null
            } else {
                # -w -1 as in the quiet branch. It pins "new window" instead of
                # inheriting the windowingBehaviour setting, so the manager
                # never shares its lifetime with an unrelated Terminal session.
                if ($fullscreen) {
                    & $Wt -w -1 -F --title "MP Mix Archive Manager" -p "MP Mix Archive Manager" "$Bash" -c "cd '$UnixDir' && ./scripts/Mix_Archive_Manager.sh"
                } else {
                    & $Wt -w -1 --title "MP Mix Archive Manager" -p "MP Mix Archive Manager" "$Bash" -c "cd '$UnixDir' && ./scripts/Mix_Archive_Manager.sh"
                }
            }
        } elseif ($quiet) {
            if ($fullscreen) {
                Start-Process -FilePath $Bash -WorkingDirectory $Dir -ArgumentList "`"$UnixDir/scripts/Mix_Archive_Manager.sh`"" -WindowStyle Maximized | Out-Null
            } else {
                Start-Process -FilePath $Bash -WorkingDirectory $Dir -ArgumentList "`"$UnixDir/scripts/Mix_Archive_Manager.sh`"" | Out-Null
            }
        } else {
            & $Bash "$UnixDir/scripts/Mix_Archive_Manager.sh" @args
        }
    } elseif (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
        $WslDir = (wsl.exe wslpath -a $UnixDir).Trim()
        if ($quiet) {
            Start-Process -FilePath "wsl.exe" -WorkingDirectory $Dir -ArgumentList "bash -c `"cd '$WslDir' && ./scripts/Mix_Archive_Manager.sh`"" | Out-Null
        } else {
            & wsl.exe bash -c "cd '$WslDir' && ./scripts/Mix_Archive_Manager.sh"
        }
    } else {
        $message = @"
MP Mix Manager needs Git for Windows (Git Bash) or WSL2 to start.

Nothing was installed with this copy, so the launcher cannot find bash.exe.
Launch again and accept the install prompt when winget is available, or run:

  winget install --id Git.Git -e --source winget --scope user
  winget install --id Python.Python.3.12 -e --source winget --scope user

Git for Windows is also at https://git-scm.com/download/win

After installing, launch MP Mix Manager again. A new window picks up
the user-scope Git and Python folders without a sign-out.
"@
        Show-MpBlockedLaunch $message
    }
} catch {
    Show-MpBlockedLaunch "[ERROR] $_"
}
