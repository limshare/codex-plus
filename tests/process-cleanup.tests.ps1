$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ((@($Expected) -join ',') -ne (@($Actual) -join ',')) {
        throw "$Message Expected '$(@($Expected) -join ',')', got '$(@($Actual) -join ',')'."
    }
}

$oldLocalAppData = $env:LOCALAPPDATA
$oldStoppedProcesses = @()
$script:StoppedProcesses = @()
try {
    $env:LOCALAPPDATA = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-plus-cleanup-' + [guid]::NewGuid().ToString('N'))
    $launcherKey = 'cleanup-test'
    $profile = Get-CodexPlusUserDataDirectory -LauncherKey $launcherKey
    $mockAppExe = 'C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe'
    $script:MockCodexProcesses = @(
        [pscustomobject]@{
            ProcessId = 301
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --remote-debugging-port=18420 --remote-debugging-address=127.0.0.1 --user-data-dir="{0}"' -f $profile
        },
        [pscustomobject]@{
            ProcessId = 302
            ParentProcessId = 301
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --type=renderer'
        },
        [pscustomobject]@{
            ProcessId = 303
            ParentProcessId = 302
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --type=utility'
        },
        [pscustomobject]@{
            ProcessId = 201
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --remote-debugging-port=18421 --remote-debugging-address=127.0.0.1 --user-data-dir="C:\Other\Codex"'
        },
        [pscustomobject]@{
            ProcessId = 202
            ParentProcessId = 201
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --type=renderer'
        },
        [pscustomobject]@{
            ProcessId = 203
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --remote-debugging-port=18420 --remote-debugging-address=127.0.0.1 --user-data-dir="C:\Other\CodexSamePort"'
        },
        [pscustomobject]@{
            ProcessId = 204
            ParentProcessId = 203
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --type=renderer'
        },
        [pscustomobject]@{
            # PID 101 was recorded for an older target profile, but has been
            # reused by a different profile. A stale PID hint must not widen
            # cleanup to this unrelated process tree.
            ProcessId = 101
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --remote-debugging-port=18420 --remote-debugging-address=127.0.0.1 --user-data-dir="C:\Other\CodexReusedPid"'
        },
        [pscustomobject]@{
            ProcessId = 205
            ParentProcessId = 101
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex_fake\app\ChatGPT.exe" --type=renderer'
        }
    )

    function Get-CodexInstallInfo {
        [pscustomobject]@{ PackageFound = $true; AppExe = $mockAppExe }
    }
    function Get-CodexDesktopProcesses { @($script:MockCodexProcesses) }
    function Stop-Process {
        param([int]$Id, [switch]$Force)
        $script:StoppedProcesses += $Id
    }

    Stop-CodexDesktopProcesses -Port 18420 -LauncherKey $launcherKey -CurrentInstanceOnly -KnownProcessIds @(301)
    Assert-Equal @(303, 302, 301) $script:StoppedProcesses 'Cleanup should stop only the matching Plus process tree and reject a reused root PID.'
    if ($script:StoppedProcesses -contains 203 -or $script:StoppedProcesses -contains 204) {
        throw 'Cleanup must not stop a different Codex profile even when it uses the same debug port.'
    }

    # Agent cleanup must resolve the isolated agent profile rather than the
    # shared user profile.  A shared browser on the same port is still an
    # unrelated process and must remain untouched.
    $agentKey = 'codex-agent-cleanup-test'
    $agentProfile = Get-CodexPlusAgentUserDataDirectory -AgentKey $agentKey
    $sharedProfile = Get-CodexPlusUserDataDirectory
    $script:MockCodexProcesses = @(
        [pscustomobject]@{
            ProcessId = 401
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Fake\Codex.exe" --remote-debugging-port=18422 --remote-debugging-address=127.0.0.1 --user-data-dir="{0}"' -f $agentProfile
        },
        [pscustomobject]@{
            ProcessId = 402
            ParentProcessId = 1
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Fake\Codex.exe" --remote-debugging-port=18422 --remote-debugging-address=127.0.0.1 --user-data-dir="{0}"' -f $sharedProfile
        },
        [pscustomobject]@{
            ProcessId = 403
            ParentProcessId = 401
            ExecutablePath = $mockAppExe
            CommandLine = '"C:\Fake\Codex.exe" --type=renderer'
        }
    )
    $script:StoppedProcesses = @()
    Stop-CodexDesktopProcesses -Port 18422 -LauncherKey $agentKey -CurrentInstanceOnly -KnownProcessIds @(401)
    Assert-Equal @(403, 401) $script:StoppedProcesses 'Agent cleanup should stop only the isolated agent process tree.'
    if ($script:StoppedProcesses -contains 402) {
        throw 'Agent cleanup must never stop the shared browser process.'
    }

    # Test Job Object creation, process assignment, and termination
    $jobHandle = New-CodexPlusJobObject
    if ($jobHandle -eq [IntPtr]::Zero) {
        throw "Job Object handle should not be zero."
    }
    $dummy = Start-Process powershell.exe -ArgumentList '-NoProfile','-Command','Start-Sleep -Seconds 60' -PassThru -WindowStyle Hidden
    try {
        $added = Add-CodexPlusProcessToJob -JobHandle $jobHandle -ProcessId $dummy.Id
        if (-not $added) {
            throw "Failed to add dummy process to job object."
        }
        Stop-CodexPlusJobObject -JobHandle $jobHandle | Out-Null
        $dummy.WaitForExit(2000) | Out-Null
        if (-not $dummy.HasExited) {
            throw "Process in Job Object should have been terminated by Stop-CodexPlusJobObject."
        }
    } finally {
        try { if (-not $dummy.HasExited) { Stop-Process -Id $dummy.Id -Force -ErrorAction SilentlyContinue } } catch { }
        try { [CodexPlusJobObject]::CloseHandle($jobHandle) | Out-Null } catch { }
    }

    # Test alert process tracking and Stop-CodexAlertProcesses
    $alertProc = Start-Process powershell.exe -ArgumentList '-NoProfile','-Command','Start-Sleep -Seconds 60' -PassThru -WindowStyle Hidden
    if (-not $script:CodexPlusActiveAlertProcesses) { $script:CodexPlusActiveAlertProcesses = [Collections.ArrayList]::new() }
    [void]$script:CodexPlusActiveAlertProcesses.Add([int]$alertProc.Id)
    try {
        Stop-CodexAlertProcesses
        if ($script:StoppedProcesses -notcontains $alertProc.Id) {
            throw "Alert process should have been stopped by Stop-CodexAlertProcesses."
        }
        if ($script:CodexPlusActiveAlertProcesses.Count -ne 0) {
            throw "Active alert process list should be cleared."
        }
    } finally {
        try { (Get-Process -Id $alertProc.Id -ErrorAction SilentlyContinue).Kill() } catch { }
    }
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
}

Write-Host 'process-cleanup.tests.ps1 passed'
