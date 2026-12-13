# ==============================================================================
# windows_screen_geometry.ps1 - monitor geometry for the CLI menu layout
#
# Used by Mix_Archive_Manager.sh on Windows where xrandr / kscreen-doctor do
# not exist. Outputs one "width height" line per display for -Mode monitors,
# the manager window's client pixels for -Mode pixels, or moves the manager
# window onto the requested rectangle for -Mode span.
# ==============================================================================
param(
    [ValidateSet("monitors", "pixels", "span")]
    [string]$Mode = "monitors",
    [int]$X = 0,
    [int]$Y = 0,
    [int]$Width = 0,
    [int]$Height = 0,
    [string]$Title = "MP Mix Archive Manager"
)

$ErrorActionPreference = "SilentlyContinue"

Add-Type @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public struct MpRect { public int Left, Top, Right, Bottom; }
public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
public static class MpScreenWin {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out MpRect rect);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextLength(IntPtr hWnd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int maxCount);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc callback, IntPtr lParam);

    public static List<IntPtr> Matches = new List<IntPtr>();

    public static void CollectByTitle(string title) {
        Matches.Clear();
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
            if (!IsWindowVisible(hWnd)) { return true; }
            int len = GetWindowTextLength(hWnd);
            if (len <= 0) { return true; }
            StringBuilder sb = new StringBuilder(len + 1);
            GetWindowText(hWnd, sb, len + 1);
            if (sb.ToString().IndexOf(title, StringComparison.OrdinalIgnoreCase) >= 0) {
                Matches.Add(hWnd);
            }
            return true;
        }, IntPtr.Zero);
    }
}
"@

# Keep monitor bounds and window rectangles in the same physical-pixel space.
[MpScreenWin]::SetProcessDPIAware() | Out-Null

if ($Mode -eq "monitors") {
    Add-Type -AssemblyName System.Windows.Forms
    # One physical display is one line. A repeated bounds rectangle used to
    # be counted again, and the menu then swapped between dual and triple.
    $seen = @{}
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens) {
        $b = $screen.Bounds
        if ($b.Width -le 0 -or $b.Height -le 0) { continue }
        $key = "{0},{1},{2},{3}" -f [int]$b.X, [int]$b.Y, [int]$b.Width, [int]$b.Height
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        "{0} {1} {2} {3}" -f [int]$b.Width, [int]$b.Height, [int]$b.X, [int]$b.Y
    }
    exit 0
}

function Get-MpRectSize {
    param([IntPtr]$Handle)
    if ($Handle -eq [IntPtr]::Zero) { return $null }
    $rect = New-Object MpRect
    if (-not [MpScreenWin]::GetWindowRect($Handle, [ref]$rect)) { return $null }
    $w = [int]$rect.Right - [int]$rect.Left
    $h = [int]$rect.Bottom - [int]$rect.Top
    if ($w -lt 200 -or $h -lt 100) { return $null }
    return @($Handle, [int]$rect.Left, [int]$rect.Top, $w, $h)
}

function Get-MpTargetWindow {
    # Every visible window whose title contains the manager name. Z-order is
    # not stable, so the foreground match wins and otherwise the top-left
    # match wins. Another app's window is never measured: that made a
    # one-screen console look as wide as whatever was in front of it.
    [MpScreenWin]::CollectByTitle($Title)
    $fg = [MpScreenWin]::GetForegroundWindow()
    $chosen = $null
    foreach ($handle in [MpScreenWin]::Matches) {
        $hit = Get-MpRectSize $handle
        if (-not $hit) { continue }
        if ($handle -eq $fg) { return $hit }
        if (-not $chosen) { $chosen = $hit; continue }
        $leftOf = [int]$hit[1] -lt [int]$chosen[1]
        $sameLeftHigher = ([int]$hit[1] -eq [int]$chosen[1]) -and ([int]$hit[2] -lt [int]$chosen[2])
        if ($leftOf -or $sameLeftHigher) { $chosen = $hit }
    }
    if ($chosen) { return $chosen }
    $console = [MpScreenWin]::GetConsoleWindow()
    if ($console -ne [IntPtr]::Zero -and [MpScreenWin]::IsWindowVisible($console)) {
        $hit = Get-MpRectSize $console
        if ($hit) { return $hit }
    }
    return @()
}

$target = Get-MpTargetWindow
if ($target.Count -lt 1) { exit 1 }

if ($Mode -eq "pixels") {
    # width height x y, so the menu can see which displays the window covers.
    "{0} {1} {2} {3}" -f $target[3], $target[4], $target[1], $target[2]
    exit 0
}

if ($Width -le 0 -or $Height -le 0) { exit 1 }
$flags = 0x0040  # SWP_SHOWWINDOW
if ([MpScreenWin]::SetWindowPos($target[0], [IntPtr]::Zero, $X, $Y, $Width, $Height, $flags)) {
    exit 0
}
exit 1
