# Dot-sourced for detection in the manager. Recovery runs in its own process
# because the manager exits when the last shared browser closes.
param([string]$UpdateAttempt, [version]$OldVersion, [int]$PreviousManager)

function Find-CodexUpdateHandoff {
    param([int]$BrowserPid, [DateTimeOffset]$RegisteredAt,
        [DateTimeOffset]$Now = [DateTimeOffset]::UtcNow,
        [string]$LogRoot = "$env:LOCALAPPDATA\Codex\Logs")

    # Codex replays historical attempts on startup. Match the original handoff
    # time, not the log line timestamp. Logs are partitioned by UTC day.
    $since = $Now.AddMinutes(-5)
    if ($RegisteredAt -gt $since) { $since = $RegisteredAt }
    $days = @($Now.UtcDateTime.ToString('yyyy\\MM\\dd'), $since.UtcDateTime.ToString('yyyy\\MM\\dd')) | Select-Object -Unique
    foreach ($day in $days) {
        $folder = Join-Path $LogRoot $day
        if (!(Test-Path -LiteralPath $folder)) { continue }
        $logs = Get-ChildItem -LiteralPath $folder -Filter "codex-desktop-*-$BrowserPid-t0-*.log" -File |
            Where-Object { $_.LastWriteTimeUtc -ge $since.UtcDateTime } | Sort-Object LastWriteTimeUtc -Descending
        foreach ($log in $logs) {
            $lines = @(Get-Content -LiteralPath $log.FullName -Tail 1500 -Encoding UTF8 -ErrorAction Stop |
                Where-Object { $_ -match ' info \[windows-updater\] Windows update attempt ' -and
                    $_ -match '\boutcome=handoff\b' -and $_ -match '\bsource=store\b' -and
                    $_ -match '\bfamily=OpenAI\.Codex_2p2nqsd0c76g0\b' })
            [array]::Reverse($lines)
            foreach ($line in $lines) {
                if ($line -notmatch '\bhandoffAtMs=(\d{13})\b') { continue }
                $time = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$Matches[1])
                if ($time -lt $since -or $time -gt $Now) { continue }
                if ($line -notmatch '\battemptId=([a-f0-9-]{36})\b') { continue }
                $id = $Matches[1]
                if ($id -ne ([guid]::Parse($id)).ToString()) { continue }
                if ($line -match '\bfrom=(\d+\.\d+\.\d+\.\d+)\b') {
                    return [pscustomobject]@{ Id=$id; Version=$Matches[1] }
                }
            }
        }
    }
}

function Write-UpdateEvent {
    param([string]$Event, [hashtable]$Details = @{})
    $entry = [ordered]@{ timestamp=[DateTimeOffset]::Now.ToString('o'); event=$Event
        attempt=$UpdateAttempt; from=[string]$OldVersion; worker_pid=$PID; details=$Details }
    $line = $entry | ConvertTo-Json -Depth 6 -Compress
    [IO.File]::AppendAllText($recoveryLog, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
}

function Show-UpdateResult {
    param([string]$Version, [string]$Result, [string[]]$Issues, [string]$ErrorText)
    $heading = if ($Version) { "Codex עודכן מגרסה $OldVersion לגרסה $Version." } else { 'זוהה ניסיון עדכון של Codex.' }
    $body = switch ($Result) {
        'passed' { 'Codex Plus פועל. בדיקות התאימות עברו ולא נמצאה תקלה ברכיבים שנבדקו.' }
        'failed' { "נמצאו בעיות תאימות ב־Codex Plus. הרכיבים שלא עברו את הבדיקה הם " + ($Issues -join ', ') }
        default { 'לא ניתן היה לאמת את תקינות Codex Plus לאחר העדכון. אם התוספות חסרות, פתח את Codex Plus מהקיצור.' }
    }
    $message = @($heading, $body, $ErrorText, "יומן הבדיקה נמצא ב־$recoveryLog") | Where-Object { $_ }
    Write-UpdateEvent 'notification' @{ result=$Result; message=$message }
    # Independent of the renderer so a broken injection cannot hide the report.
    $icon = if ($Result -eq 'passed') { 64 } else { 48 }
    $reply = (New-Object -ComObject WScript.Shell).Popup(($message -join [Environment]::NewLine), 180,
        'Codex Plus | עדכון ובדיקת תאימות', (0x1000 -bor 0x80000 -bor 0x100000 -bor $icon))
    Write-UpdateEvent 'notification-closed' @{ timed_out=($reply -eq -1) }
}

function Get-SharedUpdateBrowser {
    $profile = Normalize-CodexPlusMatchPath (Get-CodexPlusUserDataDirectory)
    Get-CodexDesktopProcesses | Where-Object {
        (Test-CodexProcessIsBrowserProcess $_) -and (Get-CodexProcessUserDataDirectory $_) -eq $profile
    } | Select-Object -First 1
}

function Invoke-CodexUpdateRecovery {
    $version = ''
    $result = 'unknown'
    $issues = @()
    $failure = ''
    try {
        Write-UpdateEvent 'waiting-for-update' @{ previous_manager=$PreviousManager }
        if ($PreviousManager -gt 0) {
            $previous = Get-Process -Id $PreviousManager -ErrorAction SilentlyContinue
            if ($previous -and !$previous.WaitForExit(30000)) { throw 'Previous manager still running' }
        }
        $deadline = [DateTime]::UtcNow.AddSeconds(120)
        do {
            $package = Get-CodexInstallInfo
            if ($package.PackageVersion -and [version]$package.PackageVersion -gt $OldVersion -and
                $package.AppExe -and (Test-Path -LiteralPath $package.AppExe)) {
                $version = $package.PackageVersion
                break
            }
            Start-Sleep -Seconds 2
        } while ([DateTime]::UtcNow -lt $deadline)
        if (!$version) { throw 'No newer installed Codex package was confirmed within 120 seconds.' }
        $restarted = Get-CodexDesktopProcesses | Where-Object {
            (Test-CodexProcessIsBrowserProcess $_) -and $_.CommandLine -match "(?:^|\s)--codex-update-attempt=$UpdateAttempt(?:\s|$)"
        } | Select-Object -First 1
        Write-UpdateEvent 'package-updated' @{ to=$version; updater_browser_pid=$restarted.ProcessId }
        $browser = Get-SharedUpdateBrowser
        if (!$browser) {
            Write-UpdateEvent 'launching-plus' @{ to=$version }
            Launch-Codex -LauncherKey 'shared' -NoUpdate -RecoveryOnly
        } else {
            Write-UpdateEvent 'already-running' @{ browser_pid=$browser.ProcessId }
        }
        $browser = Get-SharedUpdateBrowser
        if (!$browser -or $browser.ExecutablePath -ne $package.AppExe) { throw 'Updated Plus browser unavailable' }
        $port = Get-CodexProcessRtlDebugPort $browser
        if (!$port) { throw 'Plus debug port unavailable' }
        Write-UpdateEvent 'verifying-browser' @{ browser_pid=$browser.ProcessId; port=$port; to=$version }
        $deadline = [DateTime]::UtcNow.AddSeconds(40)
        do {
            $target = Get-CodexDevToolsTargets -Port $port | Where-Object {
                $_.type -eq 'page' -and $_.url -eq 'app://-/index.html'
            } | Select-Object -First 1
            if ($target) { break }
            Start-Sleep -Seconds 1
        } while ([DateTime]::UtcNow -lt $deadline)
        if (!$target) { throw 'Main Codex page unavailable' }
        # Store restarts can spend more than a minute restoring the last route.
        # Do not hold up the manager's regular startup injection while waiting.
        $timeoutSeconds = 180
        Write-UpdateEvent 'compatibility-started' @{ target=$target.id; to=$version; timeout_seconds=$timeoutSeconds }
        $probe = Test-CodexRendererCompatibility -Target $target -TimeoutSeconds $timeoutSeconds
        $result = $probe.Result
        $issues = $probe.Issues
    } catch {
        $failure = $_.Exception.Message
        Write-UpdateEvent 'recovery-error' @{ error=$failure; stack=$_.ScriptStackTrace }
    }
    Write-UpdateEvent 'compatibility-result' @{ to=$version; result=$result; issues=$issues; error=$failure }
    Show-UpdateResult -Version $version -Result $result -Issues $issues -ErrorText $failure
}

if ($UpdateAttempt) {
    $ErrorActionPreference = 'Stop'
    $UpdateAttempt = ([guid]::Parse($UpdateAttempt)).ToString()
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $recoveryLog = Join-Path $root 'update-recovery.log'
    $mutex = [Threading.Mutex]::new($false, 'Local\CodexPlusStoreRecovery')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (!$owned) { Write-UpdateEvent 'recovery-busy'; return }
        $marker = Join-Path $root 'last-update-attempt.txt'
        if ((Test-Path -LiteralPath $marker) -and [IO.File]::ReadAllText($marker) -eq $UpdateAttempt) {
            Write-UpdateEvent 'duplicate-attempt'
            return
        }
        [IO.File]::WriteAllText($marker, $UpdateAttempt)
        . (Join-Path $root 'patch.ps1') -SkipMain
        Invoke-CodexUpdateRecovery
    } catch {
        Write-UpdateEvent 'worker-error' @{ error=$_.Exception.Message; stack=$_.ScriptStackTrace }
        Show-UpdateResult -Result 'unknown' -ErrorText $_.Exception.Message
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}
