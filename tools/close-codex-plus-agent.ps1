param(
    [Parameter(Mandatory)][string]$ManagerKey,
    [Parameter(Mandatory)][int]$Port,
    [Parameter(Mandatory)][string]$UserDataDirectory
)
$ErrorActionPreference = 'Stop'
if ($ManagerKey -notmatch '^codex-agent-[a-f0-9]{32}$') { throw 'An exact agent manager key is required.' }
$expected = Join-Path $env:LOCALAPPDATA "Codex Plus\profile\agent-$ManagerKey"
if ([IO.Path]::GetFullPath($UserDataDirectory) -ne [IO.Path]::GetFullPath($expected)) { throw 'Agent profile identity mismatch.' }
$requestedIdentity = @{ ManagerKey=$ManagerKey; Port=$Port; UserDataDirectory=$UserDataDirectory }
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'patch.ps1') -SkipMain
$ManagerKey = $requestedIdentity.ManagerKey
$Port = $requestedIdentity.Port
$UserDataDirectory = $requestedIdentity.UserDataDirectory
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class CodexPlusAgentClose {
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd, int command);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);
}
'@
$browsers = @(Get-CimInstance Win32_Process | Where-Object {
    $_.Name -eq 'ChatGPT.exe' -and $_.CommandLine -notmatch '--type=' -and
    (Get-CodexProcessUserDataDirectory -Process $_) -eq (Normalize-CodexPlusMatchPath -Path $UserDataDirectory) -and
    (Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port)
})
foreach ($browser in $browsers) {
    foreach ($handle in @(Get-CodexTopLevelWindowHandles -ProcessId $browser.ProcessId)) {
        $title = Get-CodexNativeWindowTitle -WindowHandle $handle
        if ($title -notmatch '^\d+\.' -and $title -notmatch 'Codex') { continue }
        $ownerId = [uint32]0
        [void][CodexPlusAgentClose]::GetWindowThreadProcessId($handle, [ref]$ownerId)
        if ($ownerId -ne $browser.ProcessId) { throw 'Window owner changed.' }
        [void][CodexPlusAgentClose]::ShowWindow($handle, 9)
        [void][CodexPlusAgentClose]::PostMessage($handle, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    }
}
for ($attempt=0; $attempt -lt 20; $attempt++) {
    $remaining = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'ChatGPT.exe' -and $_.CommandLine -like "*$UserDataDirectory*" })
    if ($remaining.Count -eq 0) { Write-Output 'Agent browser and renderers closed gracefully.'; return }
    Start-Sleep -Milliseconds 500
}
throw 'Agent process remains open; no forced termination was attempted.'
