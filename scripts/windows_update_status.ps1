# Ask Windows Update for the current result and print one token:
#   reboot | pending:N | current | error
# Search() is the check. The manager shows "Checking" only while this runs.
$ErrorActionPreference = 'SilentlyContinue'
$rebootKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired',
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
)
foreach ($key in $rebootKeys) {
    if (Test-Path -LiteralPath $key) {
        Write-Output 'reboot'
        exit 0
    }
}
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $result = $searcher.Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
    $count = 0
    if ($null -ne $result -and $null -ne $result.Updates) {
        $count = @($result.Updates).Count
    }
    if ($count -gt 0) {
        Write-Output ("pending:" + $count)
    } else {
        Write-Output 'current'
    }
} catch {
    Write-Output 'error'
}
exit 0
