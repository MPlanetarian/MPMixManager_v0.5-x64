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
    [int]$Width = 0,
    [int]$Height = 0,
    [string]$Title = "MP Mix Archive Manager"
)

$ErrorActionPreference = "SilentlyContinue"

Add-Type @"
using System;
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

    public static IntPtr FindWindowByTitle(string title) {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
            if (!IsWindowVisible(hWnd)) { return true; }
            int len = GetWindowTextLength(hWnd);
            if (len <= 0) { return true; }
            StringBuilder sb = new StringBuilder(len + 1);
            GetWindowText(hWnd, sb, len + 1);
            if (sb.ToString().IndexOf(title, StringComparison.OrdinalIgnoreCase) >= 0) {
                found = hWnd;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
"@

# Keep monitor bounds and window rectangles in the same physical-pixel space.
[MpScreenWin]::SetProcessDPIAware() | Out-Null

if ($Mode -eq "monitors") {
    Add-Type -AssemblyName System.Windows.Forms
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens) {
        $b = $screen.Bounds
        if ($b.Width -gt 0 -and $b.Height -gt 0) {
            "{0} {1}" -f $b.Width, $b.Height
        }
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
    return @($Handle, $w, $h)
}

function Get-MpTargetWindow {
    # Find the manager window by title across every visible top-level window.
    # Get-Process only exposes one main window per process, so a Windows
    # Terminal window that is not foreground (or a second Terminal window) was
    # invisible to the old probe.
    $handle = [MpScreenWin]::FindWindowByTitle($Title)
    $hit = Get-MpRectSize $handle
    if ($hit) { return $hit }
    # Fallbacks for a console whose title has not been set yet (or an app that
    # renamed itself): the real console window, then the foreground window.
    foreach ($fallback in @([MpScreenWin]::GetConsoleWindow(), [MpScreenWin]::GetForegroundWindow())) {
        $hit = Get-MpRectSize $fallback
        if ($hit) { return $hit }
    }
    return @()
}

$target = Get-MpTargetWindow
if ($target.Count -lt 1) { exit 1 }

if ($Mode -eq "pixels") {
    "{0} {1}" -f $target[1], $target[2]
    exit 0
}

if ($Width -le 0 -or $Height -le 0) { exit 1 }
$flags = 0x0040  # SWP_SHOWWINDOW
if ([MpScreenWin]::SetWindowPos($target[0], [IntPtr]::Zero, 0, 0, $Width, $Height, $flags)) {
    exit 0
}
exit 1
