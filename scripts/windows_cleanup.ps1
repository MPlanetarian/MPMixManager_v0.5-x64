<#
.SYNOPSIS
    Safe Windows 10/11 cleanup operations for MP Mix Manager.

.DESCRIPTION
    The Windows maintenance page never removes a user file. Every action below
    works from an allow-list of caches, stale temporary files and diagnostic
    history that Windows (or MP Mix Manager) regenerates:

        MpCache      MP Mix Manager caches, MP_Error.log and history logs
        Temp         stale %TEMP%, LocalAppData\Temp and Windows\Temp entries
        Wer          Windows Error Reporting ReportArchive / ReportQueue
        Thumbnails   Explorer thumbnail and icon cache databases
        CrashDumps   stale user crash dumps
        RecycleBin   the current user's Recycle Bin on the system drive
        Trim         Optimize-Volume on the system drive
        DiskCleanup  open Microsoft's cleanmgr and let the user choose

    Locked files are skipped, reparses (junctions/symlinks) are never followed,
    and only items older than -OlderThanHours are touched by the temp, WER and
    crash-dump actions. Music, mixes, playlists, settings, themes, config.env
    and mix archives are not in any allow-list and are never deleted.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('MpCache', 'Temp', 'Wer', 'Thumbnails', 'CrashDumps', 'RecycleBin', 'Trim', 'DiskCleanup')]
    [string]$Action,

    [ValidateRange(0, 8760)]
    [int]$OlderThanHours = 24,

    # The manager passes these explicitly. Git Bash and WSL both have a
    # different HOME from the Windows profile, and WSL's install tree is not
    # visible through a plain Windows path, so the caller converts them.
    [string]$ConfigDir,
    [string]$InstallRoot,
    [string]$CacheDir,
    [string]$MpCacheDir,

    [switch]$DryRun
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

$script:MpRemoved = 0
$script:MpSkipped = 0
$script:MpBytes = 0

function Format-MpBytes {
    param([double]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
    return ('{0:N0} B' -f $Bytes)
}

# Remove one already-enumerated file or directory. A reparse point is skipped:
# following a junction under %TEMP% could otherwise delete its target. A real
# directory is walked bottom-up so a junction inside it is refused too.
function Remove-MpItem {
    param([System.IO.FileSystemInfo]$Item)

    if ($null -eq $Item) { return }

    try {
        if (($Item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            $script:MpSkipped++
            return
        }
    } catch {
        $script:MpSkipped++
        return
    }

    if ($Item -is [System.IO.DirectoryInfo]) {
        if ($DryRun) { $script:MpRemoved++; return }
        if (Remove-MpDirectoryTree -Directory $Item) {
            $script:MpRemoved++
        } else {
            $script:MpSkipped++
        }
        return
    }

    $bytes = 0
    try { $bytes = [double]$Item.Length } catch { $bytes = 0 }

    if ($DryRun) {
        $script:MpRemoved++
        $script:MpBytes += $bytes
        return
    }

    try {
        Remove-Item -LiteralPath $Item.FullName -Force -ErrorAction Stop
        $script:MpRemoved++
        $script:MpBytes += $bytes
    } catch {
        # The file is open in another process, owned by someone else, or a
        # directory whose child locked itself. Leave it alone and keep going.
        $script:MpSkipped++
    }
}

# Delete a directory without ever traversing a junction or symlink. Windows
# PowerShell's Remove-Item -Recurse can follow a reparse point inside the tree,
# so this walks the entries itself and refuses any reparse child.
function Remove-MpDirectoryTree {
    param([System.IO.DirectoryInfo]$Directory)

    $children = @()
    try { $children = [System.IO.Directory]::GetFileSystemEntries($Directory.FullName) } catch { return $false }

    $allGone = $true
    foreach ($child in $children) {
        $attrs = $null
        try { $attrs = [System.IO.File]::GetAttributes($child) } catch { $allGone = $false; continue }
        if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
            $script:MpSkipped++
            $allGone = $false
            continue
        }
        if (($attrs -band [System.IO.FileAttributes]::Directory) -ne 0) {
            if (Remove-MpDirectoryTree -Directory ([System.IO.DirectoryInfo]::new($child))) {
                $script:MpRemoved++
            } else {
                $allGone = $false
            }
            continue
        }
        try {
            $length = 0
            try { $length = [double]([System.IO.FileInfo]::new($child).Length) } catch { $length = 0 }
            [System.IO.File]::Delete($child)
            $script:MpRemoved++
            $script:MpBytes += $length
        } catch {
            $script:MpSkipped++
            $allGone = $false
        }
    }

    if (-not $allGone) { return $false }
    try {
        [System.IO.Directory]::Delete($Directory.FullName, $false)
        return $true
    } catch {
        return $false
    }
}

function Remove-MpTarget {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -ne $item) { Remove-MpItem -Item $item }
}

function Clear-MpStaleChildren {
    param(
        [string]$Path,
        [int]$Hours
    )
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return }
    $cutoff = (Get-Date).AddHours(-[Math]::Abs($Hours))
    Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $old = $false
        try { $old = ($_.LastWriteTime -lt $cutoff) } catch { $old = $false }
        if ($old) { Remove-MpItem -Item $_ }
    }
}

function Clear-MpCacheHistory {
    $userProfile = [Environment]::GetFolderPath('UserProfile')
    $config = if (-not [string]::IsNullOrWhiteSpace($ConfigDir)) {
        $ConfigDir
    } else {
        Join-Path $userProfile '.config\mix-manager'
    }
    $root = if (-not [string]::IsNullOrWhiteSpace($InstallRoot)) {
        $InstallRoot
    } else {
        Split-Path -Parent $PSScriptRoot
    }
    if ([string]::IsNullOrWhiteSpace($InstallRoot) -and (Split-Path -Leaf $PSScriptRoot) -ne 'scripts') {
        $root = $PSScriptRoot
    }

    # Exact cache/state files. Settings (theme, eq, playlists, config.env),
    # playback resume and window geometry are deliberately absent.
    $configFiles = @(
        'archive_scan_cache.json',
        'header_cache.env',
        '.header_refresh_stamp',
        'boot_epoch.cache',
        'web_companion_frame_cache.json',
        'perf_display.cache',
        'perf_display.stamp',
        's4_conn.cache',
        'screen_layout.cache',
        'track_durations.json',
        'menu_timing.log',
        'MP_Error.log',
        'user_activity.jsonl'
    )
    foreach ($name in $configFiles) {
        Remove-MpTarget -Path (Join-Path $config $name)
    }

    # Diagnostic logs only. A *.json in this directory is state or settings,
    # so it is never matched by this filter.
    if (Test-Path -LiteralPath $config -PathType Container) {
        Get-ChildItem -LiteralPath $config -File -Filter '*.log' -Force -ErrorAction SilentlyContinue |
            ForEach-Object { Remove-MpItem -Item $_ }
    }

    # The manager also caches derived data under ~/.cache (the loader video
    # and the Traktor history copy). Those are regenerable; clear their
    # contents, never the directory itself.
    foreach ($cacheDir in @($CacheDir, $MpCacheDir)) {
        if ([string]::IsNullOrWhiteSpace($cacheDir)) { continue }
        if (-not (Test-Path -LiteralPath $cacheDir -PathType Container)) { continue }
        Get-ChildItem -LiteralPath $cacheDir -Force -ErrorAction SilentlyContinue |
            ForEach-Object { Remove-MpItem -Item $_ }
    }

    # The manager keeps its own error, reporter and monitor history beside the
    # install. Clear those and the log/history files in its log directories.
    foreach ($name in @('MP_Error.log', 'MP_Reporter_Email.log', 'running_history.log')) {
        Remove-MpTarget -Path (Join-Path $root $name)
    }
    foreach ($dirName in @('logs', 'IMPORT_LOGS', 'BACKUP_LOGS', 'VERIFY_LOGS')) {
        $dir = Join-Path $root $dirName
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
        foreach ($pattern in @('*.log', '*.jsonl')) {
            Get-ChildItem -LiteralPath $dir -File -Filter $pattern -Force -ErrorAction SilentlyContinue |
                ForEach-Object { Remove-MpItem -Item $_ }
        }
    }
}

function Clear-MpTemp {
    $targets = @()
    if ($env:TEMP) { $targets += $env:TEMP }
    if ($env:LOCALAPPDATA) { $targets += (Join-Path $env:LOCALAPPDATA 'Temp') }
    if ($env:SystemRoot) { $targets += (Join-Path $env:SystemRoot 'Temp') }
    foreach ($dir in ($targets | Select-Object -Unique)) {
        Clear-MpStaleChildren -Path $dir -Hours $OlderThanHours
    }
}

function Clear-MpWer {
    $targets = @()
    if ($env:LOCALAPPDATA) {
        $targets += (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER\ReportArchive')
        $targets += (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER\ReportQueue')
    }
    if ($env:ProgramData) {
        $targets += (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive')
        $targets += (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue')
        $targets += (Join-Path $env:ProgramData 'Microsoft\Windows\WER\Temp')
    }
    foreach ($dir in ($targets | Select-Object -Unique)) {
        Clear-MpStaleChildren -Path $dir -Hours $OlderThanHours
    }
}

function Clear-MpThumbnails {
    if (-not $env:LOCALAPPDATA) { return }
    $explorer = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer'
    if (-not (Test-Path -LiteralPath $explorer -PathType Container)) { return }
    foreach ($pattern in @('thumbcache_*.db', 'iconcache_*.db', 'thumbcache_*.db.tmp')) {
        Get-ChildItem -LiteralPath $explorer -File -Filter $pattern -Force -ErrorAction SilentlyContinue |
            ForEach-Object { Remove-MpItem -Item $_ }
    }
}

function Clear-MpCrashDumps {
    if (-not $env:LOCALAPPDATA) { return }
    $dumps = Join-Path $env:LOCALAPPDATA 'CrashDumps'
    Clear-MpStaleChildren -Path $dumps -Hours $OlderThanHours
}

function Clear-MpRecycleBin {
    $drive = $env:SystemDrive
    if ([string]::IsNullOrWhiteSpace($drive)) { $drive = 'C:' }
    $letter = $drive.TrimEnd(':')
    if ($DryRun) {
        Write-Output ("Would empty the Recycle Bin for {0}." -f $drive)
        return
    }
    try {
        Clear-RecycleBin -DriveLetter $letter -Force -ErrorAction Stop
        Write-Output ("Recycle Bin emptied for {0}." -f $drive)
    } catch {
        Write-Output ("Recycle Bin for {0} could not be emptied; it may already be empty or in use." -f $drive)
    }
}

function Optimize-MpSystemDrive {
    $drive = $env:SystemDrive
    if ([string]::IsNullOrWhiteSpace($drive)) { $drive = 'C:' }
    $letter = $drive.TrimEnd(':')
    if ($DryRun) {
        Write-Output ("Would run Optimize-Volume on {0}." -f $drive)
        return
    }
    try {
        $output = Optimize-Volume -DriveLetter $letter -Verbose 2>&1 | Out-String
        if ($output.Trim()) { Write-Output $output.Trim() }
    } catch {
        Write-Output ("Optimize-Volume on {0} failed or needs administrator rights." -f $drive)
    }
}

function Open-MpDiskCleanup {
    $cleanmgr = Join-Path $env:SystemRoot 'System32\cleanmgr.exe'
    if (-not (Test-Path -LiteralPath $cleanmgr)) {
        Write-Output 'Windows Disk Cleanup (cleanmgr.exe) was not found.'
        return
    }
    $drive = $env:SystemDrive
    if ([string]::IsNullOrWhiteSpace($drive)) { $drive = 'C:' }
    if ($DryRun) {
        Write-Output ("Would open Windows Disk Cleanup for {0}." -f $drive)
        return
    }
    try {
        Start-Process -FilePath $cleanmgr -ArgumentList ('/d ' + $drive.TrimEnd(':')) -ErrorAction Stop
        Write-Output ("Windows Disk Cleanup opened for {0}. Choose what Windows may remove there." -f $drive)
    } catch {
        Write-Output 'Windows Disk Cleanup could not be opened.'
    }
}

switch ($Action) {
    'MpCache'     { Clear-MpCacheHistory }
    'Temp'        { Clear-MpTemp }
    'Wer'         { Clear-MpWer }
    'Thumbnails'  { Clear-MpThumbnails }
    'CrashDumps'  { Clear-MpCrashDumps }
    'RecycleBin'  { Clear-MpRecycleBin }
    'Trim'        { Optimize-MpSystemDrive }
    'DiskCleanup' { Open-MpDiskCleanup }
}

if ($Action -in @('MpCache', 'Temp', 'Wer', 'Thumbnails', 'CrashDumps')) {
    $prefix = if ($DryRun) { 'Dry run' } else { 'Cleanup' }
    Write-Output ("{0}: removed {1} item(s), {2}; skipped {3} locked/protected." -f `
        $prefix, $script:MpRemoved, (Format-MpBytes $script:MpBytes), $script:MpSkipped)
}
if ($DryRun) {
    Write-Output 'Dry run: nothing was deleted.'
}

exit 0
