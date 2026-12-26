$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'patch.ps1') -SkipMain
. (Join-Path $repo 'src/runtime/update-recovery.ps1')
function Assert-Check($condition, $description) { if (!$condition) { throw $description } }
$folder = Join-Path $repo ('scratch\recovery-' + [guid]::NewGuid().ToString('N'))
$day = Join-Path $folder '2026\01\01'
New-Item -ItemType Directory -Path $day -Force | Out-Null
$path = Join-Path $day 'codex-desktop-example-1234-t0-i1-235959-0.log'
$now = [DateTimeOffset]'2026-01-02T00:00:20Z'
$time = $now.AddSeconds(-30).ToUnixTimeMilliseconds()
$UpdateAttempt = [guid]::NewGuid().ToString()
$OldVersion = '1.2.3.4'
$line = "2026-01-01T23:59:50Z info [windows-updater] Windows update attempt attemptId=$UpdateAttempt family=OpenAI.Codex_2p2nqsd0c76g0 from=$OldVersion handoffAtMs=$time outcome=handoff source=store trigger=idle"
try {
    $params = @{ LogRoot=$folder; BrowserPid=1234; RegisteredAt=$now.AddHours(-1); Now=$now }
    Set-Content $path $line
    $found = Find-CodexUpdateHandoff @params
    Assert-Check ($found.Id -eq $UpdateAttempt -and $found.Version -eq $OldVersion) 'midnight handoff'
    $params.BrowserPid = 1235
    Assert-Check (!(Find-CodexUpdateHandoff @params)) 'other process'
    $params.BrowserPid = 1234
    $params.RegisteredAt = $now.AddSeconds(-5)
    Assert-Check (!(Find-CodexUpdateHandoff @params)) 'previous registration'
    $params.RegisteredAt = $now.AddHours(-1)
    foreach ($bad in @('manual close', $line.Replace('outcome=handoff','outcome=accepted'), $line.Replace("$time","$($time-600000)"), $line.Replace('source=store','source=test'))) {
        Set-Content $path $bad
        Assert-Check (!(Find-CodexUpdateHandoff @params)) "incorrect recovery for $bad"
    }

    function Invoke-CodexCdpCommand { $script:responseText }
    $target = @{ webSocketDebuggerUrl='ws://127.0.0.1:1'; type='page'; url='app://-/index.html' }
    foreach ($case in @{'passed'='{"result":{"result":{"value":[]}}}';'failed'='{"result":{"result":{"value":["sidebar"]}}}';'unknown'='{"error":{"message":"disconnected"}}'}.GetEnumerator()) {
        $script:responseText=$case.Value
        $probe=Test-CodexRendererCompatibility -Target $target -TimeoutSeconds 0
        Assert-Check ($probe.Result -eq $case.Key) "probe $($case.Key)"
    }

    $recoveryLog = Join-Path $folder 'test.log'
    $PreviousManager = 0
    function Get-CodexInstallInfo { @{ PackageVersion='1.2.3.5'; AppExe=$path } }
    function Get-CodexDesktopProcesses { @() }
    function Get-SharedUpdateBrowser { $script:browser }
    function Launch-Codex {
        param($LauncherKey, [switch]$NoUpdate, [switch]$RecoveryOnly)
        Assert-Check ($LauncherKey -eq 'shared' -and $NoUpdate -and $RecoveryOnly) 'unsafe launch'
        $script:launches++
        $script:browser = @{ ProcessId=567; ExecutablePath=$path; CommandLine='--remote-debugging-port=33333' }
    }
    function Get-CodexDevToolsTargets { $target }
    function Show-UpdateResult { param($Version,$Result,$Issues,$ErrorText) $script:notice=$Result }
    $script:launches=0
    $script:browser=$null
    $script:responseText='{"result":{"result":{"value":[]}}}'
    Invoke-CodexUpdateRecovery
    Assert-Check ($script:notice -eq 'passed' -and $script:launches -eq 1) 'relaunch and success notification'
    Invoke-CodexUpdateRecovery
    Assert-Check ($script:launches -eq 1) 'already running'
    $script:browser.CommandLine=''
    Invoke-CodexUpdateRecovery
    Assert-Check ($script:notice -eq 'unknown') 'missing debug port must not report success'
    $entries = Get-Content $recoveryLog | ForEach-Object { $_ | ConvertFrom-Json }
    Assert-Check (@($entries | Where-Object event -eq 'compatibility-result').Count -eq 3) 'audit log'
    # Exercise the actual worker entry point with an isolated runtime and a fake app.
    $sub=Join-Path $folder 'src/runtime'
    New-Item $sub -ItemType Directory -Force | Out-Null
    Copy-Item (Join-Path $repo 'src/runtime/update-recovery.ps1') $sub
    @'
    param([switch]$SkipMain)
    function Get-CodexInstallInfo { @{ PackageVersion='1.2.3.5'; AppExe=$PSCommandPath } }
    function Get-CodexDesktopProcesses { @() }
    function Get-SharedUpdateBrowser { @{ProcessId=1122; ExecutablePath=$PSCommandPath} }
    function Get-CodexProcessRtlDebugPort { 33333 }
    function Get-CodexDevToolsTargets { @{ type='page';url='app://-/index.html';id='test' } }
    function Test-CodexRendererCompatibility { @{ Result='failed';Issues=@('sidebar') } }
    function Show-UpdateResult {param($Version,$Result,$Issues,$ErrorText) Write-UpdateEvent 'mock-notification' @{result=$Result;issues=$Issues} }
'@ | Set-Content (Join-Path $folder 'patch.ps1')
    $id=[guid]::NewGuid().ToString()
    1..2 | ForEach-Object { & (Join-Path $sub 'update-recovery.ps1') -UpdateAttempt $id -OldVersion 1.2.3.4 }
    $events = Get-Content (Join-Path $folder 'update-recovery.log') | ForEach-Object { $_ | ConvertFrom-Json }
    $notices = @($events | Where-Object event -eq 'mock-notification')
    Assert-Check ($notices.Count -eq 1 -and $notices[0].details.result -eq 'failed' -and $notices[0].details.issues[0] -eq 'sidebar') 'failed component notification'
    Assert-Check ($events[-1].event -eq 'duplicate-attempt') 'replayed worker must not relaunch'
    Write-Host 'update-recovery.tests.ps1 passed'
} finally {
    Remove-Item -LiteralPath $folder -Recurse -Force
}
