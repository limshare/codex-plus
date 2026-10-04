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
$allProcesses = @(Get-CimInstance Win32_Process)
$ownedProcessIds = [Collections.Generic.HashSet[int]]::new()
foreach ($browser in $browsers) { [void]$ownedProcessIds.Add([int]$browser.ProcessId) }
do {
    $previousCount = $ownedProcessIds.Count
    foreach ($process in $allProcesses) {
        if ($ownedProcessIds.Contains([int]$process.ParentProcessId)) {
            [void]$ownedProcessIds.Add([int]$process.ProcessId)
        }
    }
} while ($ownedProcessIds.Count -gt $previousCount)

function Test-AgentProcessAlive {
    param([int]$ProcessId)
    $process = $null
    try {
        $process = [Diagnostics.Process]::GetProcessById($ProcessId)
        return -not $process.HasExited
    } catch [ArgumentException] {
        # CIM may retain a process record briefly after Windows has removed
        # the executable process. The Process API is authoritative here.
        return $false
    } finally {
        if ($process) { $process.Dispose() }
    }
}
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
for ($attempt=0; $attempt -lt 90; $attempt++) {
    $remaining = @($ownedProcessIds | Where-Object { Test-AgentProcessAlive -ProcessId $_ })
    $listener = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
        Where-Object { $ownedProcessIds.Contains([int]$_.OwningProcess) })
    if ($remaining.Count -eq 0 -and $listener.Count -eq 0) {
        Write-Output 'Agent browser and process tree closed gracefully.'
        return
    }
    Start-Sleep -Milliseconds 500
}
throw "Agent process tree or debug port remains open for port $Port; no forced termination was attempted."
