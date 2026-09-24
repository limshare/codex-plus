param(
    [Parameter(Mandatory)][string]$ManagerKey,
    [Parameter(Mandatory)][int]$Port,
    [Parameter(Mandatory)][string]$UserDataDirectory
)
$ErrorActionPreference = 'Stop'
$requestedIdentity = @{ ManagerKey=$ManagerKey; Port=$Port; UserDataDirectory=$UserDataDirectory }
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain
$ManagerKey = $requestedIdentity.ManagerKey
$Port = $requestedIdentity.Port
$UserDataDirectory = $requestedIdentity.UserDataDirectory
if ($ManagerKey -notmatch '^codex-agent-[a-f0-9]{32}$' -or
    $UserDataDirectory -ne (Join-Path $env:LOCALAPPDATA "Codex Plus\profile\agent-$ManagerKey")) { throw 'Only an exact isolated agent identity is allowed.' }
$browser = @(Get-CimInstance Win32_Process | Where-Object {
    $_.Name -eq 'ChatGPT.exe' -and $_.CommandLine -notmatch '--type=' -and
    (Get-CodexProcessUserDataDirectory -Process $_) -eq (Normalize-CodexPlusMatchPath -Path $UserDataDirectory) -and
    (Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Port)
})
if ($browser.Count -ne 1) { throw 'Expected exactly one isolated agent browser.' }
$target = @(Get-CodexDevToolsTargets -Port $Port | Where-Object { $_.type -eq 'page' -and $_.url -eq 'app://-/index.html' })
if ($target.Count -ne 1) { throw 'Expected exactly one main app renderer.' }
$targetId = [string]$target[0].id
function Evaluate([string]$Expression) {
    $json = & (Join-Path $repoRoot 'tools/invoke-codex-devtools.ps1') -Port $Port -Id $targetId -Expression $Expression
    $result = ($json | Out-String) | ConvertFrom-Json
    if ($result.result.exceptionDetails) { throw ($result.result.exceptionDetails | ConvertTo-Json -Depth 8) }
    return $result.result.result.value
}
function Status { return Send-CodexPlusManagerCommand -ManagerKey $ManagerKey -Command @{action='status'} }
function Report([bool]$NeedsInput) {
    $response = Send-CodexPlusManagerCommand -ManagerKey $ManagerKey -Command @{
        action='report-taskbar-state'; launcher_key=$ManagerKey; target_id=$targetId
        needs_input=$NeedsInput; needs_input_count=if ($NeedsInput) { 1 } else { 0 }
    }
    if (-not $response.ok) { throw ($response | ConvertTo-Json) }
}
function AwaitState([bool]$Expected) {
    for ($attempt=0; $attempt -lt 20; $attempt++) {
        $status = Status
        if ([bool]$status.instances[0].taskbar_needs_input -eq $Expected) { return $status }
        Start-Sleep -Milliseconds 150
    }
    throw "Expected taskbar needs-input=$Expected"
}
Get-CodexPlusAgentTaskbarIconHandle -InitializeOnly | Out-Null
$handles = @(Get-CodexVisibleWindowHandles -ProcessId $browser[0].ProcessId)
if ($handles.Count -eq 0) { throw 'Minimized app windows were excluded from taskbar reconciliation.' }
foreach ($handle in $handles) {
    if (-not [CodexPlusNativeWindows]::IsWindowMinimized($handle)) { throw 'Expected minimized verification windows.' }
    foreach ($large in @($false,$true)) {
        $nativeIcon = [Drawing.Icon]::FromHandle([CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle,$large))
        $expectedSize = [CodexPlusNativeTaskbarIcon]::GetWindowIconSize($handle,$large)
        if ($nativeIcon.Width -ne $expectedSize -or $nativeIcon.Height -ne $expectedSize) {
            throw "Incorrect native icon size: expected $expectedSize, got $($nativeIcon.Size)"
        }
    }
}
$initialCount = Evaluate 'window.__CODEX_PLUS_SIDEBAR_PAGING.getTaskbarNeedsInputCount()'
if ($initialCount -ne 0) { throw 'This fixture requires an idle isolated profile.' }
$before = Status
$initialReports = [int]$before.event_counters.'taskbar-state-reported'
try {
    Report $false
    $baseIcons = @{}
    foreach ($handle in $handles) { $baseIcons[[string]$handle] = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle) }
    Report $true
    $null = AwaitState $true
    $questionIcons = @{}
    foreach ($handle in $handles) {
        $icon = [CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle)
        if ($icon -eq [IntPtr]::Zero -or $icon -eq $baseIcons[[string]$handle]) { throw 'Needs-input must replace the taskbar icon with its custom badge artwork.' }
        $badgeBitmap = [Drawing.Icon]::FromHandle($icon).ToBitmap()
        try {
            $bluePixels = 0
            for ($y=0; $y -lt [int]($badgeBitmap.Height * 0.34); $y++) {
                for ($x=0; $x -lt [int]($badgeBitmap.Width * 0.34); $x++) {
                    $pixel = $badgeBitmap.GetPixel($x,$y)
                    if ($pixel.B -gt $pixel.R + 60 -and $pixel.A -gt 128) { $bluePixels++ }
                }
            }
            if ($bluePixels -lt 8) { throw 'The custom question badge is missing from the upper-left icon corner.' }
        } finally { $badgeBitmap.Dispose() }
        $questionIcons[[string]$handle] = $icon
    }
    $onState = Status
    foreach ($handle in $handles) {
        if ($onState.instances[0].taskbar_window_states.([string]$handle) -ne 'agent-needs-input') { throw 'The native overlay was not acknowledged for a minimized window.' }
    }
    # Reproduce Electron replacing the native icon while the logical state is unchanged.
    $handle = $handles[0]
    [void][CodexPlusNativeTaskbarIcon]::SetWindowIcon($handle, [CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle,$false))
    Report $true
    if ([CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle) -ne $questionIcons[[string]$handle]) { throw 'Overwritten native icon was not repaired.' }
    Report $false
    foreach ($handle in $handles) {
        if ([CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle) -ne $baseIcons[[string]$handle]) { throw 'Resolving the request did not restore the icon.' }
    }
    # Emit the same change event as sidebar reconciliation, using a DOM fixture
    # only in this disposable profile. No direct icon/native call in the push path.
    $null = Evaluate "(() => { const row=document.createElement('div'); row.id='codex-plus-taskbar-test'; row.setAttribute('data-codex-plus-thread-needs-input','true'); row.setAttribute('data-codex-plus-thread-id','taskbar-test'); document.body.appendChild(row); window.dispatchEvent(new CustomEvent('codex-plus-taskbar-state')); return window.__CODEX_PLUS_SIDEBAR_PAGING.getTaskbarNeedsInputCount(); })()"
    $pushed = AwaitState $true
    if ([int]$pushed.event_counters.'taskbar-state-reported' -le $initialReports) { throw 'State changed without receiving a CDP binding report.' }
    foreach ($handle in $handles) {
        if ([CodexPlusNativeTaskbarIcon]::GetWindowIcon($handle) -ne $questionIcons[[string]$handle]) { throw 'Renderer push changed the base icon instead of using an overlay.' }
    }
    $null = & powershell.exe -NoProfile -File (Join-Path $repoRoot 'tools/get-taskbar-diagnostics.ps1') -BrowserProcessId $browser[0].ProcessId -ScreenshotPath (Join-Path $repoRoot 'scratch/taskbar-overlay-on.png')
    $null = Evaluate "document.getElementById('codex-plus-taskbar-test').remove(); window.dispatchEvent(new CustomEvent('codex-plus-taskbar-state')); true"
    $cleared = AwaitState $false
    $null = & powershell.exe -NoProfile -File (Join-Path $repoRoot 'tools/get-taskbar-diagnostics.ps1') -BrowserProcessId $browser[0].ProcessId -ScreenshotPath (Join-Path $repoRoot 'scratch/taskbar-overlay-off.png')
    # Simulate a page loaded before the state API/change event was introduced.
    $null = Evaluate "window.__taskbarTestOriginalGetter=window.__CODEX_PLUS_SIDEBAR_PAGING.getTaskbarNeedsInputCount; delete window.__CODEX_PLUS_SIDEBAR_PAGING.getTaskbarNeedsInputCount; (()=>{const e=document.createElement('div');e.id='codex-plus-taskbar-test';e.setAttribute('data-codex-plus-thread-needs-input','true');document.body.appendChild(e);return true})()"
    $legacy = AwaitState $true
    $null = Evaluate "document.getElementById('codex-plus-taskbar-test').remove(); true"
    $cleared = AwaitState $false
    [ordered]@{ ok=$true; port=$Port; browser_pid=$browser[0].ProcessId; target_id=$targetId; window_handles=@($handles | ForEach-Object { [int64]$_ }); runtime_version=$cleared.runtime_version; named_pipe_report=$true; custom_upper_left_icon=$true; overwritten_icon_repaired=$true; renderer_push_and_clear=$true; legacy_dom_push_and_clear=$true; report_events=[int]$cleared.event_counters.'taskbar-state-reported' } | ConvertTo-Json
} finally {
    $null = Evaluate "if(window.__taskbarTestOriginalGetter){window.__CODEX_PLUS_SIDEBAR_PAGING.getTaskbarNeedsInputCount=window.__taskbarTestOriginalGetter;delete window.__taskbarTestOriginalGetter;} document.getElementById('codex-plus-taskbar-test')?.remove(); window.dispatchEvent(new CustomEvent('codex-plus-taskbar-state')); true"
}
