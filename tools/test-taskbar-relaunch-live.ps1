param(
    [Parameter(Mandatory)][string]$ManagerKey,
    [Parameter(Mandatory)][int]$Port
)
$ErrorActionPreference = 'Stop'
$testKey = $ManagerKey
$testPort = $Port
if ($testKey -notmatch '^codex-agent-[a-f0-9]{32}$') { throw 'Use a disposable agent manager only.' }
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain
$status = Send-CodexPlusManagerCommand -ManagerKey $testKey -Command @{action='status'}
if ($status.manager_key -ne $testKey) { throw 'Manager identity mismatch.' }
$instance = @($status.instances | Where-Object { $_.launcher_key -eq $testKey -and $_.port -eq $testPort })
if ($instance.Count -ne 1) { throw 'Agent instance not found.' }
$instance = $instance[0]
$expectedProfile = Join-Path $env:LOCALAPPDATA "Codex Plus\profile\agent-$testKey"
if ($instance.user_data_dir -ne $expectedProfile) { throw 'Agent profile mismatch.' }
$targets = Invoke-RestMethod -Uri "http://127.0.0.1:$testPort/json/list" -UseBasicParsing
$target = @($targets | Where-Object { $_.url -eq 'app://-/index.html' })[0]
if (-not $target) { throw 'Main agent renderer unavailable.' }
$nativeHandles = @()
try {
    foreach ($case in @(@{working=$true; unread=2}, @{working=$false; unread=2}, @{working=$true; unread=0}, @{working=$false; unread=0}, @{working=$true; unread=99}, @{working=$false; unread=99})) {
        $working = $case.working
        $response = Send-CodexPlusManagerCommand -ManagerKey $testKey -Command @{
            action='report-taskbar-state'; launcher_key=$testKey; target_id=$target.id
            needs_input=$false; needs_input_count=0; working=$working; working_count=[int]$working
            unread=($case.unread -gt 0); unread_count=$case.unread
        }
        if (-not $response.ok) { throw 'Agent report rejected.' }
        $next = Send-CodexPlusManagerCommand -ManagerKey $testKey -Command @{action='status'}
        $nextInstance = $next.instances[0]
        $expectedState = if ($working) { 'agent-working' } else { 'agent' }
        $rows = @(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'get-taskbar-window-properties.ps1') -BrowserProcessId $nextInstance.process_ids[0])
        if ($LASTEXITCODE -ne 0) { throw 'Property read failed.' }
        $windows = @($rows | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.visible -and $_.owner -eq 0 })
        if ($windows.Count -eq 0) { throw 'No test application window.' }
        foreach ($window in $windows) {
            $key = [string]$window.hwnd
            if ($nextInstance.taskbar_window_states.$key -ne $expectedState) { throw 'Native taskbar state mismatch.' }
            $expectedOverlay = if ($working) { 'working-unread-' + $case.unread } elseif ($case.unread -gt 0) { 'unread-' + $case.unread } else { 'clear' }
            if ($nextInstance.taskbar_window_states.('overlay:' + $key) -ne $expectedOverlay) { throw 'Working/unread overlay transition mismatch.' }
            $properties = $window.properties
            $fmt = '9f4c2855-9f79-4b39-a8d0-e1d42de1d5f3:'
            if ($properties.($fmt+'5') -ne 'OpenAI.Codex.Plus' -or $properties.($fmt+'4') -ne 'Codex Plus' -or
                $properties.($fmt+'2') -notlike '*launch-codex-plus.vbs*') { throw 'Incomplete relaunch identity.' }
            $resource = $properties.($fmt+'3')
            if (-not (Test-Path -LiteralPath ($resource -replace ',0$',''))) { throw 'Icon resource missing.' }
            Get-CodexPlusAgentTaskbarIconHandle -InitializeOnly | Out-Null
            $largeIcon = [int64][CodexPlusNativeTaskbarIcon]::GetWindowIcon([IntPtr]$window.hwnd,$true)
            $nativeHandles += $largeIcon
            [ordered]@{state=$expectedState; overlay=$expectedOverlay; hwnd=$window.hwnd; large_icon=$largeIcon; relaunch_properties_verified=$true; icon_resource=$resource} | ConvertTo-Json -Compress
        }
    }
    if (@($nativeHandles | Select-Object -Unique).Count -ne 1) {
        throw 'Working/idle transitions must preserve the main icon; only the overlay changes.'
    }
} finally {
    Send-CodexPlusManagerCommand -ManagerKey $testKey -Command @{
        action='report-taskbar-state'; launcher_key=$testKey; target_id=$target.id
        needs_input=[bool]$instance.taskbar_needs_input; needs_input_count=[int]$instance.taskbar_needs_input_count
        working=[bool]$instance.taskbar_working; working_count=[int]$instance.taskbar_working_count
        unread=[bool]$instance.taskbar_unread; unread_count=[int]$instance.taskbar_unread_count
    } | Out-Null
}
