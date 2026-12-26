function Get-CodexPlusManagerIdentity {
    param([AllowEmptyString()][string]$ManagerKey)

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $sid = [string]$identity.User.Value
    $safeSid = $sid.Replace('-', '_')
    $resolvedKey = if ([string]::IsNullOrWhiteSpace($ManagerKey)) { Get-CodexPlusSharedManagerKey } else { $ManagerKey }
    $safeManagerKey = [regex]::Replace($resolvedKey, '[^A-Za-z0-9._-]', '_')
    $isShared = $resolvedKey -eq (Get-CodexPlusSharedManagerKey)
    [pscustomobject]@{
        Sid = $sid
        ManagerKey = $resolvedKey
        SafeManagerKey = $safeManagerKey
        PipeName = if ($isShared) { "CodexPlusManager_$safeSid" } else { "CodexPlusManager_${safeSid}_$safeManagerKey" }
        MutexName = if ($isShared) { "Local\CodexPlusManager_$safeSid" } else { "Local\CodexPlusManager_${safeSid}_$safeManagerKey" }
        ProtocolVersion = 1
    }
}

function Get-CodexPlusManagerLogPath {
    param([AllowEmptyString()][string]$ManagerKey)
    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $name = if ($identity.ManagerKey -eq (Get-CodexPlusSharedManagerKey)) { 'manager.log' } else { "manager.$($identity.SafeManagerKey).log" }
    Join-Path (Get-CodexPlusRuntimeRoot) $name
}

function Get-CodexPlusManagerPreviousLogPath {
    param([AllowEmptyString()][string]$ManagerKey)
    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $name = if ($identity.ManagerKey -eq (Get-CodexPlusSharedManagerKey)) { 'manager.log.old' } else { "manager.$($identity.SafeManagerKey).log.old" }
    Join-Path (Get-CodexPlusRuntimeRoot) $name
}

function Get-CodexPlusManagerHealthPath {
    param([AllowEmptyString()][string]$ManagerKey)
    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $name = if ($identity.ManagerKey -eq (Get-CodexPlusSharedManagerKey)) { 'manager-health.json' } else { "manager-health.$($identity.SafeManagerKey).json" }
    Join-Path (Get-CodexPlusRuntimeRoot) $name
}

function Rotate-CodexPlusManagerLog {
    param(
        [Parameter(Mandatory)][string]$LogPath,
        [AllowEmptyString()][string]$ManagerKey
    )

    $previousLogPath = Get-CodexPlusManagerPreviousLogPath -ManagerKey $ManagerKey
    $result = [ordered]@{
        status = 'created'
        previous_log_path = $previousLogPath
        error = $null
    }
    try {
        $directory = Split-Path -Parent $LogPath
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
        if (Test-Path -LiteralPath $previousLogPath) {
            Remove-Item -LiteralPath $previousLogPath -Force -ErrorAction Stop
        }
        if (Test-Path -LiteralPath $LogPath) {
            Move-Item -LiteralPath $LogPath -Destination $previousLogPath -Force -ErrorAction Stop
            $result.status = 'rotated'
        }
        New-Item -ItemType File -Force -Path $LogPath | Out-Null
    } catch {
        $result.status = 'rotation-error'
        $result.error = $_.Exception.Message
        try {
            if (-not (Test-Path -LiteralPath $LogPath)) {
                New-Item -ItemType File -Force -Path $LogPath | Out-Null
            }
        } catch {
            $result.status = 'rotation-and-create-error'
            $result.error = '{0}; create-current-log: {1}' -f $result.error, $_.Exception.Message
        }
    }
    [pscustomobject]$result
}

function Get-CodexPlusRuntimeVersion {
    Get-CodexPlusRtlPayloadVersion
}

function Get-CodexPlusRuntimeFingerprint {
    param([Parameter(Mandatory)][string]$RuntimeRoot)

    function Get-ManagedFileSha256 {
        param([Parameter(Mandatory)][string]$Path)

        $hashCommand = Get-Command -Name Get-FileHash -ErrorAction SilentlyContinue
        if ($hashCommand) {
            return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        }

        # Some restricted PowerShell runspaces do not load the Utility module,
        # so keep manager startup independent of the optional Get-FileHash
        # command while preserving the same SHA-256 fingerprint format.
        $algorithm = [System.Security.Cryptography.SHA256]::Create()
        try {
            return ([BitConverter]::ToString(
                $algorithm.ComputeHash([System.IO.File]::ReadAllBytes($Path))
            )).Replace('-', '')
        } finally {
            $algorithm.Dispose()
        }
    }

    $files = @(
        Get-Item -LiteralPath (Join-Path $RuntimeRoot 'patch.ps1') -ErrorAction SilentlyContinue
        Get-ChildItem -LiteralPath (Join-Path $RuntimeRoot 'src') -Recurse -File -Filter '*.ps1' -ErrorAction SilentlyContinue
    ) | Where-Object { $_ } | Sort-Object FullName
    $manifest = foreach ($file in $files) {
        $relativePath = $file.FullName.Substring($RuntimeRoot.Length).TrimStart('\').Replace('\', '/')
        '{0}:{1}' -f $relativePath, (Get-ManagedFileSha256 -Path $file.FullName)
    }
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha256.ComputeHash([Text.Encoding]::UTF8.GetBytes(($manifest -join "`n"))))).Replace('-', '')
    } finally {
        $sha256.Dispose()
    }
}

function Send-CodexPlusManagerCommand {
    param(
        [Parameter(Mandatory)][hashtable]$Command,
        [int]$ConnectTimeoutMilliseconds = 750,
        [AllowEmptyString()][string]$ManagerKey
    )

    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $pipe = [IO.Pipes.NamedPipeClientStream]::new(
        '.',
        $identity.PipeName,
        [IO.Pipes.PipeDirection]::InOut,
        [IO.Pipes.PipeOptions]::Asynchronous
    )
    try {
        $pipe.Connect($ConnectTimeoutMilliseconds)
        $writer = [IO.StreamWriter]::new($pipe)
        $writer.AutoFlush = $true
        $reader = [IO.StreamReader]::new($pipe)
        $writer.WriteLine(($Command | ConvertTo-Json -Depth 8 -Compress))
        $line = $reader.ReadLine()
        if ([string]::IsNullOrWhiteSpace($line)) {
            throw 'The Codex Plus manager returned an empty response.'
        }
        return ($line | ConvertFrom-Json)
    } finally {
        $pipe.Dispose()
    }
}

function Wait-CodexPlusManagerStatus {
    param(
        [int]$TimeoutMilliseconds = 1000,
        [int]$ConnectTimeoutMilliseconds = 200,
        [AllowEmptyString()][string]$ManagerKey
    )

    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $runtimeVersion = Get-CodexPlusRuntimeVersion
    $deadline = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(0, $TimeoutMilliseconds))
    do {
        try {
            $status = Send-CodexPlusManagerCommand `
                -Command @{ action = 'status' } `
                -ConnectTimeoutMilliseconds $ConnectTimeoutMilliseconds `
                -ManagerKey $identity.ManagerKey
            if ($status.ok -and
                [int]$status.protocol_version -eq $identity.ProtocolVersion -and
                [string]$status.runtime_version -eq $runtimeVersion) {
                return $status
            }
        } catch {
        }
        if ([DateTime]::UtcNow -ge $deadline) { break }
        Start-Sleep -Milliseconds 75
    } while ($true)

    return $null
}

function Resolve-CodexPlusManagerKey {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$ManagerKey
    )

    if (-not [string]::IsNullOrWhiteSpace($ManagerKey)) {
        return $ManagerKey
    }
    if (Test-CodexPlusAgentLauncherKey -LauncherKey $LauncherKey) {
        return $LauncherKey
    }
    return Get-CodexPlusSharedManagerKey
}

function Wait-CodexPlusManagerInstanceTarget {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutMilliseconds = 30000,
        [AllowEmptyString()][string]$ManagerKey
    )

    # Launcher keys identify shortcut requests, while ManagerKey identifies
    # the process/pipeline that owns them. Regular shortcuts all use the
    # shared manager even when each shortcut has a different launcher key;
    # agent launches deliberately use their own codex-agent-* manager key.
    $resolvedKey = Resolve-CodexPlusManagerKey -LauncherKey $LauncherKey -ManagerKey $ManagerKey
    $deadline = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(0, $TimeoutMilliseconds))
    do {
        $status = Wait-CodexPlusManagerStatus -TimeoutMilliseconds 500 -ConnectTimeoutMilliseconds 200 -ManagerKey $resolvedKey
        if ($status) {
            $instance = @($status.instances | Where-Object {
                [string]$_.launcher_key -eq $resolvedKey -and [int]$_.port -eq $Port
            } | Select-Object -First 1)
            if ($instance.Count -gt 0 -and [bool]$instance[0].targets_seen) {
                return $true
            }
        }
        if ([DateTime]::UtcNow -ge $deadline) { break }
        Start-Sleep -Milliseconds 150
    } while ($true)

    return $false
}

function Wait-CodexPlusManagerInstanceInjection {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutMilliseconds = 30000,
        [AllowEmptyString()][string]$ManagerKey
    )

    $resolvedKey = Resolve-CodexPlusManagerKey -LauncherKey $LauncherKey -ManagerKey $ManagerKey
    $deadline = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(0, $TimeoutMilliseconds))
    do {
        $status = Wait-CodexPlusManagerStatus -TimeoutMilliseconds 500 -ConnectTimeoutMilliseconds 200 -ManagerKey $resolvedKey
        if ($status) {
            $instance = @($status.instances | Where-Object {
                [string]$_.launcher_key -eq $resolvedKey -and [int]$_.port -eq $Port
            } | Select-Object -First 1)
            if ($instance.Count -gt 0 -and [bool]$instance[0].injection_ready) {
                return $true
            }
        }
        if ([DateTime]::UtcNow -ge $deadline) { break }
        Start-Sleep -Milliseconds 150
    } while ($true)

    return $false
}

function Get-CodexPlusGlobalManagerProcesses {
    param([AllowEmptyString()][string]$ManagerKey)

    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $scriptPath = Get-CodexPlusPatchScriptPath
    $runtimeScriptPath = Join-Path (Get-CodexPlusRuntimeRoot) 'patch.ps1'
    $managerExecutablePath = Get-CodexPlusManagerExecutablePath
    $managerExecutableRoot = Join-Path (Get-CodexPlusRuntimeRoot) 'src\runtime'
    $normalizedScriptPaths = @(
        $scriptPath
        $runtimeScriptPath
    ) |
        Where-Object { $_ } |
        ForEach-Object { ([string]$_).Replace('/', '\') } |
        Select-Object -Unique
    try {
        $managerExecutableName = [IO.Path]::GetFileName($managerExecutablePath)
        $escapedManagerKey = [regex]::Escape($identity.ManagerKey)
        $managerKeyPattern = "(?i)(?:^|\s)-ManagerKey(?:\s+|=)(?:`"$escapedManagerKey`"|'$escapedManagerKey'|$escapedManagerKey)(?:\s|$)"
        return @(
            Get-CimInstance Win32_Process -ErrorAction Stop |
                Where-Object {
                    $process = $_
                    if ($process.ProcessId -eq $PID -or -not $process.CommandLine) { return $false }
                    $hasRequestedManagerKey = $process.CommandLine -match $managerKeyPattern
                    # A manager started by an older runtime may not carry a
                    # manager key at all.  Its ownership is ambiguous (it may
                    # be the shared manager or an old debug manager), so never
                    # stop that process during automatic stale-manager
                    # recovery.  Only an explicit exact key authorizes a
                    # replacement; this protects unrelated windows during a
                    # runtime upgrade.
                    $matchesManagerKey = $hasRequestedManagerKey
                    if (-not $matchesManagerKey) { return $false }
                    if ($process.Name -ieq 'powershell.exe') {
                        return ($process.CommandLine -like '*-StartGlobalManager*' -and
                            @($normalizedScriptPaths | Where-Object {
                                $candidatePath = $_
                                $process.CommandLine.IndexOf([string]$candidatePath, [StringComparison]::OrdinalIgnoreCase) -ge 0
                            }).Count -gt 0)
                    }
                    return ($process.Name -ieq $managerExecutableName -and
                        $process.CommandLine.IndexOf([string]$managerExecutableRoot, [StringComparison]::OrdinalIgnoreCase) -ge 0)
                }
        )
    } catch {
        return @()
    }
}

function Write-CodexPlusManagerClientLog {
    param(
        [Parameter(Mandatory)][string]$Event,
        [hashtable]$Fields = @{},
        [AllowEmptyString()][string]$ManagerKey
    )

    try {
        $caller = Get-CimInstance Win32_Process -Filter ("ProcessId = {0}" -f $PID) -ErrorAction SilentlyContinue
        $entry = [ordered]@{
            timestamp = [DateTimeOffset]::UtcNow.ToString('o')
            event = $Event
            client_pid = [int]$PID
            client_parent_process_id = if ($caller) { [int]$caller.ParentProcessId } else { 0 }
            client_process_name = if ($caller) { [string]$caller.Name } else { 'powershell.exe' }
            client_command_line = if ($caller) { [string]$caller.CommandLine } else { $null }
        }
        foreach ($key in $Fields.Keys) { $entry[$key] = $Fields[$key] }
        Add-Content -LiteralPath (Get-CodexPlusManagerLogPath -ManagerKey $ManagerKey) -Value ($entry | ConvertTo-Json -Depth 12 -Compress) -Encoding UTF8
    } catch {
        try {
            Write-LogToFile 'WARN' ("$Event; client_pid=$PID; error=$($_.Exception.Message)")
        } catch { }
    }
}

function Stop-CodexPlusGlobalManagerProcesses {
    param([AllowEmptyString()][string]$ManagerKey)

    foreach ($process in @(Get-CodexPlusGlobalManagerProcesses -ManagerKey $ManagerKey)) {
        try {
            if (Get-Command -Name Write-LogToFile -ErrorAction SilentlyContinue) {
                Write-LogToFile 'WARN' (
                    'Codex Plus manager recovery is stopping stale manager ' +
                    ('pid={0}; command_line={1}' -f [int]$process.ProcessId, [string]$process.CommandLine)
                )
            }
        } catch {
        }
        try {
            Stop-Process -Id ([int]$process.ProcessId) -Force -ErrorAction Stop
        } catch {
        }
    }
}

function Ensure-CodexPlusGlobalManager {
    param(
        [int]$StartupTimeoutMilliseconds = 30000,
        [AllowEmptyString()][string]$ManagerKey
    )

    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    # A healthy single-pipe manager can be briefly busy replying to another
    # launcher. Retry the handshake before treating its process as stale; a
    # second near-simultaneous launch must not kill the manager that owns the
    # first window's renderer injection.
    $status = Wait-CodexPlusManagerStatus -TimeoutMilliseconds 1000 -ConnectTimeoutMilliseconds 200 -ManagerKey $identity.ManagerKey
    if ($status) { return $status }

    # A manager can remain alive after its named pipe has stopped accepting
    # connections. Its mutex then prevents the replacement manager from
    # starting, so recover the exact stale manager before bootstrapping a new
    # one. The process filter is restricted to this runtime's script path and
    # excludes the current launcher process.
    $staleManagers = @(Get-CodexPlusGlobalManagerProcesses -ManagerKey $identity.ManagerKey)
    if ($staleManagers.Count -gt 0) {
        # A healthy manager can be busy during native-hook or CDP startup.
        # Give that exact process one longer bounded handshake before treating
        # it as stale; this prevents a concurrent new-port launch from
        # replacing the manager that owns an already visible Codex window.
        $retryStatus = Wait-CodexPlusManagerStatus `
            -TimeoutMilliseconds 5000 `
            -ConnectTimeoutMilliseconds 250 `
            -ManagerKey $identity.ManagerKey
        if ($retryStatus) { return $retryStatus }
    }
    Write-CodexPlusManagerClientLog -Event 'manager-refresh-requested' -Fields @{
        manager_key = $identity.ManagerKey
        runtime_version = Get-CodexPlusRuntimeVersion
        reason = if ($staleManagers.Count -gt 0) { 'stale-manager-replacement' } else { 'manager-bootstrap' }
        stale_manager_pids = @($staleManagers | ForEach-Object { [int]$_.ProcessId })
        status_probe = 'no-compatible-manager'
    } -ManagerKey $identity.ManagerKey
    if ($staleManagers.Count -gt 0) {
        Stop-CodexPlusGlobalManagerProcesses -ManagerKey $identity.ManagerKey
        Start-Sleep -Milliseconds 200
    }

    $managerExecutablePath = Get-CodexPlusManagerExecutablePath
    $managerBackend = [string]$env:CODEX_PLUS_MANAGER_BACKEND
    $forcePowerShellManager = $managerBackend -match '^(?i:ps|powershell)$'
    $usePowerShellManager = $forcePowerShellManager -or -not (Test-Path -LiteralPath $managerExecutablePath -PathType Leaf)
    if (-not $usePowerShellManager) {
        try {
            Start-Process -FilePath $managerExecutablePath -WindowStyle Hidden -WorkingDirectory (Get-CodexPlusRuntimeRoot) -ArgumentList @('-ManagerKey', $identity.ManagerKey) | Out-Null
        } catch {
            $usePowerShellManager = $true
            Write-CodexPlusManagerClientLog -Event 'manager-executable-launch-fallback' -Fields @{
                manager_key = $identity.ManagerKey
                executable = $managerExecutablePath
                error = $_.Exception.Message
                fallback = 'powershell'
            } -ManagerKey $identity.ManagerKey
        }
    }
    if ($usePowerShellManager) {
        # Keep source-tree and older installations usable until the next
        # runtime sync has staged the named executable, and allow callers to
        # recover when application control refuses to start that executable.
        $scriptPath = Get-CodexPlusPatchScriptPath
        $arguments = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-WindowStyle', 'Hidden',
            '-File', ('"{0}"' -f $scriptPath),
            '-SkipMain',
            '-StartGlobalManager',
            '-ManagerKey', $identity.ManagerKey
        )
        Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList $arguments | Out-Null
    }

    # This is a bounded startup handshake, not a recurring runtime poll.
    $status = Wait-CodexPlusManagerStatus `
        -TimeoutMilliseconds $StartupTimeoutMilliseconds `
        -ConnectTimeoutMilliseconds 200 `
        -ManagerKey $identity.ManagerKey
    if ($status) { return $status }

    if (-not $usePowerShellManager) {
        # Some application-control policies block the bundled manager after
        # Start-Process returns successfully. In that case the launch above
        # looks successful, but no manager ever publishes its named pipe. Try
        # the source runtime through PowerShell after the bounded handshake
        # fails so the first renderer and later native windows both receive
        # Plus injection.
        Write-CodexPlusManagerClientLog -Event 'manager-executable-handshake-fallback' -Fields @{
            manager_key = $identity.ManagerKey
            runtime_version = Get-CodexPlusRuntimeVersion
            executable = $managerExecutablePath
            startup_timeout_milliseconds = $StartupTimeoutMilliseconds
            fallback = 'powershell'
        } -ManagerKey $identity.ManagerKey

        $scriptPath = Get-CodexPlusPatchScriptPath
        $arguments = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-WindowStyle', 'Hidden',
            '-File', ('"{0}"' -f $scriptPath),
            '-SkipMain',
            '-StartGlobalManager',
            '-ManagerKey', $identity.ManagerKey
        )
        try {
            Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList $arguments | Out-Null
            $status = Wait-CodexPlusManagerStatus `
                -TimeoutMilliseconds $StartupTimeoutMilliseconds `
                -ConnectTimeoutMilliseconds 200 `
                -ManagerKey $identity.ManagerKey
            if ($status) { return $status }
        } catch {
            Write-CodexPlusManagerClientLog -Event 'manager-powershell-fallback-error' -Fields @{
                manager_key = $identity.ManagerKey
                error = $_.Exception.Message
            } -ManagerKey $identity.ManagerKey
        }
    }

    throw "The independent Codex Plus manager '$($identity.ManagerKey)' did not become ready."
}

function Register-CodexPlusManagerInstance {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [Parameter(Mandatory)][int]$Port,
        [Parameter(Mandatory)][string]$UserDataDirectory,
        [AllowEmptyString()][string]$ManagerKey,
        [AllowEmptyString()][string]$AgentTitle = ''
    )

    $resolvedKey = if ([string]::IsNullOrWhiteSpace($ManagerKey)) {
        Get-CodexPlusSharedManagerKey
    } else {
        $ManagerKey
    }
    Ensure-CodexPlusGlobalManager -ManagerKey $resolvedKey | Out-Null
    $response = $null
    $lastError = $null
    # Registration is idempotent for the same launcher identity. A newly
    # started executable can briefly close its first pipe instance while the
    # coordinator is installing its event sources, so retry the exact request
    # before falling back to one-shot injection.
    for ($attempt = 0; $attempt -lt 4 -and -not $response; $attempt++) {
        try {
            $response = Send-CodexPlusManagerCommand -Command @{
                action = 'register'
                launcher_key = $resolvedKey
                port = $Port
                user_data_dir = $UserDataDirectory
                agent_title = $AgentTitle
            } -ManagerKey $resolvedKey
        } catch {
            $lastError = $_.Exception.Message
            if ($attempt -lt 3) { Start-Sleep -Milliseconds 150 }
        }
    }
    if (-not $response -and $lastError) {
        throw "Codex Plus manager registration request failed: $lastError"
    }
    if (-not $response.ok) {
        throw "Codex Plus manager registration failed: $($response.error)"
    }
    return $response
}

function Unregister-CodexPlusManagerInstance {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [AllowEmptyString()][string]$ManagerKey
    )
    try {
        $resolvedKey = if ([string]::IsNullOrWhiteSpace($ManagerKey)) {
            Get-CodexPlusSharedManagerKey
        } else {
            $ManagerKey
        }
        Send-CodexPlusManagerCommand -Command @{ action = 'unregister'; launcher_key = $resolvedKey } -ConnectTimeoutMilliseconds 250 -ManagerKey $resolvedKey
    } catch {
        $null
    }
}

function New-CodexPlusManagerPipeServer {
    param([Parameter(Mandatory)]$Identity)

    # Use the OS default local named-pipe ACL. The previous hand-built ACL
    # could create a server that existed but rejected the same-user launcher
    # client, leaving registration and renderer injection waiting forever.
    return [IO.Pipes.NamedPipeServerStream]::new(
        $Identity.PipeName,
        [IO.Pipes.PipeDirection]::InOut,
        8,
        [IO.Pipes.PipeTransmissionMode]::Byte,
        [IO.Pipes.PipeOptions]::Asynchronous
    )
}

function Start-CodexPlusGlobalManager {
    param([AllowEmptyString()][string]$ManagerKey)

    $identity = Get-CodexPlusManagerIdentity -ManagerKey $ManagerKey
    $mutex = [Threading.Mutex]::new($false, $identity.MutexName)
    $ownsMutex = $false
    try {
        try { $ownsMutex = $mutex.WaitOne(0, $false) } catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
        if (-not $ownsMutex) { return }

        $runtimeRoot = Get-CodexPlusRuntimeRoot
        $logPath = Get-CodexPlusManagerLogPath -ManagerKey $identity.ManagerKey
        $healthPath = Get-CodexPlusManagerHealthPath -ManagerKey $identity.ManagerKey
        $previousHealth = $null
        $previousHealthError = ''
        if (Test-Path -LiteralPath $healthPath) {
            try {
                $previousHealth = Get-Content -LiteralPath $healthPath -Raw -ErrorAction Stop | ConvertFrom-Json
            } catch {
                $previousHealthError = $_.Exception.Message
            }
        }
        $logRotation = Rotate-CodexPlusManagerLog -LogPath $logPath -ManagerKey $identity.ManagerKey
        $runtimeVersion = Get-CodexPlusRuntimeVersion
        $runtimeFingerprint = Get-CodexPlusRuntimeFingerprint -RuntimeRoot $runtimeRoot
        $managerProcess = Get-CimInstance Win32_Process -Filter ("ProcessId = {0}" -f $PID) -ErrorAction SilentlyContinue
        $managerParentProcessId = if ($managerProcess) { [int]$managerProcess.ParentProcessId } else { 0 }
        $managerCommandLine = if ($managerProcess) { [string]$managerProcess.CommandLine } else { $null }
        $managerGeneration = [Guid]::NewGuid().ToString()
        $startedAt = [DateTimeOffset]::UtcNow
        $managerStage = 'initializing'
        $managerStopReason = 'unknown'
        $previousManagerPid = if ($previousHealth -and $previousHealth.manager_pid) { [int]$previousHealth.manager_pid } else { 0 }
        $previousManagerAlive = $false
        if ($previousManagerPid -gt 0 -and $previousManagerPid -ne $PID) {
            try { $previousManagerAlive = -not [bool](Get-Process -Id $previousManagerPid -ErrorAction Stop).HasExited } catch { }
        }
        $previousHeartbeatAgeSeconds = $null
        if ($previousHealth -and $previousHealth.timestamp) {
            try { $previousHeartbeatAgeSeconds = [Math]::Round(([DateTimeOffset]::UtcNow - [DateTimeOffset]$previousHealth.timestamp).TotalSeconds, 1) } catch { }
        }
        $startupReason = if ($previousHealthError) {
            'previous-health-unreadable'
        } elseif (-not $previousHealth) {
            'first-start-or-health-missing'
        } elseif ($previousManagerAlive) {
            'previous-manager-still-alive'
        } elseif ([string]$previousHealth.state -eq 'running') {
            'previous-manager-disappeared'
        } elseif ([string]$previousHealth.state -eq 'fatal') {
            'previous-manager-fatal'
        } else {
            'previous-manager-stopped'
        }
        $shared = [hashtable]::Synchronized(@{
            Queue = [Collections.Concurrent.ConcurrentQueue[object]]::new()
            Signal = [Threading.AutoResetEvent]::new($false)
            Watcher = $null
        })
        $instances = @{}
        $scheduled = @{}
        $eventRegistrations = [Collections.ArrayList]::new()
        $eventSources = [Collections.ArrayList]::new()
        $nativeWindowWatcher = $null
        $pageHealthIntervalMilliseconds = 5000
        $pageHealthFailureRetryIntervalMilliseconds = 60000
        $pageHealthSnagRetryIntervalMilliseconds = 2000
        # The question overlay is a native taskbar icon state, so sample the
        # injected renderer independently of the slower page-health scan.
        $taskbarNeedsInputIntervalMilliseconds = 30000
        $taskbarNeedsInputProbeTimeoutMilliseconds = 750
        # A page-health probe is deliberately isolated from the manager's
        # event loop, but the worker itself still needs a hard upper bound.
        # A renderer that stops answering CDP must not leave the worker alive
        # forever and make every later health scan look like it started but
        # never completed.
        $pageHealthProbeTimeoutMilliseconds = 1500
        $pageHealthWorkerTimeoutMilliseconds = 10000
        $pageHealthWatchdogIntervalMilliseconds = 2000
        $pageHealthRecoveryCheckDelayMilliseconds = 5000
        $pageHealthReloadCooldownMilliseconds = 300000
        $pageHealthPowerResumeGraceMilliseconds = 30000
        $usageDebounceMilliseconds = 1000
        $usageFallbackIntervalMilliseconds = 60000
        $dashboard = [pscustomobject]@{ State = 'stopped'; PowerShell = $null; Async = $null; Root = $null }
        $managerState = [pscustomobject]@{
            UsageRevision = 0
            UsageSource = $null
            Stopping = $false
            PowerSuspended = $false
            PowerResumeGraceUntil = [DateTime]::MinValue
            HeartbeatSequence = 0
            LastEvent = 'manager-bootstrap'
            LastEventAt = $startedAt
        }
        $script:CodexPlusGlobalUsageAuthority = $true
        $eventCounters = @{}
        $usageFileCache = @{}

        function Write-ManagerLog {
            param(
                [Parameter(Mandatory)][string]$Event,
                [hashtable]$Fields = @{}
            )
            try {
                $managerState.LastEvent = $Event
                $managerState.LastEventAt = [DateTimeOffset]::UtcNow
                $entry = [ordered]@{
                    timestamp = $managerState.LastEventAt.ToString('o')
                    event = $Event
                    manager_pid = $PID
                    manager_key = $identity.ManagerKey
                    manager_generation = $managerGeneration
                }
                foreach ($key in $Fields.Keys) {
                    $entry[$key] = $Fields[$key]
                }
                Add-Content -LiteralPath $logPath -Encoding UTF8 -Value ($entry | ConvertTo-Json -Depth 12 -Compress)
            } catch {
            }
        }

        function Write-ManagerHealth {
            param(
                [ValidateSet('running','stopping','fatal')][string]$State = 'running',
                [string]$Failure = ''
            )
            try {
                $instanceHealth = @(
                    foreach ($instance in @($instances.Values)) {
                        $processDiagnostics = @(Get-ManagerProcessDiagnostics -Instance $instance)
                        [ordered]@{
                            launcher_key = $instance.Key
                            port = $instance.Port
                            process_ids = @($instance.SeenProcessIds.Keys | ForEach-Object { [int]$_ })
                            cdp_connected = [bool]$instance.CdpConnected
                            cdp_attempt = [int]$instance.CdpAttempt
                            targets_seen = [bool]$instance.HasSeenTarget
                            injection_ready = (Get-ManagerVerifiedPayloadTargetCount -Instance $instance) -gt 0
                            injection_target_count = Get-ManagerVerifiedPayloadTargetCount -Instance $instance
                            last_error = $instance.LastError
                            page_health_scan_running = [bool]$instance.PageHealthScanRunning
                            page_health_scan_age_ms = if ($instance.PageHealthScanRunning -and $instance.PageHealthScanStartedAt -ne [DateTime]::MinValue) { [int][Math]::Max(0, ([DateTime]::UtcNow - $instance.PageHealthScanStartedAt).TotalMilliseconds) } else { 0 }
                            page_health_scan_timeout_count = [int]$instance.PageHealthScanTimeoutCount
                            page_health_active_target = $instance.PageHealthActiveTarget
                            page_health_target_results = @($instance.PageHealthTargetResults.Values)
                            page_health_active_snags = @($instance.PageHealthSnagStates.Values)
                            page_health_incident_count = [int]$instance.PageHealthIncidentCount
                            page_health_last_incident = $instance.PageHealthLastIncident
                            page_health_last_recovery_attempt = $instance.PageHealthLastRecoveryAttempt
                            page_health_last_recovery_failure = $instance.PageHealthLastRecoveryFailure
                            page_health_last_recovery = $instance.PageHealthLastRecovery
                            page_health_native_notice = [string]$instance.PageHealthNativeNotice
                            page_health_reload_cooldown_until = if ($instance.PageHealthReloadCooldownUntil -and $instance.PageHealthReloadCooldownUntil -ne [DateTime]::MinValue) { $instance.PageHealthReloadCooldownUntil.ToString('o') } else { $null }
                            taskbar_needs_input = [bool]$instance.TaskbarNeedsInput
                            taskbar_needs_input_known = [bool]$instance.TaskbarNeedsInputKnown
                            taskbar_needs_input_count = [int]$instance.TaskbarNeedsInputCount
                            taskbar_needs_input_scan_running = [bool]$instance.TaskbarNeedsInputScanRunning
                            taskbar_unread = [bool]($instance.TaskbarUnreadCount -gt 0)
                            taskbar_unread_known = [bool]$instance.TaskbarUnreadKnown
                            taskbar_unread_count = [int]$instance.TaskbarUnreadCount
                            taskbar_working = [bool]$instance.TaskbarWorking
                            taskbar_working_known = [bool]$instance.TaskbarWorkingKnown
                            taskbar_working_count = [int]$instance.TaskbarWorkingCount
                            visible_window_seen = [bool]$instance.HasSeenWindow
                            browser_process_count = @($processDiagnostics | Where-Object { $_.process_role -eq 'browser' }).Count
                            visible_window_count = @($processDiagnostics | ForEach-Object { [int]$_.visible_window_count } | Measure-Object -Sum).Sum
                            window_titles = @($processDiagnostics | ForEach-Object { $_.windows } | ForEach-Object { $_.title } | Where-Object { $_ } | Select-Object -First 20)
                        }
                    }
                )
                $health = [ordered]@{
                    timestamp = [DateTimeOffset]::UtcNow.ToString('o')
                    state = $State
                    failure = $Failure
                    manager_pid = $PID
                    manager_key = $identity.ManagerKey
                    parent_process_id = $managerParentProcessId
                    manager_generation = $managerGeneration
                    runtime_version = $runtimeVersion
                    runtime_fingerprint = $runtimeFingerprint
                    started_at = $startedAt.ToString('o')
                    heartbeat_sequence = [int]$managerState.HeartbeatSequence
                    last_event = $managerState.LastEvent
                    last_event_at = $managerState.LastEventAt.ToString('o')
                    stop_reason = $managerStopReason
                    instance_count = $instances.Count
                    instances = $instanceHealth
                    scheduled_task_count = $scheduled.Count
                    event_counters = $eventCounters
                }
                $temporaryPath = "$healthPath.$PID.tmp"
                $json = $health | ConvertTo-Json -Depth 12 -Compress
                [IO.File]::WriteAllText($temporaryPath, $json, [Text.UTF8Encoding]::new($false))
                Move-Item -LiteralPath $temporaryPath -Destination $healthPath -Force
            } catch {
                try { if (Test-Path -LiteralPath $temporaryPath) { Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue } } catch { }
            }
        }

        function Get-ManagerWindowsDiagnosticsSnapshot {
            param([int]$Minutes = 30)
            try {
                $startTime = (Get-Date).AddMinutes(-1 * [Math]::Max(1, $Minutes))
                return @(
                    Get-WinEvent -FilterHashtable @{ LogName='Application'; StartTime=$startTime; Id=1000,1001,1002 } -MaxEvents 80 -ErrorAction Stop |
                        Where-Object { $_.ProviderName -in @('Application Error','Application Hang','Windows Error Reporting') } |
                        ForEach-Object {
                            $message = [string]$_.Message
                            $eventName = if ($message -match 'Event Name:\s*([^\r\n]+)') { [string]$matches[1].Trim() } else { '' }
                            $dumpPath = if ($message -match '(?im)(?:Attached files:.*?)(?:\\\\\?\\)?([^\r\n]*?(?:WATCHDOG|Crashpad)[^\r\n]*?\.dmp)') { [string]$matches[1].Trim() } else { '' }
                            $dumpTimestamp = $null
                            if ($dumpPath -and (Test-Path -LiteralPath $dumpPath)) {
                                try { $dumpTimestamp = (Get-Item -LiteralPath $dumpPath).LastWriteTime.ToUniversalTime().ToString('o') } catch { }
                            }
                            [ordered]@{
                                time_created = $_.TimeCreated.ToUniversalTime().ToString('o')
                                provider = [string]$_.ProviderName
                                event_id = [int]$_.Id
                                event_name = $eventName
                                p1 = if ($message -match '(?m)^\s*P1:\s*([^\r\n]*)') { [string]$matches[1].Trim() } else { '' }
                                p2 = if ($message -match '(?m)^\s*P2:\s*([^\r\n]*)') { [string]$matches[1].Trim() } else { '' }
                                dump_path = $dumpPath
                                dump_timestamp = $dumpTimestamp
                            }
                        }
                )
            } catch {
                return @([ordered]@{ error=$_.Exception.Message })
            }
        }

        function Get-ManagerCrashpadReportsSnapshot {
            param([Parameter(Mandatory)][string]$UserDataDirectory)
            $reportsPath = Join-Path $UserDataDirectory 'Crashpad\reports'
            if (-not (Test-Path -LiteralPath $reportsPath -PathType Container)) { return @() }
            try {
                return @(
                    Get-ChildItem -LiteralPath $reportsPath -File -ErrorAction Stop |
                        Sort-Object LastWriteTime -Descending |
                        Select-Object -First 20 |
                        ForEach-Object {
                            [ordered]@{
                                name = $_.Name
                                last_write_time = $_.LastWriteTime.ToUniversalTime().ToString('o')
                                length = [int64]$_.Length
                            }
                        }
                )
            } catch {
                return @([ordered]@{ error=$_.Exception.Message })
            }
        }

        function Add-EventCount {
            param([string]$Name)
            if (-not $eventCounters.ContainsKey($Name)) { $eventCounters[$Name] = 0 }
            $eventCounters[$Name] = [int]$eventCounters[$Name] + 1
        }

        function Get-ManagerProcessDiagnostics {
            param([Parameter(Mandatory)]$Instance)

            return @(
                Get-ManagerMatchingProcesses -Instance $Instance | ForEach-Object {
                    Get-CodexProcessDiagnosticSnapshot -Process $_
                }
            )
        }

        function Test-ManagerProcessMatchesInstance {
            param(
                [Parameter(Mandatory)]$Process,
                [Parameter(Mandatory)]$Instance
            )

            if (-not (Test-CodexProcessIsBrowserProcess -Process $Process)) {
                return $false
            }
            $expectedUserDataDir = Normalize-CodexPlusMatchPath -Path $Instance.UserDataDirectory
            if ($expectedUserDataDir) {
                return (Get-CodexProcessUserDataDirectory -Process $Process) -eq $expectedUserDataDir
            }
            return Test-CodexProcessHasRtlDebugPort -Process $Process -Port $Instance.Port
        }

        function Get-ManagerMatchingProcesses {
            param([Parameter(Mandatory)]$Instance)

            return @(
                Get-CodexDesktopProcesses | Where-Object {
                    Test-ManagerProcessMatchesInstance -Process $_ -Instance $Instance
                }
            )
        }

        function Set-ManagerNativeWindowTitle {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][int]$ProcessId,
                [Parameter(Mandatory)][int64]$WindowHandle
            )

            if (-not $Instance -or $WindowHandle -le 0) { return $false }
            $visibleHandles = @(Get-CodexVisibleWindowHandles -ProcessId $ProcessId)
            if ([IntPtr]$WindowHandle -notin $visibleHandles) { return $false }

            if (-not $Instance.WindowTitleOrdinals) {
                $Instance.WindowTitleOrdinals = [hashtable]::Synchronized(@{})
            }
            $handleKey = '{0}:{1}' -f $ProcessId, $WindowHandle
            $ordinal = 0
            if ($Instance.WindowTitleOrdinals.ContainsKey($handleKey)) {
                $ordinal = [int]$Instance.WindowTitleOrdinals[$handleKey]
            } else {
                $ordinal = Get-CodexNextWindowTitleOrdinal -ReservedOrdinals @($Instance.WindowTitleOrdinals.Values)
                $Instance.WindowTitleOrdinals[$handleKey] = $ordinal
            }

            $baseTitle = Get-CodexDesiredWindowTitle -Ordinal $ordinal -AgentTitle ([string]$Instance.AgentTitle)
            $nativeNotice = ([string]$Instance.PageHealthNativeNotice).Trim()
            $desiredTitle = if ($nativeNotice) { '{0} {1}' -f $nativeNotice, $baseTitle } else { $baseTitle }
            # All windows belonging to one registered agent share its stable
            # launcher key, regardless of their individual thread titles.
            $agentSeed = [string]$Instance.Key
            $isAgentWindow = Test-CodexPlusAgentLauncherKey -LauncherKey $Instance.Key
            $taskbarApplied = [bool](Set-CodexNativeWindowTaskbarIcon `
                -WindowHandle ([IntPtr]$WindowHandle) `
                -AgentWindow:$isAgentWindow `
                -NeedsInput:([bool]$Instance.TaskbarNeedsInput) `
                -ClearNeedsInput:([bool]$Instance.TaskbarNeedsInputKnown -and -not [bool]$Instance.TaskbarNeedsInput) `
                -Working:([bool]$Instance.TaskbarWorking) `
                -ClearWorking:([bool]$Instance.TaskbarWorkingKnown -and -not [bool]$Instance.TaskbarWorking) `
                -UnreadCount ([int]$Instance.TaskbarUnreadCount) `
                -ClearUnread:([bool]$Instance.TaskbarUnreadKnown -and [int]$Instance.TaskbarUnreadCount -le 0) `
                -AgentSeed $agentSeed `
                -StateMap $Instance.TaskbarWindowStates)
            $trackedTaskbarState = ''
            $trackedOverlayState = ''
            try {
                $stateKey = [string][int64]$WindowHandle
                if ($Instance.TaskbarWindowStates.ContainsKey($stateKey)) {
                    $trackedTaskbarState = [string]$Instance.TaskbarWindowStates[$stateKey]
                }
                $overlayStateKey = 'overlay:{0}' -f $stateKey
                if ($Instance.TaskbarWindowStates.ContainsKey($overlayStateKey)) {
                    $trackedOverlayState = [string]$Instance.TaskbarWindowStates[$overlayStateKey]
                }
            } catch { }
            $nativeLargeIcon = 0
            $nativeSmallIcon = 0
            try {
                if ('CodexPlusNativeTaskbarIcon' -as [type]) {
                    $nativeLargeIcon = [int64][CodexPlusNativeTaskbarIcon]::GetWindowIcon([IntPtr]$WindowHandle, $true)
                    $nativeSmallIcon = [int64][CodexPlusNativeTaskbarIcon]::GetWindowIcon([IntPtr]$WindowHandle, $false)
                }
            } catch { }
            if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
                Write-ManagerLog -Event 'taskbar-window-update' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    process_id=$ProcessId
                    window_handle=$WindowHandle
                    taskbar_applied=$taskbarApplied
                    taskbar_state=$trackedTaskbarState
                    taskbar_overlay_state=$trackedOverlayState
                    taskbar_needs_input=[bool]$Instance.TaskbarNeedsInput
                    taskbar_needs_input_count=[int]$Instance.TaskbarNeedsInputCount
                    taskbar_working=[bool]$Instance.TaskbarWorking
                    taskbar_working_count=[int]$Instance.TaskbarWorkingCount
                    taskbar_unread_count=[int]$Instance.TaskbarUnreadCount
                    native_large_icon=$nativeLargeIcon
                    native_small_icon=$nativeSmallIcon
                }
            }
            $changed = Set-CodexNativeWindowTitle -WindowHandle ([IntPtr]$WindowHandle) -Title $desiredTitle
            if ($changed) {
                Write-ManagerLog -Event 'native-window-title-assigned' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    process_id=$ProcessId
                    window_handle=$WindowHandle
                    title=$desiredTitle
                    ordinal=$ordinal
                }
            }
            return [bool]$changed
        }

        function Set-ManagerTaskbarNeedsInputState {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][bool]$NeedsInput,
                [int]$NeedsInputCount = 0,
                [bool]$Working = $false,
                [int]$WorkingCount = 0,
                [int]$UnreadCount = 0
            )

            if (-not $Instance) { return }
            $previousNeedsInput = [bool]$Instance.TaskbarNeedsInput
            $previousWorking = [bool]$Instance.TaskbarWorking
            $previousUnreadCount = [int]$Instance.TaskbarUnreadCount
            $nextUnreadCount = [Math]::Min(99, [Math]::Max(0, [int]$UnreadCount))
            $wasKnown = [bool]$Instance.TaskbarNeedsInputKnown -and [bool]$Instance.TaskbarWorkingKnown -and [bool]$Instance.TaskbarUnreadKnown
            $Instance.TaskbarNeedsInput = $NeedsInput
            $Instance.TaskbarNeedsInputKnown = $true
            $Instance.TaskbarNeedsInputCount = [Math]::Max(0, [int]$NeedsInputCount)
            $Instance.TaskbarWorking = $Working
            $Instance.TaskbarWorkingKnown = $true
            $Instance.TaskbarWorkingCount = [Math]::Max(0, [int]$WorkingCount)
            $Instance.TaskbarUnreadCount = $nextUnreadCount
            $Instance.TaskbarUnreadKnown = $true

            $matchingProcesses = @(Get-ManagerMatchingProcesses -Instance $Instance)
            $windowHandles = @()
            foreach ($process in $matchingProcesses) {
                $processWindowHandles = @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))
                $windowHandles += @($processWindowHandles | ForEach-Object { [int64]$_ })
                foreach ($windowHandle in $processWindowHandles) {
                    Set-ManagerNativeWindowTitle `
                        -Instance $Instance `
                        -ProcessId ([int]$process.ProcessId) `
                        -WindowHandle ([int64]$windowHandle) | Out-Null
                }
            }
            if (-not ($wasKnown -and $previousNeedsInput -eq $NeedsInput -and $previousWorking -eq $Working -and
                $previousUnreadCount -eq $Instance.TaskbarUnreadCount)) {
                Write-ManagerLog -Event 'taskbar-status-state' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    needs_input=$NeedsInput
                    needs_input_count=$Instance.TaskbarNeedsInputCount
                    working=$Working
                    working_count=$Instance.TaskbarWorkingCount
                    unread=($Instance.TaskbarUnreadCount -gt 0)
                    unread_count=$Instance.TaskbarUnreadCount
                    matching_process_count=$matchingProcesses.Count
                    window_count=$windowHandles.Count
                    window_handles=$windowHandles
                }
            }
        }

        function Set-ManagerNativePageHealthNotice {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][ValidateSet('incident','recovery-attempt','recovery-failed','recovered')][string]$Phase,
                [string]$IncidentId = ''
            )

            if (-not $Instance) { return }
            if ([string]$Instance.PageHealthNativeNoticePhase -eq $Phase -and
                [string]$Instance.PageHealthNativeNoticeIncidentId -eq $IncidentId) {
                return
            }

            $notice = switch ($Phase) {
                'incident' {
                    if ($Instance.PageHealthLastIncident -and [string]$Instance.PageHealthLastIncident.reason -eq 'snag-page') {
                        '[Codex Plus: page error]'
                    } else {
                        '[Codex Plus: window problem]'
                    }
                }
                'recovery-attempt' { '[Codex Plus: recovering window]' }
                'recovery-failed' { '[Codex Plus: window recovery failed]' }
                'recovered' { '[Codex Plus: window recovered]' }
            }
            $Instance.PageHealthNativeNotice = $notice
            $Instance.PageHealthNativeNoticePhase = $Phase
            $Instance.PageHealthNativeNoticeIncidentId = $IncidentId

            foreach ($process in @(Get-ManagerMatchingProcesses -Instance $Instance)) {
                foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))) {
                    Set-ManagerNativeWindowTitle `
                        -Instance $Instance `
                        -ProcessId ([int]$process.ProcessId) `
                        -WindowHandle ([int64]$windowHandle) | Out-Null
                }
            }
            Write-ManagerLog -Event 'page-health-native-notice' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                phase=$Phase
                incident_id=$IncidentId
                notice=$notice
            }

            if ($Phase -eq 'recovered') {
                Set-ManagerTask `
                    -Key ("page-health-native-notice-clear:$($Instance.Key)") `
                    -DelayMilliseconds 15000 `
                    -Kind 'page-health-native-notice-clear' `
                    -Data ([pscustomobject]@{ launcher_key=$Instance.Key; incident_id=$IncidentId })
            }
        }

        function Clear-ManagerNativePageHealthNotice {
            param(
                [Parameter(Mandatory)]$Instance,
                [string]$IncidentId = ''
            )

            if (-not $Instance) { return }
            if ([string]$Instance.PageHealthNativeNoticePhase -ne 'recovered' -or
                ([string]$IncidentId -and [string]$Instance.PageHealthNativeNoticeIncidentId -ne [string]$IncidentId)) {
                return
            }
            $Instance.PageHealthNativeNotice = ''
            $Instance.PageHealthNativeNoticePhase = ''
            $Instance.PageHealthNativeNoticeIncidentId = ''
            foreach ($process in @(Get-ManagerMatchingProcesses -Instance $Instance)) {
                foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))) {
                    Set-ManagerNativeWindowTitle `
                        -Instance $Instance `
                        -ProcessId ([int]$process.ProcessId) `
                        -WindowHandle ([int64]$windowHandle) | Out-Null
                }
            }
            Write-ManagerLog -Event 'page-health-native-notice-cleared' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                incident_id=$IncidentId
            }
        }

        function Set-ManagerInjectionFailureNotice {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][bool]$Failed
            )

            if (-not $Instance) { return }
            $phase = [string]$Instance.PageHealthNativeNoticePhase
            if ($Failed) {
                # Never overwrite a page-health incident notice that is already shown.
                if ($phase -and $phase -ne 'injection-failed') { return }
                if ($phase -eq 'injection-failed') { return }
                $Instance.PageHealthNativeNotice = '[Codex Plus: payload failed]'
                $Instance.PageHealthNativeNoticePhase = 'injection-failed'
            } else {
                if ($phase -ne 'injection-failed') { return }
                $Instance.PageHealthNativeNotice = ''
                $Instance.PageHealthNativeNoticePhase = ''
            }
            foreach ($process in @(Get-ManagerMatchingProcesses -Instance $Instance)) {
                foreach ($windowHandle in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId))) {
                    Set-ManagerNativeWindowTitle `
                        -Instance $Instance `
                        -ProcessId ([int]$process.ProcessId) `
                        -WindowHandle ([int64]$windowHandle) | Out-Null
                }
            }
        }

        function Get-ManagerProcessTreeDiagnostics {
            param([Parameter(Mandatory)]$Instance)

            $expectedUserDataDir = Normalize-CodexPlusMatchPath -Path $Instance.UserDataDirectory
            return @(
                Get-CodexDesktopProcesses | Where-Object {
                    $commandLine = ([string]$_.CommandLine).Replace('/', '\').ToLowerInvariant()
                    $profileMatch = -not $expectedUserDataDir -or $commandLine.Contains($expectedUserDataDir.ToLowerInvariant())
                    $portMatch = $commandLine.Contains("--remote-debugging-port=$($Instance.Port)".ToLowerInvariant())
                    $profileMatch -and ($portMatch -or $expectedUserDataDir)
                } | ForEach-Object {
                    $live = $null
                    try { $live = Get-Process -Id ([int]$_.ProcessId) -ErrorAction Stop } catch { }
                    $commandLine = [string]$_.CommandLine
                    [ordered]@{
                        process_id = [int]$_.ProcessId
                        parent_process_id = if ($null -ne $_.ParentProcessId) { [int]$_.ParentProcessId } else { 0 }
                        name = [string]$_.Name
                        process_role = if ($commandLine -match '(^|\s)--type=([^\s]+)') { $matches[2] } else { 'browser' }
                        process_alive = [bool]($live -and -not $live.HasExited)
                        responding = if ($live) { try { [bool]$live.Responding } catch { $null } } else { $false }
                        start_time = if ($live) { try { $live.StartTime.ToUniversalTime().ToString('o') } catch { $null } } else { $null }
                        cpu_time_seconds = if ($live) { try { [double]$live.CPU } catch { $null } } else { $null }
                        working_set_bytes = if ($live) { try { [int64]$live.WorkingSet64 } catch { $null } } else { $null }
                        thread_count = if ($live) { try { [int]$live.Threads.Count } catch { $null } } else { $null }
                    }
                }
            )
        }

        function Get-ManagerCdpDiagnostics {
            param(
                [Parameter(Mandatory)][int]$Port,
                [object[]]$KnownTargets = @()
            )

            $diagnostic = [ordered]@{
                port = $Port
                endpoint_reachable = $false
                version_ok = $false
                browser = ''
                protocol_version = ''
                target_count = 0
                codex_page_count = 0
                target_urls = @()
                error = ''
            }

            $base = "http://127.0.0.1:$Port"
            try {
                $version = Invoke-RestMethod -Uri "$base/json/version" -UseBasicParsing -TimeoutSec 2
                $diagnostic.endpoint_reachable = $true
                $diagnostic.version_ok = $true
                $diagnostic.browser = [string]$version.Browser
                $diagnostic.protocol_version = [string]$version.'Protocol-Version'
            } catch {
                $diagnostic.error = $_.Exception.Message
            }

            try {
                $knownTargetList = @($KnownTargets | ForEach-Object { $_ })
                $targets = if ($knownTargetList.Count -gt 0) {
                    $knownTargetList
                } else {
                    @(Get-CodexDevToolsTargets -Port $Port)
                }
                $targets = @($targets | ForEach-Object { $_ })
                $diagnostic.target_count = @($targets).Count
                $diagnostic.codex_page_count = @($targets | Where-Object {
                    $isLiveCodexTarget = $false
                    try { $isLiveCodexTarget = [bool](Test-CodexDevToolsTarget -Target $_) } catch { }
                    $isKnownCodexTarget = [string]$_.target_type -eq 'page' -and [string]$_.target_url -like 'app://*'
                    $isLiveCodexTarget -or $isKnownCodexTarget
                }).Count
                $diagnostic.target_urls = @($targets | ForEach-Object {
                    if ($_.url) { [string]$_.url } else { [string]$_.target_url }
                } | Where-Object { $_ } | Select-Object -First 20)
            } catch {
                if ([string]::IsNullOrWhiteSpace($diagnostic.error)) { $diagnostic.error = $_.Exception.Message }
            }

            [pscustomobject]$diagnostic
        }

        function Write-ManagerHeartbeat {
            $managerState.HeartbeatSequence = [int]$managerState.HeartbeatSequence + 1
            $instanceSummary = @(
                foreach ($instance in @($instances.Values)) {
                    $processDiagnostics = @(Get-ManagerProcessDiagnostics -Instance $instance)
                    $processTree = @(Get-ManagerProcessTreeDiagnostics -Instance $instance)
                    $visibleWinMeasure = @($processDiagnostics | ForEach-Object { $_.visible_window_count } | Measure-Object -Sum)
                    $visibleWinSum = if ($visibleWinMeasure) { [int]$visibleWinMeasure.Sum } else { 0 }
                    if ($instance.HasSeenWindow -and $visibleWinSum -eq 0) {
                        Set-ManagerTask -Key ("close:$($instance.Key)") -DelayMilliseconds 50 -Kind 'close-check' -Data $instance.Key
                    }
                    [ordered]@{
                        launcher_key = $instance.Key
                        port = $instance.Port
                        process_ids = @($instance.SeenProcessIds.Keys | ForEach-Object { [int]$_ })
                        visible_window_seen = [bool]$instance.HasSeenWindow
                        cdp_connected = [bool]$instance.CdpConnected
                        cdp_attempt = [int]$instance.CdpAttempt
                        browser_process_count = @($processDiagnostics | Where-Object { $_.process_role -eq 'browser' }).Count
                        visible_window_count = $visibleWinSum
                        window_titles = @($processDiagnostics | ForEach-Object { $_.windows } | ForEach-Object { $_.title } | Where-Object { $_ } | Select-Object -First 20)
                        process_tree_count = $processTree.Count
                        process_tree_roles = @(
                            $processTree |
                                ForEach-Object { [string]$_.process_role } |
                                Group-Object |
                                ForEach-Object { '{0}:{1}' -f $_.Name, $_.Count }
                        )
                    }
                }
            )
            Write-ManagerLog -Event 'manager-heartbeat' -Fields @{
                uptime_seconds = [Math]::Round(([DateTimeOffset]::UtcNow - $startedAt).TotalSeconds, 1)
                heartbeat_sequence = [int]$managerState.HeartbeatSequence
                manager_generation = $managerGeneration
                instance_count = $instances.Count
                instances = $instanceSummary
                scheduled_task_count = $scheduled.Count
                event_counters = $eventCounters
            }
            Write-ManagerHealth -State 'running'
            Set-ManagerTask -Key 'manager-heartbeat' -DelayMilliseconds 10000 -Kind 'manager-heartbeat' -Data $null
        }

        function Add-ProcessToManagerJob {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][int]$ProcessId
            )
            if ($Instance.AssignedProcessIds.ContainsKey([string]$ProcessId)) { return }
            $assigned = $false
            $assignmentError = $null
            try {
                $assigned = [bool](Add-CodexPlusProcessToJob -JobHandle $Instance.JobHandle -ProcessId $ProcessId)
            } catch {
                $assignmentError = $_.Exception.Message
            }
            $Instance.AssignedProcessIds[[string]$ProcessId] = $assigned
            Write-ManagerLog -Event 'job-process-assignment' -Fields @{
                launcher_key = $Instance.Key
                port = $Instance.Port
                process_id = $ProcessId
                assigned = $assigned
                assignment_error = $assignmentError
                job_handle_zero = ($Instance.JobHandle -eq [IntPtr]::Zero)
            }
        }

        function Set-ManagerTask {
            param([string]$Key, [int]$DelayMilliseconds, [string]$Kind, $Data)
            $scheduled[$Key] = [pscustomobject]@{
                Key = $Key
                Due = [DateTime]::UtcNow.AddMilliseconds([Math]::Max(0, $DelayMilliseconds))
                Kind = $Kind
                Data = $Data
            }
            [void]$shared.Signal.Set()
        }

        function Remove-ManagerTask {
            param([string]$Key)
            if ($scheduled.ContainsKey($Key)) { $scheduled.Remove($Key) }
        }

        function Stop-CdpWorker {
            param($Instance)
            if (-not $Instance) { return }
            try { if ($Instance.CdpCancellation) { $Instance.CdpCancellation.Cancel() } } catch { }
            try { if ($Instance.CdpPowerShell) { $Instance.CdpPowerShell.Dispose() } } catch { }
            try { if ($Instance.CdpCancellation) { $Instance.CdpCancellation.Dispose() } } catch { }
            $Instance.CdpPowerShell = $null
            $Instance.CdpCancellation = $null
            $Instance.CdpConnected = $false
            $Instance.CdpStarting = $false
        }

        function Start-CdpWorker {
            param($Instance)
            if (-not $Instance) { return }
            Stop-CdpWorker -Instance $Instance
            $cancellation = [Threading.CancellationTokenSource]::new()
            $worker = [PowerShell]::Create()
            $workerScript = @'
param($Shared, [int]$Port, [string]$LauncherKey, $Cancellation)
function Publish($Message) {
    [void]$Shared.Queue.Enqueue($Message)
    [void]$Shared.Signal.Set()
}
$client = $null
$disconnectPublished = $false
$disconnectReason = 'unknown'
$targetInfoState = @{}
function Send-CdpJson {
    param($Value)
    $json = $Value | ConvertTo-Json -Compress -Depth 20
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $client.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, $Cancellation.Token).GetAwaiter().GetResult()
}
    try {
        $version = Invoke-RestMethod -Uri ("http://127.0.0.1:{0}/json/version" -f $Port) -TimeoutSec 2
        if (-not $version.webSocketDebuggerUrl) { throw 'Browser WebSocket URL was not published.' }
        $client = [Net.WebSockets.ClientWebSocket]::new()
    # Chromium can publish the debug port before its browser WebSocket is
    # ready. Bound the initial handshake so a slow/new port does not hold the
    # manager's retry loop for the platform's much longer socket timeout.
    $connectCancellation = [Threading.CancellationTokenSource]::CreateLinkedTokenSource($Cancellation.Token)
    try {
        $connectCancellation.CancelAfter(3000)
        $client.ConnectAsync([Uri]$version.webSocketDebuggerUrl, $connectCancellation.Token).GetAwaiter().GetResult()
    } finally {
        $connectCancellation.Dispose()
    }
    # Target discovery reports page creation without attaching a debugger to
    # every renderer. Keep the browser session observational: Codex's browser
    # annotation flow owns the debugger for the selected page, and a competing
    # automatic target attachment can leave that page paused after selection.
    Send-CdpJson ([ordered]@{ id = 1; method = 'Target.setDiscoverTargets'; params = [ordered]@{ discover = $true } })
    Publish ([pscustomobject]@{ kind='cdp-connected'; launcher_key=$LauncherKey; port=$Port })
    $buffer = New-Object byte[] 65536
    while (-not $Cancellation.IsCancellationRequested -and $client.State -eq [Net.WebSockets.WebSocketState]::Open) {
        $bytes = [Collections.Generic.List[byte]]::new()
        do {
            $result = $client.ReceiveAsync([ArraySegment[byte]]::new($buffer), $Cancellation.Token).GetAwaiter().GetResult()
            if ($result.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) {
                $disconnectReason = 'remote-close'
                break
            }
            if ($result.Count -gt 0) { $bytes.AddRange([byte[]]$buffer[0..($result.Count - 1)]) }
        } while (-not $result.EndOfMessage)
        if ($result.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) { break }
        if ($bytes.Count -eq 0) { continue }
        try { $message = [Text.Encoding]::UTF8.GetString($bytes.ToArray()) | ConvertFrom-Json } catch { continue }
        if ([string]$message.method -eq 'Target.attachedToTarget') {
            $attachedTargetInfo = $message.params.targetInfo
            if ($attachedTargetInfo -and $attachedTargetInfo.targetId) {
                $targetInfoState[[string]$attachedTargetInfo.targetId] = [pscustomobject]@{
                    type = [string]$attachedTargetInfo.type
                    url = [string]$attachedTargetInfo.url
                }
            }
            Publish ([pscustomobject]@{
                kind='cdp-target'
                launcher_key=$LauncherKey
                method=[string]$message.method
                target_id=if ($attachedTargetInfo) { [string]$attachedTargetInfo.targetId } else { '' }
                target_type=if ($attachedTargetInfo) { [string]$attachedTargetInfo.type } else { '' }
                target_url=if ($attachedTargetInfo) { [string]$attachedTargetInfo.url } else { '' }
                params=$message.params
            })
        } elseif ([string]$message.method -eq 'Target.targetInfoChanged') {
            $changedTargetInfo = $message.params.targetInfo
            if (-not $changedTargetInfo) { continue }
            $changedTargetId = [string]$changedTargetInfo.targetId
            $changedTargetType = [string]$changedTargetInfo.type
            $changedTargetUrl = [string]$changedTargetInfo.url
            $previousTargetInfo = if ($changedTargetId) { $targetInfoState[$changedTargetId] } else { $null }
            # Chromium also emits targetInfoChanged for title, favicon, and
            # other metadata changes. Plus only needs the target identity and
            # URL to decide whether a renderer needs injection/reconciliation;
            # suppress metadata-only notifications before they enter the
            # manager queue. This keeps the persistent CDP observer without
            # turning every page title update into PowerShell work and disk IO.
            if ($previousTargetInfo -and
                [string]$previousTargetInfo.type -eq $changedTargetType -and
                [string]$previousTargetInfo.url -eq $changedTargetUrl) {
                continue
            }
            if ($changedTargetId) {
                $targetInfoState[$changedTargetId] = [pscustomobject]@{
                    type = $changedTargetType
                    url = $changedTargetUrl
                }
            }
            Publish ([pscustomobject]@{
                kind='cdp-target'
                launcher_key=$LauncherKey
                method=[string]$message.method
                target_id=if ($changedTargetInfo) { [string]$changedTargetInfo.targetId } else { '' }
                target_type=if ($changedTargetInfo) { [string]$changedTargetInfo.type } else { '' }
                target_url=if ($changedTargetInfo) { [string]$changedTargetInfo.url } else { '' }
                params=$message.params
            })
        } elseif ([string]$message.method -eq 'Target.targetDestroyed') {
            $destroyedTargetId = [string]$message.params.targetId
            if ($destroyedTargetId) { $targetInfoState.Remove($destroyedTargetId) }
            Publish ([pscustomobject]@{
                kind='cdp-target'
                launcher_key=$LauncherKey
                method=[string]$message.method
                target_id=$destroyedTargetId
                target_type=''
                target_url=''
                params=$message.params
            })
        } elseif ([string]$message.method -like 'Target.*') {
            $targetInfo = $message.params.targetInfo
            if ($targetInfo -and $targetInfo.targetId) {
                $targetInfoState[[string]$targetInfo.targetId] = [pscustomobject]@{
                    type = [string]$targetInfo.type
                    url = [string]$targetInfo.url
                }
            }
            Publish ([pscustomobject]@{
                kind='cdp-target'
                launcher_key=$LauncherKey
                method=[string]$message.method
                target_id=if ($targetInfo) { [string]$targetInfo.targetId } else { [string]$message.params.targetId }
                target_type=if ($targetInfo) { [string]$targetInfo.type } else { '' }
                target_url=if ($targetInfo) { [string]$targetInfo.url } else { '' }
                params=$message.params
            })
        } elseif ([string]$message.method -eq 'Inspector.detached') {
            Publish ([pscustomobject]@{
                kind='cdp-inspector-detached'
                launcher_key=$LauncherKey
                reason='inspector-detached'
                error=[string]$message.params.reason
            })
        }
    }
} catch {
    if (-not $Cancellation.IsCancellationRequested) {
        $disconnectReason = 'error'
        Publish ([pscustomobject]@{ kind='cdp-disconnected'; launcher_key=$LauncherKey; reason=$disconnectReason; error=$_.Exception.Message })
        $disconnectPublished = $true
    }
} finally {
    if (-not $Cancellation.IsCancellationRequested -and -not $disconnectPublished) {
        Publish ([pscustomobject]@{ kind='cdp-disconnected'; launcher_key=$LauncherKey; reason=$disconnectReason; error='' })
    }
    try { if ($client) { $client.Dispose() } } catch { }
}
'@
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument([int]$Instance.Port).AddArgument([string]$Instance.Key).AddArgument($cancellation)
            $Instance.CdpCancellation = $cancellation
            $Instance.CdpPowerShell = $worker
            $Instance.CdpAsync = $worker.BeginInvoke()
            $Instance.CdpStarting = $true
            $Instance.CdpAttempt += 1
            Add-EventCount 'cdp_worker_started'
        }

        function Stop-RefreshWorker {
            param($Instance)
            if (-not $Instance) { return }
            try { if ($Instance.RefreshPowerShell) { $Instance.RefreshPowerShell.Dispose() } } catch { }
            $Instance.RefreshPowerShell = $null
            $Instance.RefreshAsync = $null
            $Instance.RefreshRunning = $false
        }

        function Start-CdpTargetInjection {
            param(
                $Instance,
                [string]$TargetId,
                [string]$TargetUrl
            )
            if (-not $Instance -or [string]::IsNullOrWhiteSpace($TargetId)) { return }
            if ($Instance.InjectedTargetIds.ContainsKey($TargetId) -or $Instance.InjectingTargetIds.ContainsKey($TargetId)) { return }
            if ($Instance.InjectionFailedAt -and $Instance.InjectionFailedAt.ContainsKey($TargetId) -and
                ([DateTime]::UtcNow - [DateTime]$Instance.InjectionFailedAt[$TargetId]).TotalSeconds -lt 30) { return }

            $Instance.InjectingTargetIds[$TargetId] = $true
            $skipNewDocumentInstall = $Instance.DocumentScriptInstalledTargetIds.ContainsKey($TargetId)
            $worker = [PowerShell]::Create()
            $workerScript = @'
param($Shared, [string]$LauncherKey, [int]$Port, [string]$TargetId, [string]$TargetUrl, [string]$PatchScript, $InjectedTargetIds, $InjectingTargetIds, $DocumentScriptInstalledTargetIds, [bool]$SkipNewDocumentInstall)
$errorMessage = $null
try {
    . $PatchScript -SkipMain
    $payload = Get-CodexPlusPayloadBundle
    $target = [pscustomobject]@{
        id = $TargetId
        type = 'page'
        url = $TargetUrl
        title = ''
        webSocketDebuggerUrl = "ws://127.0.0.1:$Port/devtools/page/$TargetId"
    }
    Invoke-CodexPlusInjectionForTarget -Target $target -Payload $Payload -SkipNewDocumentInstall:$SkipNewDocumentInstall
    $InjectedTargetIds[$TargetId] = $true
    if (-not $SkipNewDocumentInstall) { $DocumentScriptInstalledTargetIds[$TargetId] = $true }
} catch {
    $errorMessage = $_.Exception.Message
} finally {
    $InjectingTargetIds.Remove($TargetId)
    [void]$Shared.Queue.Enqueue([pscustomobject]@{
        kind = 'cdp-injection-complete'
        launcher_key = $LauncherKey
        target_id = $TargetId
        target_url = $TargetUrl
        error = $errorMessage
    })
    [void]$Shared.Signal.Set()
}
'@
            $patchScript = Join-Path $runtimeRoot 'patch.ps1'
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument([string]$Instance.Key).AddArgument([int]$Instance.Port).AddArgument($TargetId).AddArgument($TargetUrl).AddArgument($patchScript).AddArgument($Instance.InjectedTargetIds).AddArgument($Instance.InjectingTargetIds).AddArgument($Instance.DocumentScriptInstalledTargetIds).AddArgument([bool]$skipNewDocumentInstall)
            $async = $worker.BeginInvoke()
            $Instance.InjectionWorkers[$TargetId] = [pscustomobject]@{ Worker = $worker; Async = $async }
        }

        function Get-ManagerVerifiedPayloadTargetCount {
            param([Parameter(Mandatory)]$Instance)
            $expectedPayloadVersion = Get-CodexPlusPayloadBundleVersion
            return @($Instance.PageHealthTargetResults.Values | Where-Object {
                [string]$_.target_url -eq 'app://-/index.html' -and
                [string]$_.status -eq 'responsive' -and
                [string]$_.payload_version -eq $expectedPayloadVersion
            }).Count
        }

        function Reconcile-CdpTargets {
            param([Parameter(Mandatory)]$Instance)
            if (-not $Instance) { return }
            # The event stream can miss the new top-level page when the initial
            # browser WebSocket handshake times out. The HTTP target list is an
            # authoritative fallback for renderer readiness and injection.
            $targets = @(Get-CodexDevToolsTargets -Port $Instance.Port)
            $validTargets = @($targets | Where-Object { Test-CodexDevToolsTarget -Target $_ })
            Write-ManagerLog -Event 'target-reconcile' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                target_count=$targets.Count
                app_page_target_count=$validTargets.Count
            }
            foreach ($target in $validTargets) {
                $targetId = [string]$target.id
                $targetUrl = [string]$target.url
                if (-not $targetId -or [string]::IsNullOrWhiteSpace($targetUrl)) { continue }
                # Launch readiness previously depended only on a Target.*
                # WebSocket event. Reconciliation can already see and inject
                # this real page, so record the same readiness signal here.
                $Instance.HasSeenTarget = $true
                Start-CdpTargetInjection -Instance $Instance -TargetId $targetId -TargetUrl $targetUrl
                if (-not $Instance.KnownTargetUrls.ContainsKey($targetId) -or [string]$Instance.KnownTargetUrls[$targetId] -ne $targetUrl) {
                    $Instance.KnownTargetUrls[$targetId] = $targetUrl
                }
            }
        }

        function Update-ManagerTaskbarReportedState {
            param($Instance)
            $needsInputCount = 0
            $workingCount = 0
            $unreadCount = 0
            foreach ($report in @($Instance.TaskbarTargetStates.Values)) {
                $needsInputCount = [Math]::Max($needsInputCount, [int]$report.NeedsInputCount)
                $workingCount = [Math]::Max($workingCount, [int]$report.WorkingCount)
                $unreadCount = [Math]::Max($unreadCount, [int]$report.UnreadCount)
            }
            Set-ManagerTaskbarNeedsInputState `
                -Instance $Instance `
                -NeedsInput:($needsInputCount -gt 0) `
                -NeedsInputCount $needsInputCount `
                -Working:($workingCount -gt 0) `
                -WorkingCount $workingCount `
                -UnreadCount $unreadCount
        }

        function Receive-ManagerTaskbarReport {
            param($Instance, [string]$TargetId, $State)
            $count = 0
            $workingCount = 0
            $unreadCount = 0
            if (-not $Instance.KnownTargetUrls.ContainsKey($TargetId) -or
                -not [int]::TryParse([string]$State.needs_input_count, [ref]$count) -or
                $count -lt 0 -or $count -gt 100000 -or
                $State.needs_input -isnot [bool] -or
                [bool]$State.needs_input -ne ($count -gt 0)) { return $false }
            if ($null -ne $State.working_count -and
                (-not [int]::TryParse([string]$State.working_count, [ref]$workingCount) -or
                 $workingCount -lt 0 -or $workingCount -gt 100000)) { return $false }
            if ($null -ne $State.working -and $State.working -isnot [bool]) { return $false }
            if ($null -ne $State.working -and [bool]$State.working -ne ($workingCount -gt 0)) { return $false }
            if ($null -ne $State.unread_count -and
                (-not [int]::TryParse([string]$State.unread_count, [ref]$unreadCount) -or
                 $unreadCount -lt 0 -or $unreadCount -gt 100000)) { return $false }
            if ($null -ne $State.unread -and $State.unread -isnot [bool]) { return $false }
            if ($null -ne $State.unread -and [bool]$State.unread -ne ($unreadCount -gt 0)) { return $false }
            if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
                Write-ManagerLog -Event 'taskbar-state-reported' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    target_id=$TargetId
                    needs_input_count=$count
                    working_count=$workingCount
                    unread_count=$unreadCount
                    working_diagnostics=$State.working_diagnostics
                }
            }
            $Instance.TaskbarTargetStates[$TargetId] = @{
                NeedsInputCount=$count
                WorkingCount=$workingCount
                UnreadCount=$unreadCount
                WorkingDiagnostics=$State.working_diagnostics
                UpdatedAt=[DateTime]::UtcNow
            }
            Update-ManagerTaskbarReportedState -Instance $Instance
            return $true
        }

        function Stop-TaskbarStateReporter {
            param($Instance, [string]$TargetId)
            $reporter = $Instance.TaskbarReporters[$TargetId]
            if (-not $reporter) { return }
            try { $reporter.Cancellation.Cancel() } catch { }
            try { $reporter.Worker.Dispose() } catch { }
            try { $reporter.Cancellation.Dispose() } catch { }
            $Instance.TaskbarReporters.Remove($TargetId)
        }

        function Start-TaskbarStateReporter {
            param($Instance, [string]$TargetId)
            $existing = $Instance.TaskbarReporters[$TargetId]
            if ($existing -and -not $existing.Async.IsCompleted) { return }
            Stop-TaskbarStateReporter -Instance $Instance -TargetId $TargetId
            $cancellation = [Threading.CancellationTokenSource]::new()
            $worker = [PowerShell]::Create()
            $generation = [guid]::NewGuid().ToString('N')
            $workerScript = @'
param($Shared, [int]$Port, [string]$LauncherKey, [string]$TargetId, [string]$Generation, $Cancellation)
$client = [Net.WebSockets.ClientWebSocket]::new()
$requestById = @{}
$diagnosticLastSeen = @{}
$diagnosticWindowStartedAt = [DateTimeOffset]::UtcNow
$diagnosticWindowCount = 0
function Send($Value) {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Value | ConvertTo-Json -Depth 12 -Compress))
    $client.SendAsync([ArraySegment[byte]]::new($bytes), [Net.WebSockets.WebSocketMessageType]::Text, $true, $Cancellation.Token).GetAwaiter().GetResult()
}
function Get-SafeDiagnosticUrl([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    try {
        $uri = [Uri]$Value
        if (-not $uri.IsAbsoluteUri -or $uri.Scheme -notin @('http','https','app')) { return '' }
        $path = [regex]::Replace($uri.AbsolutePath, '(?i)(?<=/)[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}(?=/|$)', ':id')
        $path = [regex]::Replace($path, '(?<=/)[A-Za-z0-9_-]{24,}(?=/|$)', ':id')
        $path = [regex]::Replace($path, '\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b', ':email', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        return ('{0}://{1}{2}' -f $uri.Scheme.ToLowerInvariant(), $uri.Authority, $path)
    } catch {
        return ''
    }
}
function Get-SafeDiagnosticText([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    $text = [regex]::Replace($Value, '[\r\n\t]+', ' ')
    $text = [regex]::Replace($text, '(?i)\bBearer\s+[^\s,;]+', 'Bearer [redacted]')
    $text = [regex]::Replace($text, '(?i)\b(?:authorization|access[_-]?token|refresh[_-]?token|api[_-]?key|password)\b\s*[:=]\s*["'']?[^\s,"'']+', '[redacted]')
    $text = [regex]::Replace($text, '\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b', '[email]', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $text = [regex]::Replace($text, '\b[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\b', '[id]', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $text = [regex]::Replace($text, '(?:https?|app)://[^\s]+', '[url]', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($text.Length -gt 320) { $text = $text.Substring(0, 320) }
    return $text
}
function Publish-PageDiagnostic {
    param(
        [string]$Category,
        [string]$Type,
        [string]$Text = '',
        [string]$Url = '',
        [string]$Method = '',
        [string]$ResourceType = '',
        [int]$StatusCode = 0,
        [string]$ErrorText = '',
        [string]$BlockedReason = '',
        [bool]$Canceled = $false,
        [int]$LineNumber = -1,
        [int]$ColumnNumber = -1,
        [string]$Source = '',
        [string]$Level = ''
    )
    $now = [DateTimeOffset]::UtcNow
    if (($now - $diagnosticWindowStartedAt).TotalSeconds -ge 60) {
        $diagnosticWindowStartedAt = $now
        $diagnosticWindowCount = 0
        $diagnosticLastSeen.Clear()
    }
    if ($diagnosticWindowCount -ge 60) { return }
    $signature = '{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}' -f $Category,$Type,$Text,$Url,$Method,$StatusCode,$ErrorText,$BlockedReason
    $previousAt = $diagnosticLastSeen[$signature]
    if ($previousAt -and ($now - $previousAt).TotalSeconds -lt 10) { return }
    $diagnosticLastSeen[$signature] = $now
    if ($diagnosticLastSeen.Count -gt 200) { $diagnosticLastSeen.Clear() }
    $diagnosticWindowCount++
    [void]$Shared.Queue.Enqueue([pscustomobject]@{
        kind='page-health-diagnostic'
        launcher_key=$LauncherKey
        port=$Port
        target_id=$TargetId
        generation=$Generation
        captured_at=[DateTimeOffset]::UtcNow.ToString('o')
        category=$Category
        diagnostic_type=$Type
        message=(Get-SafeDiagnosticText $Text)
        url=(Get-SafeDiagnosticUrl $Url)
        method=$Method
        resource_type=$ResourceType
        status_code=$StatusCode
        error_text=(Get-SafeDiagnosticText $ErrorText)
        blocked_reason=$BlockedReason
        canceled=$Canceled
        line_number=$LineNumber
        column_number=$ColumnNumber
        source=$Source
        level=$Level
    })
    [void]$Shared.Signal.Set()
}
try {
    $connect = [Threading.CancellationTokenSource]::CreateLinkedTokenSource($Cancellation.Token)
    try {
        $connect.CancelAfter(3000)
        $client.ConnectAsync([Uri]"ws://127.0.0.1:$Port/devtools/page/$TargetId", $connect.Token).GetAwaiter().GetResult()
    } finally { $connect.Dispose() }
    # Attach only to this injected app page. Never use browser-wide auto-attach,
    # which interferes with the debugger owned by Codex's browser annotation UI.
    $install = @"
(() => {
  if (!location.href.startsWith('app://-/')) return;
  {
    if (window.__codexPlusTaskbarReporter) window.removeEventListener('codex-plus-taskbar-state', window.__codexPlusTaskbarReporter);
    window.__codexPlusTaskbarObserver?.disconnect();
    window.__codexPlusTaskbarObserver = null;
    window.__codexPlusTaskbarReporter = () => {
      try {
        if (typeof window.__codexPlusReportTaskbar !== 'function') return;
        const api = window.__CODEX_PLUS_SIDEBAR_PAGING;
        const needsInputCount = typeof api?.getTaskbarNeedsInputCount === 'function'
          ? api.getTaskbarNeedsInputCount()
          : document.querySelectorAll('[data-codex-plus-thread-needs-input="true"]').length;
         const workingCount = typeof api?.getTaskbarWorkingThreadCount === 'function'
           ? api.getTaskbarWorkingThreadCount()
           : document.querySelectorAll('[data-codex-plus-thread-working="true"]').length;
         const workingDiagnostics = typeof api?.getTaskbarWorkingDiagnostics === 'function'
           ? api.getTaskbarWorkingDiagnostics()
           : null;
         const unreadCount = typeof api?.getTaskbarUnreadCount === 'function'
           ? api.getTaskbarUnreadCount()
           : document.querySelectorAll('[data-codex-plus-thread-unread="true"]').length;
        const state = JSON.stringify({
          needs_input:needsInputCount>0,
          needs_input_count:needsInputCount,
           working:workingCount>0,
           working_count:workingCount,
           working_diagnostics:workingDiagnostics,
           unread:unreadCount>0,
           unread_count:unreadCount
        });
        if (window.__codexPlusTaskbarReporter.last === state) return;
        window.__codexPlusReportTaskbar(state);
        window.__codexPlusTaskbarReporter.last = state;
      } catch {}
    };
    window.addEventListener('codex-plus-taskbar-state', window.__codexPlusTaskbarReporter);
    // Pages opened before this runtime version do not emit the change event.
    // Observe only marker changes/removal there, coalescing reconciliation bursts.
    const observe = () => {
      if (!document.documentElement || window.__codexPlusTaskbarObserver) return;
      let pending = false;
      const selector = '[data-codex-plus-thread-needs-input], [data-codex-plus-thread-working], [data-codex-plus-thread-unread], [data-codex-plus-thread-unread-indicator]';
      window.__codexPlusTaskbarObserver = new MutationObserver(records => {
        const changed = records.some(record => record.type === 'attributes' ||
          [...record.addedNodes, ...record.removedNodes].some(node =>
            node.nodeType === 1 && (node.matches(selector) || node.querySelector(selector))));
        if (!changed || pending) return;
        pending = true;
        setTimeout(() => { pending=false; window.__codexPlusTaskbarReporter(); }, 0);
      });
      window.__codexPlusTaskbarObserver.observe(document.documentElement, {
        subtree:true, childList:true, attributes:true,
        attributeFilter:[
          'data-codex-plus-thread-needs-input',
          'data-codex-plus-thread-working',
          'data-codex-plus-thread-unread',
          'data-codex-plus-thread-unread-indicator'
        ]
      });
    };
    observe();
    if (!document.documentElement) document.addEventListener('DOMContentLoaded', observe, {once:true});
  }
  window.__codexPlusTaskbarReporter.last = null;
  window.__codexPlusTaskbarReporter();
})()
"@
    Send @{ id=1; method='Runtime.addBinding'; params=@{ name='__codexPlusReportTaskbar' } }
    Send @{ id=2; method='Page.addScriptToEvaluateOnNewDocument'; params=@{ source=$install } }
    Send @{ id=3; method='Runtime.evaluate'; params=@{ expression=$install } }
    Send @{ id=4; method='Runtime.enable'; params=@{} }
    Send @{ id=5; method='Log.enable'; params=@{} }
    Send @{ id=6; method='Network.enable'; params=@{ maxTotalBufferSize=1048576; maxResourceBufferSize=262144; maxPostDataSize=0 } }
    $buffer = New-Object byte[] 65536
    while (-not $Cancellation.IsCancellationRequested -and $client.State -eq [Net.WebSockets.WebSocketState]::Open) {
        $bytes = [Collections.Generic.List[byte]]::new()
        do {
            $result = $client.ReceiveAsync([ArraySegment[byte]]::new($buffer), $Cancellation.Token).GetAwaiter().GetResult()
            if ($result.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) { return }
            if ($result.Count -gt 0) { $bytes.AddRange([byte[]]$buffer[0..($result.Count-1)]) }
            if ($bytes.Count -gt 1048576) { throw 'Taskbar report exceeds message limit.' }
        } while (-not $result.EndOfMessage)
        $message = [Text.Encoding]::UTF8.GetString($bytes.ToArray()) | ConvertFrom-Json
        if ($message.error) { throw ($message.error | ConvertTo-Json -Compress) }
        if ($message.method -eq 'Runtime.bindingCalled' -and $message.params.name -eq '__codexPlusReportTaskbar') {
            try { $state = $message.params.payload | ConvertFrom-Json } catch { continue }
            [void]$Shared.Queue.Enqueue([pscustomobject]@{
                kind='taskbar-state-reported'; launcher_key=$LauncherKey; target_id=$TargetId
                generation=$Generation; state=$state
            })
            [void]$Shared.Signal.Set()
        } elseif ($message.method -eq 'Network.requestWillBeSent') {
            $requestId = [string]$message.params.requestId
            $request = $message.params.request
            if ($requestId -and $request) {
                $requestById[$requestId] = [pscustomobject]@{
                    url=(Get-SafeDiagnosticUrl ([string]$request.url))
                    method=[string]$request.method
                    resource_type=[string]$message.params.type
                }
                if ($requestById.Count -gt 500) { $requestById.Clear() }
            }
        } elseif ($message.method -eq 'Network.responseReceived') {
            $requestId = [string]$message.params.requestId
            $requestInfo = $requestById[$requestId]
            $response = $message.params.response
            $statusCode = 0
            try { $statusCode = [int][Math]::Round([double]$response.status) } catch { }
            if ($statusCode -ge 400) {
                Publish-PageDiagnostic `
                    -Category 'network' `
                    -Type 'http-error' `
                    -Url $(if ($requestInfo) { [string]$requestInfo.url } else { [string]$response.url }) `
                    -Method $(if ($requestInfo) { [string]$requestInfo.method } else { '' }) `
                    -ResourceType $(if ($requestInfo) { [string]$requestInfo.resource_type } else { [string]$message.params.type }) `
                    -StatusCode $statusCode
            }
            if ($requestId) { [void]$requestById.Remove($requestId) }
        } elseif ($message.method -eq 'Network.loadingFailed') {
            $requestId = [string]$message.params.requestId
            $requestInfo = $requestById[$requestId]
            Publish-PageDiagnostic `
                -Category 'network' `
                -Type 'request-failed' `
                -Url $(if ($requestInfo) { [string]$requestInfo.url } else { '' }) `
                -Method $(if ($requestInfo) { [string]$requestInfo.method } else { '' }) `
                -ResourceType $(if ($requestInfo) { [string]$requestInfo.resource_type } else { '' }) `
                -ErrorText ([string]$message.params.errorText) `
                -BlockedReason ([string]$message.params.blockedReason) `
                -Canceled ([bool]$message.params.canceled)
            if ($requestId) { [void]$requestById.Remove($requestId) }
        } elseif ($message.method -eq 'Log.entryAdded') {
            $entry = $message.params.entry
            if ($entry -and [string]$entry.level -eq 'error') {
                Publish-PageDiagnostic `
                    -Category 'console' `
                    -Type 'console-error' `
                    -Text ([string]$entry.text) `
                    -Url ([string]$entry.url) `
                    -Source ([string]$entry.source) `
                    -Level ([string]$entry.level) `
                    -LineNumber ([int]$entry.lineNumber)
            }
        } elseif ($message.method -eq 'Runtime.exceptionThrown') {
            $details = $message.params.exceptionDetails
            if ($details) {
                $exceptionText = [string]$details.text
                if ($details.exception -and $details.exception.description) {
                    $exceptionText = '{0}: {1}' -f $exceptionText, [string]$details.exception.description
                }
                $exceptionUrl = [string]$details.url
                $lineNumber = [int]$details.lineNumber
                $columnNumber = [int]$details.columnNumber
                if ($details.stackTrace -and @($details.stackTrace.callFrames).Count -gt 0) {
                    $frame = $details.stackTrace.callFrames[0]
                    if (-not $exceptionUrl) { $exceptionUrl = [string]$frame.url }
                    if ($lineNumber -lt 0) { $lineNumber = [int]$frame.lineNumber }
                    if ($columnNumber -lt 0) { $columnNumber = [int]$frame.columnNumber }
                }
                Publish-PageDiagnostic `
                    -Category 'javascript' `
                    -Type 'uncaught-exception' `
                    -Text $exceptionText `
                    -Url $exceptionUrl `
                    -LineNumber $lineNumber `
                    -ColumnNumber $columnNumber
            }
        }
    }
} catch {
    if (-not $Cancellation.IsCancellationRequested) {
        [void]$Shared.Queue.Enqueue([pscustomobject]@{
            kind='taskbar-reporter-error'; launcher_key=$LauncherKey; target_id=$TargetId; error=$_.Exception.Message
        })
        [void]$Shared.Signal.Set()
    }
} finally { $client.Dispose() }
'@
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument([int]$Instance.Port).AddArgument([string]$Instance.Key).AddArgument($TargetId).AddArgument($generation).AddArgument($cancellation)
            $Instance.TaskbarReporters[$TargetId] = @{ Worker=$worker; Cancellation=$cancellation; Generation=$generation; Async=$worker.BeginInvoke() }
        }

        function Stop-TaskbarNeedsInputScanWorker {
            param($Instance)
            if (-not $Instance) { return }
            try {
                if ($Instance.TaskbarNeedsInputScanPowerShell -and
                    $Instance.TaskbarNeedsInputScanAsync -and
                    -not $Instance.TaskbarNeedsInputScanAsync.IsCompleted) {
                    $Instance.TaskbarNeedsInputScanPowerShell.Stop()
                }
            } catch { }
            try { if ($Instance.TaskbarNeedsInputScanPowerShell) { $Instance.TaskbarNeedsInputScanPowerShell.Dispose() } } catch { }
            $Instance.TaskbarNeedsInputScanPowerShell = $null
            $Instance.TaskbarNeedsInputScanAsync = $null
            $Instance.TaskbarNeedsInputScanRunning = $false
            $Instance.TaskbarNeedsInputScanPending = $false
            $Instance.TaskbarNeedsInputScanStartedAt = [DateTime]::MinValue
            $Instance.TaskbarNeedsInputScanRunId = ''
        }

        function Start-TaskbarNeedsInputScan {
            param($Instance)
            if (-not $Instance) { return }
            foreach ($targetId in @($Instance.InjectedTargetIds.Keys)) {
                Start-TaskbarStateReporter -Instance $Instance -TargetId ([string]$targetId)
            }
            if ($Instance.TaskbarNeedsInputScanRunning -and
                $Instance.TaskbarNeedsInputScanAsync -and
                -not $Instance.TaskbarNeedsInputScanAsync.IsCompleted) {
                $Instance.TaskbarNeedsInputScanPending = $true
                return
            }
            Stop-TaskbarNeedsInputScanWorker -Instance $Instance
            $runId = [guid]::NewGuid().ToString('N')
            $worker = [PowerShell]::Create()
            $workerScript = @'
param($Shared, [string]$LauncherKey, [int]$Port, [string]$RunId, [string]$PatchScript, [object[]]$KnownTargetIds, [int]$ProbeTimeoutMilliseconds)
$errorMessage = $null
$needsInput = $false
$needsInputCount = 0
$working = $false
$workingCount = 0
$unread = $false
$unreadCount = 0
$targetStates = @{}
$scanStartedAt = [DateTime]::UtcNow
$targetCount = 0
$responsiveTargetCount = 0
try {
    . $PatchScript -SkipMain
    $knownTargetIdMap = @{}
    foreach ($knownTargetId in @($KnownTargetIds)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$knownTargetId)) {
            $knownTargetIdMap[[string]$knownTargetId] = $true
        }
    }
    $probeExpression = @"
(() => {
  const api = window.__CODEX_PLUS_SIDEBAR_PAGING;
  let count = 0;
  try {
    if (api && typeof api.getTaskbarNeedsInputCount === 'function') {
      count = Number(api.getTaskbarNeedsInputCount() || 0);
    }
  } catch {}
  if (!Number.isFinite(count) || count < 0) count = 0;
  if (count === 0) {
    count = document.querySelectorAll('[data-codex-plus-thread-needs-input="true"]').length;
  }
  let workingCount = 0;
  let workingCountKnown = false;
  let workingDiagnostics = null;
  try {
    if (api && typeof api.getTaskbarWorkingThreadCount === 'function') {
      const reportedWorkingCount = Number(api.getTaskbarWorkingThreadCount());
      if (Number.isFinite(reportedWorkingCount) && reportedWorkingCount >= 0) {
        workingCount = reportedWorkingCount;
        workingCountKnown = true;
      }
    }
  } catch {}
  try {
    if (api && typeof api.getTaskbarWorkingDiagnostics === 'function') {
      workingDiagnostics = api.getTaskbarWorkingDiagnostics();
    }
  } catch {}
  if (!workingCountKnown) {
    workingCount = document.querySelectorAll('[data-codex-plus-thread-working="true"]').length;
  }
  let unreadCount = 0;
  try {
    if (api && typeof api.getTaskbarUnreadCount === 'function') {
      unreadCount = Number(api.getTaskbarUnreadCount() || 0);
    }
  } catch {}
  if (!Number.isFinite(unreadCount) || unreadCount < 0) unreadCount = 0;
  if (unreadCount === 0) {
    unreadCount = document.querySelectorAll('[data-codex-plus-thread-unread="true"]').length;
  }
  return JSON.stringify({
    needs_input: count > 0, needs_input_count: count,
    working: workingCount > 0, working_count: workingCount,
    working_diagnostics: workingDiagnostics,
    unread: unreadCount > 0, unread_count: unreadCount
  });
})()
"@
    foreach ($target in @(Get-CodexDevToolsTargets -Port $Port | Where-Object {
        $_.type -eq 'page' -and $_.webSocketDebuggerUrl -and (
            ([string]$_.url -like 'app://*') -or
            ([string]::IsNullOrWhiteSpace([string]$_.url) -and $knownTargetIdMap.ContainsKey([string]$_.id))
        )
    })) {
        $targetCount++
        try {
            $response = Invoke-CodexCdpCommand `
                -WebSocketDebuggerUrl $target.webSocketDebuggerUrl `
                -Command (New-CodexCdpCommand -Id 7301 -Method 'Runtime.evaluate' -Params @{
                    expression = $probeExpression
                    returnByValue = $true
                }) `
                -TimeoutMilliseconds $ProbeTimeoutMilliseconds
            $responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)
            if ($responseText.Count -eq 0) { continue }
            $payload = $responseText[0] | ConvertFrom-Json
            $value = [string]$payload.result.result.value
            if ([string]::IsNullOrWhiteSpace($value)) { continue }
            $state = $value | ConvertFrom-Json
            $responsiveTargetCount++
            $count = [Math]::Max(0, [int]$state.needs_input_count)
            $workingTargetCount = [Math]::Max(0, [int]$state.working_count)
            $unreadTargetCount = [Math]::Max(0, [int]$state.unread_count)
            $targetStates[[string]$target.id] = @{
                needs_input_count=$count
                working_count=$workingTargetCount
                working_diagnostics=$state.working_diagnostics
                unread_count=$unreadTargetCount
            }
            if ($count -gt $needsInputCount) { $needsInputCount = $count }
            if ([bool]$state.needs_input) { $needsInput = $true }
            if ($workingTargetCount -gt $workingCount) { $workingCount = $workingTargetCount }
            if ([bool]$state.working) { $working = $true }
            if ($unreadTargetCount -gt $unreadCount) { $unreadCount = $unreadTargetCount }
            if ([bool]$state.unread) { $unread = $true }
        } catch {
        }
    }
} catch {
    $errorMessage = $_.Exception.Message
}
if (-not $errorMessage -and $targetCount -eq 0) { $errorMessage = 'no-page-targets' }
if (-not $errorMessage -and $targetCount -gt 0 -and $responsiveTargetCount -eq 0) { $errorMessage = 'no-responsive-targets' }
[void]$Shared.Queue.Enqueue([pscustomobject]@{
    kind='taskbar-needs-input-scan-complete'
    launcher_key=$LauncherKey
    port=$Port
    run_id=$RunId
    needs_input=$needsInput
    needs_input_count=$needsInputCount
    working=$working
    working_count=$workingCount
    unread=$unread
    unread_count=$unreadCount
    target_states=$targetStates
    started_at=$scanStartedAt
    target_count=$targetCount
    responsive_target_count=$responsiveTargetCount
    error=$errorMessage
})
[void]$Shared.Signal.Set()
'@
            $patchScript = Join-Path $runtimeRoot 'patch.ps1'
            $knownTargetIds = @($Instance.KnownTargetUrls.Keys | ForEach-Object { [string]$_ })
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument([string]$Instance.Key).AddArgument([int]$Instance.Port).AddArgument($runId).AddArgument($patchScript).AddArgument($knownTargetIds).AddArgument($taskbarNeedsInputProbeTimeoutMilliseconds)
            $Instance.TaskbarNeedsInputScanPowerShell = $worker
            $Instance.TaskbarNeedsInputScanRunId = $runId
            $Instance.TaskbarNeedsInputScanStartedAt = [DateTime]::UtcNow
            $Instance.TaskbarNeedsInputScanRunning = $true
            $Instance.TaskbarNeedsInputScanPending = $false
            $Instance.TaskbarNeedsInputScanAsync = $worker.BeginInvoke()
            Add-EventCount 'taskbar_needs_input_scan_started'
            Set-ManagerTask `
                -Key ("taskbar-needs-input:$($Instance.Key)") `
                -DelayMilliseconds $taskbarNeedsInputIntervalMilliseconds `
                -Kind 'taskbar-needs-input-scan' `
                -Data $Instance.Key
        }

        function Stop-PageHealthScanWorker {
            param($Instance)
            if (-not $Instance) { return }
            try {
                if ($Instance.PageHealthScanPowerShell -and $Instance.PageHealthScanAsync -and -not $Instance.PageHealthScanAsync.IsCompleted) {
                    $Instance.PageHealthScanPowerShell.Stop()
                }
            } catch { }
            try { if ($Instance.PageHealthScanPowerShell) { $Instance.PageHealthScanPowerShell.Dispose() } } catch { }
            $Instance.PageHealthScanPowerShell = $null
            $Instance.PageHealthScanAsync = $null
            $Instance.PageHealthScanRunning = $false
            $Instance.PageHealthScanStartedAt = [DateTime]::MinValue
            $Instance.PageHealthScanRunId = ''
            $Instance.PageHealthActiveTarget = $null
        }

        function Test-PageHealthSuspendedOrResuming {
            if ($managerState.PowerSuspended) { return $true }
            if ($managerState.PowerResumeGraceUntil -and $managerState.PowerResumeGraceUntil -gt [DateTime]::UtcNow) { return $true }
            return $false
        }

        function Start-PageHealthScan {
            param($Instance)
            if (-not $Instance) { return }
            if (Test-PageHealthSuspendedOrResuming) {
                $deferDelayMs = if ($managerState.PowerSuspended) {
                    $pageHealthIntervalMilliseconds
                } else {
                    [int][Math]::Max(1000, [Math]::Ceiling(($managerState.PowerResumeGraceUntil - [DateTime]::UtcNow).TotalMilliseconds))
                }
                Set-ManagerTask -Key ("page-health:$($Instance.Key)") -DelayMilliseconds $deferDelayMs -Kind 'page-health-scan' -Data $Instance.Key
                return
            }
            if ($Instance.PageHealthScanRunning -and $Instance.PageHealthScanAsync -and -not $Instance.PageHealthScanAsync.IsCompleted) {
                $Instance.PageHealthScanPending = $true
                return
            }
            Stop-PageHealthScanWorker -Instance $Instance
            $runId = [guid]::NewGuid().ToString('N')
            $worker = [PowerShell]::Create()
            $workerScript = @'
param($Shared, [string]$LauncherKey, [int]$Port, [string]$RunId, [string]$PatchScript, [object[]]$KnownTargetIds, $ScanProgress, [int]$ProbeTimeoutMilliseconds)
$errorMessage = $null
$scanCompleted = $false
try {
    $ScanProgress.phase = 'loading-runtime'
    $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
    . $PatchScript -SkipMain
    $knownTargetIdMap = @{}
    foreach ($knownTargetId in @($KnownTargetIds)) {
        if (-not [string]::IsNullOrWhiteSpace([string]$knownTargetId)) {
            $knownTargetIdMap[[string]$knownTargetId] = $true
        }
    }
    $probeExpression = @"
(() => {
  const text = (document.body?.innerText || '').replace(/\s+/g, ' ').trim();
  const snagMatch = /ChatGPT\s+hit\s+a\s+snag/i.exec(text);
  const retryMatch = /Try\s+again\s+to\s+continue/i.exec(text);
  let visibleSnagMarker = false;
  let visibleRetryMarker = false;
  if (snagMatch || retryMatch) {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    while (walker.nextNode() && (!visibleSnagMarker || !visibleRetryMarker)) {
      const node = walker.currentNode;
      const parent = node.parentElement;
      if (!parent) continue;
      const parentText = String(parent.textContent || '').replace(/\s+/g, ' ').trim();
      const hasSnagMarker = /ChatGPT\s+hit\s+a\s+snag/i.test(parentText);
      const hasRetryMarker = /Try\s+again\s+to\s+continue/i.test(parentText);
      if (!hasSnagMarker && !hasRetryMarker) continue;
      let element = parent;
      let visible = false;
      while (element && element !== document.body) {
        const style = getComputedStyle(element);
        const rect = element.getBoundingClientRect();
        const opacity = Number.parseFloat(style.opacity || '1');
        if (style.display !== 'none'
          && style.visibility !== 'hidden'
          && opacity > 0
          && rect.width > 0
          && rect.height > 0
          && rect.bottom > 0
          && rect.right > 0
          && rect.top < window.innerHeight
          && rect.left < window.innerWidth) {
          visible = true;
          break;
        }
        element = element.parentElement;
      }
      if (visible) {
        visibleSnagMarker = visibleSnagMarker || hasSnagMarker;
        visibleRetryMarker = visibleRetryMarker || hasRetryMarker;
      }
    }
  }
  const firstMatchIndex = [snagMatch ? snagMatch.index : -1, retryMatch ? retryMatch.index : -1]
    .filter((index) => index >= 0)
    .sort((a, b) => a - b)[0];
  const matchContext = firstMatchIndex === undefined
    ? ''
    : text.slice(Math.max(0, firstMatchIndex - 80), Math.min(text.length, firstMatchIndex + 280));
    const documentUrl = String(location.href || '');
  const readyState = String(document.readyState || '');
  return JSON.stringify({
    snag: Boolean(snagMatch && retryMatch && visibleSnagMarker && visibleRetryMarker),
    snag_marker_found: Boolean(snagMatch),
    retry_marker_found: Boolean(retryMatch),
    snag_marker_visible: visibleSnagMarker,
    retry_marker_visible: visibleRetryMarker,
    text_length: text.length,
    match_context: matchContext,
    text: text.slice(0, 240),
    document_url: documentUrl,
    document_time_origin: Number(window.performance?.timeOrigin || 0),
    document_ready_state: readyState,
    document_present: Boolean(document.documentElement),
    payload_version: String(window.__CODEX_PLUS_PAYLOAD_VERSION || ''),
    page_health_listener: window.__CODEX_PLUS_PAGE_HEALTH_NOTICE_LISTENER === true
  });
})()
"@
    $ScanProgress.phase = 'enumerating-targets'
    $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
    $targets = @(Get-CodexDevToolsTargets -Port $Port | Where-Object {
        $_.type -eq 'page' -and $_.webSocketDebuggerUrl -and (
            ([string]$_.url -like 'app://*') -or
            ([string]::IsNullOrWhiteSpace([string]$_.url) -and $knownTargetIdMap.ContainsKey([string]$_.id))
        )
    })
    $ScanProgress.targets = @($targets | ForEach-Object {
        [ordered]@{ target_id=[string]$_.id; target_type=[string]$_.type; target_url=[string]$_.url }
    })
    $ScanProgress.target_count = @($targets).Count
    $ScanProgress.phase = 'probing-targets'
    $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
    foreach ($target in $targets) {
        $targetStopwatch = [Diagnostics.Stopwatch]::StartNew()
        $targetStatus = 'unknown'
        $targetError = $null
        $documentUrl = [string]$target.url
        $documentReadyState = ''
        $documentPresent = $false
        $payloadVersion = ''
        $pageHealthListener = $false
        $snagDetected = $false
        $snagBodyText = ''
        $snagBodyTextLength = 0
        $snagMatchContext = ''
        $snagMarkerFound = $false
        $retryMarkerFound = $false
        $snagMarkerVisible = $false
        $retryMarkerVisible = $false
        $ScanProgress.phase = 'probing-target'
        $ScanProgress.active_target = [ordered]@{
            target_id=[string]$target.id
            target_type=[string]$target.type
            target_url=[string]$target.url
            started_at=[DateTimeOffset]::UtcNow.ToString('o')
        }
        $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
        [void]$Shared.Queue.Enqueue([pscustomobject]@{
            kind='page-health-target-started'
            launcher_key=$LauncherKey
            port=$Port
            run_id=$RunId
            target_id=[string]$target.id
            target_type=[string]$target.type
            target_url=[string]$target.url
        })
        [void]$Shared.Signal.Set()
        try {
            $response = Invoke-CodexCdpCommand `
                -WebSocketDebuggerUrl $target.webSocketDebuggerUrl `
                -Command (New-CodexCdpCommand -Id 7102 -Method 'Runtime.evaluate' -Params @{
                    expression = $probeExpression
                    returnByValue = $true
                }) `
                -TimeoutMilliseconds $ProbeTimeoutMilliseconds
            $responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)
            if ($responseText.Count -eq 0) {
                $targetStatus = if ([string]::IsNullOrWhiteSpace([string]$target.url)) { 'document-not-created' } else { 'no-response' }
                continue
            }
            $payload = $responseText[0] | ConvertFrom-Json
            $value = [string]$payload.result.result.value
            if ([string]::IsNullOrWhiteSpace($value)) {
                $targetStatus = if ([string]::IsNullOrWhiteSpace([string]$target.url)) { 'document-not-created' } else { 'empty-response' }
                continue
            }
            $health = $value | ConvertFrom-Json
            $documentUrl = [string]$health.document_url
            $documentReadyState = [string]$health.document_ready_state
            $documentPresent = [bool]$health.document_present
            $documentTimeOrigin = [double]$health.document_time_origin
            $payloadVersion = [string]$health.payload_version
            $pageHealthListener = [bool]$health.page_health_listener
            $snagDetected = [bool]$health.snag
            $snagBodyText = [string]$health.text
            $snagBodyTextLength = [int]$health.text_length
            $snagMatchContext = [string]$health.match_context
            $snagMarkerFound = [bool]$health.snag_marker_found
            $retryMarkerFound = [bool]$health.retry_marker_found
            $snagMarkerVisible = [bool]$health.snag_marker_visible
            $retryMarkerVisible = [bool]$health.retry_marker_visible
            if (-not $documentPresent -or [string]::IsNullOrWhiteSpace($documentUrl)) {
                $targetStatus = 'document-not-created'
            } elseif ($documentReadyState -eq 'loading') {
                $targetStatus = 'document-loading'
            } elseif ($snagDetected) {
                # The renderer answered and produced a document. A visible
                # ChatGPT error page is application content, not evidence that
                # the native window or renderer must be replaced.
                $targetStatus = 'responsive-snag'
            } else {
                $targetStatus = 'responsive'
            }
        } catch {
            $targetError = $_.Exception.Message
            $targetStatus = if ($targetError -match '(?i)timeout|timed out|cancel') { 'timeout' } else { 'error' }
        } finally {
            $targetStopwatch.Stop()
            [void]$Shared.Queue.Enqueue([pscustomobject]@{
                kind='page-health-target-result'
                launcher_key=$LauncherKey
                port=$Port
                run_id=$RunId
                target_id=[string]$target.id
                target_type=[string]$target.type
                target_url=[string]$target.url
                document_url=$documentUrl
                document_time_origin=$documentTimeOrigin
                document_ready_state=$documentReadyState
                document_present=$documentPresent
                payload_version=$payloadVersion
                page_health_listener=$pageHealthListener
                snag=$snagDetected
                body_text=$snagBodyText
                body_text_length=$snagBodyTextLength
                snag_marker_found=$snagMarkerFound
                retry_marker_found=$retryMarkerFound
                snag_marker_visible=$snagMarkerVisible
                retry_marker_visible=$retryMarkerVisible
                snag_match_context=$snagMatchContext
                status=$targetStatus
                duration_ms=[int]$targetStopwatch.Elapsed.TotalMilliseconds
                error=$targetError
            })
            if ($snagDetected) {
                # Publish the complete target result first. The coordinator
                # can then build an incident from the real probe outcome
                # instead of replacing a target from body text alone while
                # the probe is still finishing.
                [void]$Shared.Queue.Enqueue([pscustomobject]@{
                    kind='page-health-snag'
                    launcher_key=$LauncherKey
                    port=$Port
                    run_id=$RunId
                    target_id=[string]$target.id
                    target_type=[string]$target.type
                    target_url=[string]$target.url
                    target_websocket_debugger_url=[string]$target.webSocketDebuggerUrl
                    body_text=$snagBodyText
                    body_text_length=$snagBodyTextLength
                    snag_marker_found=$snagMarkerFound
                    retry_marker_found=$retryMarkerFound
                    snag_marker_visible=$snagMarkerVisible
                    retry_marker_visible=$retryMarkerVisible
                    snag_match_context=$snagMatchContext
                })
            }
            $ScanProgress.last_target_result = [ordered]@{
                target_id=[string]$target.id
                target_type=[string]$target.type
                target_url=[string]$target.url
                status=$targetStatus
                duration_ms=[int]$targetStopwatch.Elapsed.TotalMilliseconds
                error=$targetError
            }
            $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
            [void]$Shared.Signal.Set()
        }
    }
    $scanCompleted = $true
} catch {
    $errorMessage = $_.Exception.Message
    $ScanProgress.phase = 'failed'
    $ScanProgress.error = $errorMessage
    $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
} finally {
    if ($scanCompleted) { $ScanProgress.phase = 'complete' }
    $ScanProgress.updated_at = [DateTimeOffset]::UtcNow.ToString('o')
    [void]$Shared.Queue.Enqueue([pscustomobject]@{
        kind='page-health-scan-complete'
        launcher_key=$LauncherKey
        port=$Port
        run_id=$RunId
        error=$errorMessage
    })
    [void]$Shared.Signal.Set()
}
'@
            $patchScript = Join-Path $runtimeRoot 'patch.ps1'
            $knownTargetIds = @($Instance.KnownTargetUrls.Keys | ForEach-Object { [string]$_ })
            $scanProgress = [hashtable]::Synchronized(@{
                phase = 'starting'
                updated_at = [DateTimeOffset]::UtcNow.ToString('o')
                target_count = 0
                targets = @()
                active_target = $null
                last_target_result = $null
                error = ''
            })
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument([string]$Instance.Key).AddArgument([int]$Instance.Port).AddArgument($runId).AddArgument($patchScript).AddArgument($knownTargetIds).AddArgument($scanProgress).AddArgument($pageHealthProbeTimeoutMilliseconds)
            $Instance.PageHealthScanPowerShell = $worker
            $Instance.PageHealthScanRunId = $runId
            $Instance.PageHealthScanProgress = $scanProgress
            $Instance.PageHealthScanStartedAt = [DateTime]::UtcNow
            $Instance.PageHealthActiveTarget = $null
            $Instance.PageHealthTargetResults.Clear()
            $Instance.PageHealthScanRunning = $true
            $Instance.PageHealthScanPending = $false
            $Instance.PageHealthScanAsync = $worker.BeginInvoke()
            Add-EventCount 'page_health_scan_started'
            Write-ManagerLog -Event 'page-health-scan-started' -Fields @{ launcher_key=$Instance.Key; port=$Instance.Port; run_id=$runId }
            Set-ManagerTask -Key ("page-health:$($Instance.Key)") -DelayMilliseconds $pageHealthIntervalMilliseconds -Kind 'page-health-scan' -Data $Instance.Key
            Set-ManagerTask -Key ("page-health-watchdog:$($Instance.Key)") -DelayMilliseconds $pageHealthWatchdogIntervalMilliseconds -Kind 'page-health-watchdog' -Data $Instance.Key
        }

        function Get-PageHealthNoticeDetail {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][ValidateSet('incident','recovery-attempt','recovery-failed','recovered')][string]$Phase
            )

            if (-not $Instance -or -not $Instance.PageHealthLastIncident) { return $null }
            $incident = $Instance.PageHealthLastIncident
            $rendererDiagnostics = @(
                @($incident.process_tree_diagnostics) |
                    Where-Object { [string]$_.process_role -eq 'renderer' } |
                    ForEach-Object {
                        [ordered]@{
                            process_id = [int]$_.process_id
                            responding = $_.responding
                            cpu_time_seconds = $_.cpu_time_seconds
                            working_set_bytes = $_.working_set_bytes
                            thread_count = $_.thread_count
                        }
                    } |
                    Select-Object -First 8
            )
            $targetResults = @(
                @($incident.target_results) | ForEach-Object {
                    [ordered]@{
                        target_id = [string]$_.target_id
                        target_type = [string]$_.target_type
                        target_url = [string]$_.target_url
                        document_url = [string]$_.document_url
                        document_ready_state = [string]$_.document_ready_state
                        document_present = $_.document_present
                        payload_version = [string]$_.payload_version
                        page_health_listener = $_.page_health_listener
                        snag = [bool]$_.snag
                        body_text = [string]$_.body_text
                        body_text_length = $_.body_text_length
                        snag_marker_found = [bool]$_.snag_marker_found
                        retry_marker_found = [bool]$_.retry_marker_found
                        snag_marker_visible = [bool]$_.snag_marker_visible
                        retry_marker_visible = [bool]$_.retry_marker_visible
                        snag_match_context = [string]$_.snag_match_context
                        status = [string]$_.status
                        duration_ms = $_.duration_ms
                        error = [string]$_.error
                    }
                } | Select-Object -First 20
            )
            $cdpSnapshot = if ($incident.cdp_snapshot) {
                [ordered]@{
                    endpoint_reachable = $incident.cdp_snapshot.endpoint_reachable
                    version_ok = $incident.cdp_snapshot.version_ok
                    target_count = $incident.cdp_snapshot.target_count
                    codex_page_count = $incident.cdp_snapshot.codex_page_count
                    error = [string]$incident.cdp_snapshot.error
                }
            } else { $null }
            [ordered]@{
                phase = $Phase
                incident_id = [string]$incident.incident_id
                detected_at = [string]$incident.detected_at
                reason = [string]$incident.reason
                diagnostic_stage = [string]$incident.diagnostic_stage
                target_id = [string]$incident.target_id
                target_url = [string]$incident.target_url
                target_status = [string]$incident.target_status
                scan_progress = $incident.scan_progress
                body_text = [string]$incident.body_text
                body_text_length = $incident.body_text_length
                snag_marker_found = [bool]$incident.snag_marker_found
                retry_marker_found = [bool]$incident.retry_marker_found
                snag_marker_visible = [bool]$incident.snag_marker_visible
                retry_marker_visible = [bool]$incident.retry_marker_visible
                snag_match_context = [string]$incident.snag_match_context
                renderer_diagnostics = $rendererDiagnostics
                target_results = $targetResults
                cdp_snapshot = $cdpSnapshot
                recovery_attempt = $Instance.PageHealthLastRecoveryAttempt
                recovery_failure = $Instance.PageHealthLastRecoveryFailure
                recovery = $Instance.PageHealthLastRecovery
            }
        }

        function Publish-CodexPageHealthNoticeToTarget {
            param(
                [Parameter(Mandatory)]$Target,
                [Parameter(Mandatory)]$NoticeDetail
            )

            if (-not $Target -or [string]::IsNullOrWhiteSpace([string]$Target.webSocketDebuggerUrl)) { return $false }
            try {
                $noticeJson = $NoticeDetail | ConvertTo-Json -Depth 12 -Compress
                $command = New-CodexCdpCommand -Id 95 -Method 'Runtime.evaluate' -Params @{
                    expression = "window.dispatchEvent(new CustomEvent('codex-plus-page-health-notice',{detail:$noticeJson}));"
                    returnByValue = $true
                }
                Invoke-CodexCdpCommand `
                    -WebSocketDebuggerUrl ([string]$Target.webSocketDebuggerUrl) `
                    -Command $command `
                    -TimeoutMilliseconds 1500 | Out-Null
                return $true
            } catch {
                return $false
            }
        }

        function Publish-CodexPageHealthNotice {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][ValidateSet('incident','recovery-attempt','recovery-failed','recovered')][string]$Phase,
                [string]$TargetId = ''
            )

            if (-not $Instance -or -not $Instance.PageHealthLastIncident) { return }
            $noticeDetail = Get-PageHealthNoticeDetail -Instance $Instance -Phase $Phase
            if (-not $noticeDetail) { return }
            $publishedCount = 0
            $targets = @(Get-CodexDevToolsTargets -Port ([int]$Instance.Port) | Where-Object { Test-CodexDevToolsTarget -Target $_ })
            if (-not [string]::IsNullOrWhiteSpace($TargetId)) {
                $targets = @($targets | Where-Object { [string]$_.id -eq [string]$TargetId })
            }
            foreach ($target in $targets) {
                if (Publish-CodexPageHealthNoticeToTarget -Target $target -NoticeDetail $noticeDetail) {
                    $publishedCount++
                }
            }
            Add-EventCount 'page_health_ui_notice_published'
            Write-ManagerLog -Event 'page-health-ui-notice-published' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                phase=$Phase
                incident_id=[string]$noticeDetail.incident_id
                target_id=$TargetId
                target_scope=if ([string]::IsNullOrWhiteSpace($TargetId)) { 'instance' } else { 'target' }
                target_count=$publishedCount
            }
        }

        function Invoke-PageHealthSnagRetry {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][string]$TargetId
            )

            $target = @(Get-CodexDevToolsTargets -Port ([int]$Instance.Port) | Where-Object {
                [string]$_.id -eq $TargetId -and [string]$_.url -eq 'app://-/index.html'
            } | Select-Object -First 1)
            if ($target.Count -eq 0) { return 'target-not-found' }

            $expression = @'
(() => {
  const visible = (element) => {
    if (!element || element.disabled) return false;
    const style = getComputedStyle(element);
    const rect = element.getBoundingClientRect();
    return style.display !== 'none' && style.visibility !== 'hidden'
      && Number.parseFloat(style.opacity || '1') > 0
      && style.pointerEvents !== 'none'
      && rect.width > 0 && rect.height > 0;
  };
  const buttons = Array.from(document.querySelectorAll('button,[role="button"]'));
  const matchesRetry = (button) => {
    if (!visible(button)) return false;
    const labels = [button.innerText, button.textContent, button.getAttribute('aria-label'), button.getAttribute('title')]
      .filter(Boolean)
      .map((label) => String(label).replace(/\s+/g, ' ').trim());
    return labels.some((label) => /\btry again\b/i.test(label));
  };
  const matches = buttons.filter(matchesRetry);
  if (matches.length === 0) return JSON.stringify({status:'retry-button-not-found'});
  const candidates = [
    ...matches.filter((button) => button.tagName === 'BUTTON'),
    ...matches.filter((button) => button.tagName !== 'BUTTON')
  ];
  for (const retry of candidates) {
    try {
      // Dispatch the button activation in the renderer itself. CDP mouse
      // input is ignored by some background Codex windows until the user
      // focuses them, which makes the recovery appear to work only on focus.
      retry.click();
      return JSON.stringify({status:'retry-click-dispatched'});
    } catch (error) {
      return JSON.stringify({status:'retry-click-error',error:String(error)});
    }
  }
  return JSON.stringify({status:'retry-button-not-clickable'});
})()
'@
            try {
                $response = Invoke-CodexCdpCommand `
                    -WebSocketDebuggerUrl ([string]$target[0].webSocketDebuggerUrl) `
                    -Command (New-CodexCdpCommand -Id 9201 -Method 'Runtime.evaluate' -Params @{
                        expression = $expression
                        returnByValue = $true
                    }) `
                    -TimeoutMilliseconds 2000
                $responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)
                if ($responseText.Count -eq 0) { return 'retry-no-response' }
                $payload = $responseText[0] | ConvertFrom-Json
                if ($payload.exceptionDetails) { return 'retry-error' }
                $button = [string]$payload.result.result.value | ConvertFrom-Json
                return [string]$button.status
            } catch {
                return 'retry-error: {0}' -f $_.Exception.Message
            }
        }

        function Open-PageHealthReplacementWindow {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][string]$TargetId
            )

            try {
                # Use Codex's native new-window bridge and home route, keeping
                # the snagged window available for the user's recovery.
                Open-CodexNativeNewWindow `
                    -Port ([int]$Instance.Port) `
                    -Path '/' `
                    -LauncherKey ([string]$Instance.Key) | Out-Null
                # Some Codex builds do not announce the new top-level page to
                # the manager's target listener. Reconcile it explicitly after
                # the native window has appeared so it receives the Plus
                # payload, with bounded follow-ups for its initial navigation.
                foreach ($delay in @(0,100,500,1000,3000,7000)) {
                    Set-ManagerTask `
                        -Key ("snag-replacement-reconcile:$($Instance.Key):$delay") `
                        -DelayMilliseconds $delay `
                        -Kind 'target-reconcile' `
                        -Data $Instance.Key
                }
                Write-ManagerLog -Event 'page-health-snag-replacement-reconcile-scheduled' -Fields @{
                    launcher_key=[string]$Instance.Key
                    port=[int]$Instance.Port
                    target_id=$TargetId
                }
                return 'replacement-window-opened'
            } catch {
                return 'replacement-open-error: {0}' -f $_.Exception.Message
            }
        }

        function Get-PageHealthDiagnosticStage {
            param(
                [string]$Reason,
                [string]$TargetStatus,
                [string]$TargetUrl,
                [string]$TargetId,
                [object[]]$TargetResults = @()
            )

            $results = @($TargetResults)
            if ($TargetStatus -eq 'document-not-created' -or
                ($results | Where-Object { [string]$_.status -eq 'document-not-created' }).Count -gt 0) {
                return 'renderer-stuck-before-document'
            }
            if (($results | Where-Object { [string]$_.status -in @('timeout','no-response','empty-response') }).Count -gt 0) {
                return 'renderer-unresponsive'
            }
            if ($Reason -eq 'scan-timeout') {
                if ([string]::IsNullOrWhiteSpace($TargetId) -and $results.Count -eq 0) {
                    return 'page-health-scan-worker-timeout-before-target'
                }
                return 'page-health-scan-worker-timeout'
            }
            if ($TargetStatus -in @('timeout','no-response','empty-response')) { return 'renderer-unresponsive' }
            return $Reason
        }

        function Record-PageHealthIncident {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)][string]$Reason,
                [string]$RunId,
                [string]$TargetId,
                [string]$TargetUrl,
                [string]$TargetStatus,
                [string]$BodyText,
                $ActiveTarget,
                [object[]]$TargetResults = @(),
                [object[]]$KnownTargets = @(),
                [int]$BodyTextLength = 0,
                [string]$SnagMatchContext = '',
                [bool]$SnagMarkerFound = $false,
                [bool]$RetryMarkerFound = $false,
                [bool]$SnagMarkerVisible = $false,
                [bool]$RetryMarkerVisible = $false,
                [object[]]$PageDiagnostics = @()
            )

            if (-not $Instance) { return $null }
            $incidentId = [guid]::NewGuid().ToString('N')
            $detectedAt = [DateTimeOffset]::UtcNow.ToString('o')
            $diagnosticStage = Get-PageHealthDiagnosticStage `
                -Reason $Reason `
                -TargetStatus $TargetStatus `
                -TargetUrl $TargetUrl `
                -TargetId $TargetId `
                -TargetResults @($TargetResults)
            $scanProgress = if ($Instance.PageHealthScanProgress) {
                [ordered]@{
                    phase = [string]$Instance.PageHealthScanProgress.phase
                    updated_at = [string]$Instance.PageHealthScanProgress.updated_at
                    target_count = [int]$Instance.PageHealthScanProgress.target_count
                    targets = @($Instance.PageHealthScanProgress.targets | Select-Object -First 20)
                    active_target = $Instance.PageHealthScanProgress.active_target
                    last_target_result = $Instance.PageHealthScanProgress.last_target_result
                    error = [string]$Instance.PageHealthScanProgress.error
                }
            } else { $null }
            $bodySummary = [string]$BodyText
            if ($bodySummary.Length -gt 240) { $bodySummary = $bodySummary.Substring(0, 240) }
            $processDiagnostics = @()
            $processTreeDiagnostics = @()
            $cdpSnapshot = $null
            $diagnosticError = $null
            try { $processDiagnostics = @(Get-ManagerProcessDiagnostics -Instance $Instance) } catch { $diagnosticError = $_.Exception.Message }
            try { $processTreeDiagnostics = @(Get-ManagerProcessTreeDiagnostics -Instance $Instance) } catch { if (-not $diagnosticError) { $diagnosticError = $_.Exception.Message } }
            try { $cdpSnapshot = Get-ManagerCdpDiagnostics -Port ([int]$Instance.Port) -KnownTargets @($KnownTargets) } catch { if (-not $diagnosticError) { $diagnosticError = $_.Exception.Message } }

            $incidentFields = [ordered]@{
                incident_id = $incidentId
                detected_at = $detectedAt
                reason = $Reason
                diagnostic_stage = $diagnosticStage
                launcher_key = $Instance.Key
                port = $Instance.Port
                run_id = $RunId
                target_id = $TargetId
                target_url = $TargetUrl
                target_status = $TargetStatus
                scan_progress = $scanProgress
                body_text = $bodySummary
                body_text_length = $BodyTextLength
                snag_marker_found = $SnagMarkerFound
                retry_marker_found = $RetryMarkerFound
                snag_marker_visible = $SnagMarkerVisible
                retry_marker_visible = $RetryMarkerVisible
                snag_match_context = $SnagMatchContext
                active_target = $ActiveTarget
                known_targets = @($KnownTargets | Select-Object -First 20)
                target_results = @($TargetResults | Select-Object -First 20)
                page_diagnostics = @($PageDiagnostics | Select-Object -Last 20)
                cdp_snapshot = $cdpSnapshot
                process_diagnostics = $processDiagnostics
                process_tree_diagnostics = $processTreeDiagnostics
                diagnostic_error = $diagnosticError
            }
            $Instance.PageHealthIncidentCount = [int]$Instance.PageHealthIncidentCount + 1
            $Instance.PageHealthLastIncident = [pscustomobject]$incidentFields
            $Instance.PageHealthLastRecoveryAttempt = $null
            $Instance.PageHealthLastRecoveryFailure = $null
            $Instance.PageHealthLastRecovery = $null
            Add-EventCount 'page_health_incident'
            Write-ManagerLog -Event 'page-health-incident' -Fields $incidentFields
            if ($Reason -ne 'snag-page') {
                Set-ManagerNativePageHealthNotice -Instance $Instance -Phase 'incident' -IncidentId $incidentId
            }
            Publish-CodexPageHealthNotice -Instance $Instance -Phase 'incident' -TargetId $TargetId
            return $Instance.PageHealthLastIncident
        }

        function Record-PageHealthRecoveryAttempt {
            param(
                [Parameter(Mandatory)]$Instance,
                [string]$IncidentId,
                [string]$TargetId,
                [Parameter(Mandatory)][string]$Result,
                [string]$ErrorMessage = '',
                [string]$Action = 'replace-snagged-window',
                [string]$TargetUrl = ''
            )

            if (-not $Instance) { return $null }
            $recovery = [ordered]@{
                incident_id = $IncidentId
                attempted_at = [DateTimeOffset]::UtcNow.ToString('o')
                action = $Action
                result = $Result
                target_id = $TargetId
                target_url = $TargetUrl
                acknowledged = ($Result -eq 'reload-acknowledged')
                error = $ErrorMessage
            }
            $Instance.PageHealthLastRecoveryAttempt = [pscustomobject]$recovery
            Write-ManagerLog -Event 'page-health-recovery-attempt' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                incident_id=$IncidentId
                target_id=$TargetId
                result=$Result
                action=$Action
                error=$ErrorMessage
            }
            $failedResults = @('reload-command-timeout','reload-command-error','replacement-open-error','replacement-window-not-opened','target-close-error','recovery-error')
            $phase = if ($failedResults -contains $Result) { 'recovery-failed' } else { 'recovery-attempt' }
            Set-ManagerNativePageHealthNotice -Instance $Instance -Phase $phase -IncidentId $IncidentId
            Publish-CodexPageHealthNotice -Instance $Instance -Phase $phase -TargetId $TargetId
            return $Instance.PageHealthLastRecoveryAttempt
        }

        function Record-PageHealthRecoveryFailed {
            param(
                [Parameter(Mandatory)]$Instance,
                [string]$IncidentId,
                [string]$TargetId,
                [Parameter(Mandatory)][string]$Result,
                [string]$ErrorMessage = '',
                $TargetResult = $null
            )

            if (-not $Instance) { return $null }
            if ($Instance.PageHealthLastRecoveryFailure -and
                [string]$Instance.PageHealthLastRecoveryFailure.incident_id -eq $IncidentId) {
                return $Instance.PageHealthLastRecoveryFailure
            }
            $failure = [ordered]@{
                incident_id = $IncidentId
                failed_at = [DateTimeOffset]::UtcNow.ToString('o')
                action = if ($Instance.PageHealthLastRecoveryAttempt) { [string]$Instance.PageHealthLastRecoveryAttempt.action } else { '' }
                result = $Result
                target_id = $TargetId
                error = $ErrorMessage
                target_result = $TargetResult
            }
            $Instance.PageHealthLastRecoveryFailure = [pscustomobject]$failure
            Add-EventCount 'page_health_recovery_failed'
            Write-ManagerLog -Event 'page-health-recovery-failed' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                incident_id=$IncidentId
                target_id=$TargetId
                result=$Result
                error=$ErrorMessage
                target_result=$TargetResult
            }
            Set-ManagerNativePageHealthNotice -Instance $Instance -Phase 'recovery-failed' -IncidentId $IncidentId
            Publish-CodexPageHealthNotice -Instance $Instance -Phase 'recovery-failed' -TargetId $TargetId
            return $Instance.PageHealthLastRecoveryFailure
        }

        function Record-PageHealthRecoveryObserved {
            param(
                [Parameter(Mandatory)]$Instance,
                [string]$ScanRunId
            )

            if (-not $Instance -or -not $Instance.PageHealthLastIncident -or $Instance.PageHealthLastRecovery) { return $null }
            $incidentRunId = [string]$Instance.PageHealthLastIncident.run_id
            if ([string]::IsNullOrWhiteSpace($ScanRunId) -or $incidentRunId -eq $ScanRunId) { return $null }
            $targetResults = @($Instance.PageHealthTargetResults.Values)
            if ($targetResults.Count -eq 0 -or @($targetResults | Where-Object { [string]$_.status -ne 'responsive' }).Count -gt 0) { return $null }

            $recovery = [ordered]@{
                incident_id = [string]$Instance.PageHealthLastIncident.incident_id
                observed_at = [DateTimeOffset]::UtcNow.ToString('o')
                scan_run_id = $ScanRunId
                target_results = $targetResults
                recovery_attempt = $Instance.PageHealthLastRecoveryAttempt
            }
            $Instance.PageHealthLastRecovery = [pscustomobject]$recovery
            Add-EventCount 'page_health_recovery_observed'
            Write-ManagerLog -Event 'page-health-recovery-observed' -Fields @{
                launcher_key=$Instance.Key
                port=$Instance.Port
                incident_id=[string]$recovery.incident_id
                scan_run_id=$ScanRunId
                target_results=$targetResults
                recovery_attempt=$Instance.PageHealthLastRecoveryAttempt
            }
            Publish-CodexPageHealthNotice `
                -Instance $Instance `
                -Phase 'recovered' `
                -TargetId ([string]$Instance.PageHealthLastIncident.target_id)
            if ([string]$Instance.PageHealthLastIncident.reason -ne 'snag-page') {
                Set-ManagerNativePageHealthNotice -Instance $Instance -Phase 'recovered' -IncidentId ([string]$recovery.incident_id)
            }
            return $Instance.PageHealthLastRecovery
        }

        function Invoke-PageHealthReload {
            param(
                [Parameter(Mandatory)]$Instance,
                [Parameter(Mandatory)]$Incident
            )

            if (-not $Instance -or -not $Incident) { return $null }
            if ($Instance.PageHealthReloadCooldownUntil -and
                $Instance.PageHealthReloadCooldownUntil -gt [DateTime]::UtcNow) {
                Write-ManagerLog -Event 'page-health-reload-skipped' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    incident_id=[string]$Incident.incident_id
                    reason='reload-cooldown'
                    cooldown_until=$Instance.PageHealthReloadCooldownUntil.ToString('o')
                }
                return $null
            }

            $targetId = [string]$Incident.target_id
            if ([string]::IsNullOrWhiteSpace($targetId) -and $Incident.active_target) {
                $targetId = [string]$Incident.active_target.target_id
            }
            if ([string]::IsNullOrWhiteSpace($targetId)) {
                $targetId = [string](@($Incident.target_results | Where-Object {
                    [string]$_.status -in @('timeout','no-response','document-not-created')
                } | Select-Object -First 1).target_id)
            }
            if ([string]::IsNullOrWhiteSpace($targetId)) {
                Write-ManagerLog -Event 'page-health-reload-skipped' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    incident_id=[string]$Incident.incident_id
                    reason='target-missing'
                }
                Record-PageHealthRecoveryAttempt `
                    -Instance $Instance `
                    -IncidentId ([string]$Incident.incident_id) `
                    -TargetId '' `
                    -TargetUrl ([string]$Incident.target_url) `
                    -Action 'reload' `
                    -Result 'reload-target-missing' | Out-Null
                return $Instance.PageHealthLastRecoveryAttempt
            }

            $target = @(Get-CodexDevToolsTargets -Port ([int]$Instance.Port) | Where-Object {
                [string]$_.id -eq $targetId -and [string]$_.type -eq 'page'
            } | Select-Object -First 1)
            $targetUrl = if ($target.Count -gt 0) { [string]$target[0].url } else { [string]$Incident.target_url }
            $webSocketDebuggerUrl = if ($target.Count -gt 0) {
                [string]$target[0].webSocketDebuggerUrl
            } else {
                "ws://127.0.0.1:$($Instance.Port)/devtools/page/$targetId"
            }
            if ([string]::IsNullOrWhiteSpace($webSocketDebuggerUrl)) {
                Record-PageHealthRecoveryAttempt `
                    -Instance $Instance `
                    -IncidentId ([string]$Incident.incident_id) `
                    -TargetId $targetId `
                    -TargetUrl $targetUrl `
                    -Action 'reload' `
                    -Result 'reload-target-missing' | Out-Null
                return $Instance.PageHealthLastRecoveryAttempt
            }

            $Instance.PageHealthReloadCooldownUntil = [DateTime]::UtcNow.AddMilliseconds($pageHealthReloadCooldownMilliseconds)
            try {
                $command = New-CodexCdpCommand -Id 7401 -Method 'Page.reload' -Params @{ ignoreCache = $false }
                $response = Invoke-CodexCdpCommand `
                    -WebSocketDebuggerUrl $webSocketDebuggerUrl `
                    -Command $command `
                    -TimeoutMilliseconds $pageHealthProbeTimeoutMilliseconds
                $responseText = @($response | Where-Object { $_ -is [string] } | Select-Object -Last 1)
                if ($responseText.Count -eq 0) { throw 'Page.reload returned no CDP response.' }
                $responsePayload = $responseText[0] | ConvertFrom-Json
                if ($responsePayload.error) {
                    throw ([string]$responsePayload.error.message)
                }
                $attempt = Record-PageHealthRecoveryAttempt `
                    -Instance $Instance `
                    -IncidentId ([string]$Incident.incident_id) `
                    -TargetId $targetId `
                    -TargetUrl $targetUrl `
                    -Action 'reload' `
                    -Result 'reload-acknowledged'
                Set-ManagerTask `
                    -Key ("page-health-recovery-check:$($Instance.Key)") `
                    -DelayMilliseconds $pageHealthRecoveryCheckDelayMilliseconds `
                    -Kind 'page-health-recovery-check' `
                    -Data ([pscustomobject]@{ launcher_key=$Instance.Key; incident_id=[string]$Incident.incident_id; target_id=$targetId })
                return $attempt
            } catch {
                Record-PageHealthRecoveryAttempt `
                    -Instance $Instance `
                    -IncidentId ([string]$Incident.incident_id) `
                    -TargetId $targetId `
                    -TargetUrl $targetUrl `
                    -Action 'reload' `
                    -Result 'reload-command-timeout' `
                    -ErrorMessage $_.Exception.Message | Out-Null
                return $Instance.PageHealthLastRecoveryAttempt
            }
        }

        function Invoke-PageHealthScanWatchdog {
            param($Instance)
            if (-not $Instance -or -not $Instance.PageHealthScanRunning) { return }
            if (Test-PageHealthSuspendedOrResuming) {
                Stop-PageHealthScanWorker -Instance $Instance
                $Instance.PageHealthScanPending = $false
                $deferDelayMs = if ($managerState.PowerSuspended) {
                    $pageHealthIntervalMilliseconds
                } else {
                    [int][Math]::Max(1000, [Math]::Ceiling(($managerState.PowerResumeGraceUntil - [DateTime]::UtcNow).TotalMilliseconds))
                }
                Set-ManagerTask -Key ("page-health:$($Instance.Key)") -DelayMilliseconds $deferDelayMs -Kind 'page-health-scan' -Data $Instance.Key
                return
            }
            if (-not $Instance.PageHealthScanStartedAt -or $Instance.PageHealthScanStartedAt -eq [DateTime]::MinValue) { return }
            if ($Instance.PageHealthScanAsync -and $Instance.PageHealthScanAsync.IsCompleted) { return }

            $ageMilliseconds = [int][Math]::Max(0, ([DateTime]::UtcNow - $Instance.PageHealthScanStartedAt).TotalMilliseconds)
            if ($ageMilliseconds -lt $pageHealthWorkerTimeoutMilliseconds) {
                Set-ManagerTask -Key ("page-health-watchdog:$($Instance.Key)") -DelayMilliseconds $pageHealthWatchdogIntervalMilliseconds -Kind 'page-health-watchdog' -Data $Instance.Key
                return
            }

            $targetResults = @($Instance.PageHealthTargetResults.Values)
            $knownTargets = @(
                foreach ($targetId in @($Instance.KnownTargetUrls.Keys)) {
                    [ordered]@{
                        target_id = [string]$targetId
                        target_type = 'page'
                        target_url = [string]$Instance.KnownTargetUrls[$targetId]
                    }
                }
            )
            $runId = [string]$Instance.PageHealthScanRunId
            $activeTarget = $Instance.PageHealthActiveTarget
            $pending = [bool]$Instance.PageHealthScanPending
            $incident = Record-PageHealthIncident `
                -Instance $Instance `
                -Reason 'scan-timeout' `
                -RunId $runId `
                -TargetId ([string]$activeTarget.target_id) `
                -TargetUrl ([string]$activeTarget.target_url) `
                -TargetStatus 'timeout' `
                -ActiveTarget $activeTarget `
                -TargetResults $targetResults `
                -KnownTargets $knownTargets
            Add-EventCount 'page_health_scan_timeout'
            Write-ManagerLog -Event 'page-health-scan-timeout' -Fields @{
                incident_id=[string]$incident.incident_id
                launcher_key=$Instance.Key
                port=$Instance.Port
                run_id=$runId
                scan_age_ms=$ageMilliseconds
                active_target=$activeTarget
                target_results=$targetResults
                scan_progress=$incident.scan_progress
                pending=$pending
            }

            # One bounded reload attempt is part of the incident state machine.
            # It is cooldown-protected and followed by one recovery check; it
            # never becomes a tight reload loop when a renderer is frozen.
            Invoke-PageHealthReload -Instance $Instance -Incident $incident | Out-Null

            Stop-PageHealthScanWorker -Instance $Instance
            $Instance.PageHealthScanTimeoutCount = [int]$Instance.PageHealthScanTimeoutCount + 1
            $Instance.PageHealthScanLastTimeoutAt = [DateTime]::UtcNow
            $Instance.PageHealthScanPending = $false
            # Do not immediately retry a renderer that just stopped answering;
            # the next bounded scan will still collect evidence without
            # multiplying workers or keeping the manager busy in a retry loop.
            Set-ManagerTask -Key ("page-health:$($Instance.Key)") -DelayMilliseconds $pageHealthFailureRetryIntervalMilliseconds -Kind 'page-health-scan' -Data $Instance.Key
        }

        function Resolve-PageHealthMessageInstance {
            param($Message)
            $key = [string]$Message.launcher_key
            $instance = $null
            if ($instances.ContainsKey($key)) {
                $instance = $instances[$key]
            } elseif ($Message.port) {
                $messagePort = 0
                [void][int]::TryParse([string]$Message.port, [ref]$messagePort)
                $portMatches = @($instances.Values | Where-Object { [int]$_.Port -eq $messagePort })
                if ($portMatches.Count -eq 1) {
                    $instance = $portMatches[0]
                    $key = [string]$instance.Key
                }
            }
            if ($instance) {
                return [pscustomobject]@{ Key=$key; Instance=$instance }
            }
            return $null
        }

        function Refresh-ManagerInstance {
            param($Instance, [switch]$PublishUsage)
            if (-not $Instance) { return }
            if ($Instance.RefreshRunning -and $Instance.RefreshAsync -and -not $Instance.RefreshAsync.IsCompleted) {
                if ($PublishUsage) { $Instance.UsagePublishPending = $true }
                $Instance.RefreshPending = $true
                return
            }
            Stop-RefreshWorker -Instance $Instance
            $publishUsageNow = [bool]$PublishUsage -or [bool]$Instance.UsagePublishPending
            $Instance.UsagePublishPending = $false
            $worker = [PowerShell]::Create()
            $workerScript = @'
param($Shared, $Instance, $UsageCache, [string]$PatchScript, [bool]$PublishUsage)
$errorMessage = $null
try {
    . $PatchScript -SkipMain
    $script:CodexPlusGlobalUsageAuthority = $true
    $script:CodexPlusRateLimitTitleCache = $UsageCache
    $script:CodexPlusInjectedTargetIds = $Instance.InjectedTargetIds
    $script:CodexPlusKnownWindowHandles = $Instance.KnownWindowHandles
    $script:CodexPlusPrimaryWindowHandles = $Instance.PrimaryWindowHandles
    $script:CodexPlusWindowProjectNames = $Instance.WindowProjectNames
    $script:CodexPlusWindowTitleOrdinals = $Instance.WindowTitleOrdinals
    $script:CodexPlusWindowOrdinalCandidates = $Instance.WindowOrdinalCandidates
    $script:CodexPlusNativeTaskbarWindowStates = $Instance.TaskbarWindowStates
    $script:CodexPlusProjectWindowOrder = @($Instance.ProjectWindowOrder)

    $expectedUserDataDir = Normalize-CodexPlusMatchPath -Path $Instance.UserDataDirectory
    $matching = @(Get-CodexDesktopProcesses | Where-Object {
        if (-not (Test-CodexProcessIsBrowserProcess -Process $_)) { return $false }
        if ($expectedUserDataDir) {
            return (Get-CodexProcessUserDataDirectory -Process $_) -eq $expectedUserDataDir
        }
        return Test-CodexProcessHasRtlDebugPort -Process $_ -Port $Instance.Port
    })
    foreach ($process in $matching) {
        $Instance.LastBrowserPid = [int]$process.ProcessId
        $Instance.SeenProcessIds[[string]$process.ProcessId] = $true
        if ($Instance.JobHandle -and $Instance.JobHandle -ne [IntPtr]::Zero) {
            try { Add-CodexPlusProcessToJob -JobHandle $Instance.JobHandle -ProcessId ([int]$process.ProcessId) | Out-Null } catch { }
        }
        if ($Shared.Watcher) {
            try { $Shared.Watcher.AddWatchedProcessId([int]$process.ProcessId) } catch { }
        }
    }
    if ($matching.Count -gt 0) { $Instance.HasSeenProcess = $true }
    $hasVisibleWindow = @($matching | Where-Object { Test-CodexProcessHasVisibleWindow -Process $_ }).Count -gt 0
    if (-not $hasVisibleWindow) {
        $Instance.VisibleWindowObservationCount = 0
        $Instance.LastVisibleWindowObservationAt = [DateTime]::MinValue
    } else {
        $now = [DateTime]::UtcNow
        $last = $Instance.LastVisibleWindowObservationAt
        if ($last -eq [DateTime]::MinValue -or ($now - $last).TotalMilliseconds -ge 1000) {
            $Instance.VisibleWindowObservationCount = [int]$Instance.VisibleWindowObservationCount + 1
            $Instance.LastVisibleWindowObservationAt = $now
        }
        if ($Instance.VisibleWindowObservationCount -ge 2) {
            $Instance.HasSeenWindow = $true
        }
    }

    # Page injection is owned by the persistent CDP worker. Ordinary refreshes
    # only reconcile native process/window state. A usage refresh also publishes
    # the new cached title to every live Codex page so the header is not stale.
    Maximize-CodexPlusWindows -Port $Instance.Port -LauncherKey $Instance.Key `
        -AgentTitle ([string]$Instance.AgentTitle) `
        -NeedsInput:([bool]$Instance.TaskbarNeedsInput) `
        -ClearNeedsInput:([bool]$Instance.TaskbarNeedsInputKnown -and -not [bool]$Instance.TaskbarNeedsInput) `
        -Working:([bool]$Instance.TaskbarWorking) `
        -ClearWorking:([bool]$Instance.TaskbarWorkingKnown -and -not [bool]$Instance.TaskbarWorking) `
        -UnreadCount ([int]$Instance.TaskbarUnreadCount) `
        -ClearUnread:([bool]$Instance.TaskbarUnreadKnown -and [int]$Instance.TaskbarUnreadCount -le 0) `
        -StateMap $Instance.TaskbarWindowStates | Out-Null
    Update-CodexWindowTitles -Port $Instance.Port -LauncherKey $Instance.Key `
        -AgentTitle ([string]$Instance.AgentTitle) `
        -NeedsInput:([bool]$Instance.TaskbarNeedsInput) `
        -ClearNeedsInput:([bool]$Instance.TaskbarNeedsInputKnown -and -not [bool]$Instance.TaskbarNeedsInput) `
        -Working:([bool]$Instance.TaskbarWorking) `
        -ClearWorking:([bool]$Instance.TaskbarWorkingKnown -and -not [bool]$Instance.TaskbarWorking) `
        -UnreadCount ([int]$Instance.TaskbarUnreadCount) `
        -ClearUnread:([bool]$Instance.TaskbarUnreadKnown -and [int]$Instance.TaskbarUnreadCount -le 0) `
        -StateMap $Instance.TaskbarWindowStates | Out-Null

    # Discovered target injection remains owned by the persistent browser CDP
    # session. It opens a bounded page socket only for the injection itself; the
    # usage-only call above performs one additional bounded Runtime.evaluate.
    $Instance.InjectedTargetIds = $script:CodexPlusInjectedTargetIds
    $Instance.KnownWindowHandles = $script:CodexPlusKnownWindowHandles
    $Instance.PrimaryWindowHandles = $script:CodexPlusPrimaryWindowHandles
    $Instance.WindowProjectNames = $script:CodexPlusWindowProjectNames
    $Instance.WindowTitleOrdinals = $script:CodexPlusWindowTitleOrdinals
    $Instance.WindowOrdinalCandidates = $script:CodexPlusWindowOrdinalCandidates
    $Instance.ProjectWindowOrder = @($script:CodexPlusProjectWindowOrder)
    $Instance.LastRefresh = [DateTimeOffset]::UtcNow
} catch {
    $errorMessage = $_.Exception.Message
} finally {
    [void]$Shared.Queue.Enqueue([pscustomobject]@{ kind='refresh-complete'; launcher_key=[string]$Instance.Key; error=$errorMessage })
    [void]$Shared.Signal.Set()
}
'@
            $patchScript = Join-Path $runtimeRoot 'patch.ps1'
            [void]$worker.AddScript($workerScript).AddArgument($shared).AddArgument($Instance).AddArgument($script:CodexPlusRateLimitTitleCache).AddArgument($patchScript).AddArgument($publishUsageNow)
            $Instance.RefreshPowerShell = $worker
            $Instance.RefreshRunning = $true
            $Instance.RefreshPending = $false
            $Instance.RefreshAsync = $worker.BeginInvoke()
            Add-EventCount 'refresh_worker_started'
        }

        function Remove-ManagerInstance {
            param(
                [string]$Key,
                [switch]$StopProcesses,
                [switch]$StopManagerWhenEmpty
            )
            if (-not $instances.ContainsKey($Key)) { return }
            $instance = $instances[$Key]
            if ($shared.Watcher) {
                foreach ($pidStr in @($instance.SeenProcessIds.Keys)) {
                    try { $shared.Watcher.RemoveWatchedProcessId([int]$pidStr) } catch { }
                }
            }
            if ($StopProcesses) {
                if ($instance.JobHandle -and $instance.JobHandle -ne [IntPtr]::Zero) {
                    try { Stop-CodexPlusJobObject -JobHandle $instance.JobHandle | Out-Null } catch { }
                    $instance.JobHandle = [IntPtr]::Zero
                }
                $knownProcessIds = @($instance.SeenProcessIds.Keys | ForEach-Object { [int]$_ })
                try {
                    Stop-CodexDesktopProcesses -Port $instance.Port -LauncherKey $instance.Key -CurrentInstanceOnly -KnownProcessIds $knownProcessIds
                } catch { }
            } else {
                if ($instance.JobHandle -and $instance.JobHandle -ne [IntPtr]::Zero) {
                    try { [CodexPlusJobObject]::CloseHandle($instance.JobHandle) | Out-Null } catch { }
                    $instance.JobHandle = [IntPtr]::Zero
                }
            }
            foreach ($workerState in @($instance.InjectionWorkers.Values)) {
                try { if ($workerState.Worker) { $workerState.Worker.Dispose() } } catch { }
            }
            $instance.InjectionWorkers.Clear()
            $instance.InjectingTargetIds.Clear()
            Stop-RefreshWorker -Instance $instance
            Stop-TaskbarNeedsInputScanWorker -Instance $instance
            foreach ($targetId in @($instance.TaskbarReporters.Keys)) { Stop-TaskbarStateReporter -Instance $instance -TargetId $targetId }
            Stop-PageHealthScanWorker -Instance $instance
            Stop-CdpWorker -Instance $instance
            $instances.Remove($Key)
            Add-EventCount 'instance_removed'
            Write-ManagerLog -Event 'instance-removed' -Fields @{ launcher_key=$Key; stop_processes=[bool]$StopProcesses }
            if ($instances.Count -eq 0) {
                Set-ManagerTask -Key 'manager-idle' -DelayMilliseconds 500 -Kind 'manager-idle' -Data $null
                # Most removals keep the coordinator alive for a short idle
                # grace period.  Explicit unregister/startup-timeout callers
                # can request an immediate stop so a busy event queue cannot
                # leave a stale manager behind for the next launch.
                if ($StopManagerWhenEmpty) {
                    $managerState.Stopping = $true
                }
            }
        }

        function Resolve-ManagerOrphanProcesses {
            param(
                [Parameter(Mandatory)]$Instance,
                [object[]]$ProcessDiagnostics = @(),
                [Parameter(Mandatory)]$CdpSnapshot,
                [Parameter(Mandatory)][string]$Reason
            )

            if (Test-ManagerInstanceHasOpenWindow -Instance $Instance) {
                Write-ManagerLog -Event 'orphan-cleanup-skipped' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    reason='window-present-before-cleanup'
                    requested_reason=$Reason
                }
                return
            }
            $currentMatching = @(Get-ManagerMatchingProcesses -Instance $Instance)
            $currentVisibleWindowCount = 0
            foreach ($process in @($currentMatching)) {
                try { $currentVisibleWindowCount += @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId)).Count } catch { }
            }
            if ($currentVisibleWindowCount -gt 0 -or (Test-ManagerInstanceHasOpenWindow -Instance $Instance)) {
                Write-ManagerLog -Event 'orphan-cleanup-skipped' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    reason='window-reappeared-before-cleanup'
                    requested_reason=$Reason
                    visible_window_count=$currentVisibleWindowCount
                    process_ids=@($currentMatching | ForEach-Object { [int]$_.ProcessId })
                }
                $Instance.HasSeenWindow = $true
                return
            }

            $cleanupId = [Guid]::NewGuid().ToString()
            $processIdsBefore = @($currentMatching | ForEach-Object { [int]$_.ProcessId })
            $processTreeBefore = @(Get-ManagerProcessTreeDiagnostics -Instance $Instance)
            $diagnosticsBefore = @($ProcessDiagnostics)
            if ($diagnosticsBefore.Count -eq 0) {
                try { $diagnosticsBefore = @(Get-ManagerProcessDiagnostics -Instance $Instance) } catch { }
            }
            $windowHandlesBefore = @(
                $diagnosticsBefore |
                    ForEach-Object { @($_.windows) } |
                    ForEach-Object { [int64]$_.handle } |
                    Where-Object { $_ -gt 0 }
            )
            $visibleWindowHandlesBefore = @(
                $diagnosticsBefore |
                    ForEach-Object { @($_.windows) } |
                    Where-Object { $_.visible } |
                    ForEach-Object { [int64]$_.handle } |
                    Where-Object { $_ -gt 0 }
            )
            Write-ManagerLog -Event 'orphan-cleanup-started' -Fields @{
                cleanup_id=$cleanupId
                launcher_key=$Instance.Key
                port=$Instance.Port
                reason=$Reason
                process_ids=$processIdsBefore
                process_diagnostics=$diagnosticsBefore
                process_tree=$processTreeBefore
                associated_window_handles=$windowHandlesBefore
                associated_window_count=$windowHandlesBefore.Count
                associated_visible_window_count=$visibleWindowHandlesBefore.Count
                cdp_snapshot=$CdpSnapshot
                all_windows_closed=$true
                automatic=$true
            }

            $cleanupError = ''
            try {
                # Remove-ManagerInstance scopes termination to this instance's
                # profile/port and its recorded process tree. It also closes
                # the instance Job Object, which catches children that have
                # disappeared from the current process snapshot.
                Remove-ManagerInstance -Key $Instance.Key -StopProcesses
            } catch {
                $cleanupError = $_.Exception.ToString()
            }

            # Process termination is asynchronous from the manager's point of
            # view.  Give the exact instance a short, bounded grace period so
            # the completion record reflects the settled native state instead
            # of a transient PID that is already on its way out.
            $terminationWaitStarted = [DateTime]::UtcNow
            $terminationDeadline = $terminationWaitStarted.AddMilliseconds(3000)
            $remainingMatching = @()
            $remainingTree = @()
            $remainingDiagnostics = @()
            do {
                $matchingSnapshot = @()
                try { $matchingSnapshot = @(Get-ManagerMatchingProcesses -Instance $Instance) } catch { $matchingSnapshot = @() }
                $remainingMatching = @(
                    foreach ($candidate in $matchingSnapshot) {
                        $probeFailed = $false
                        $live = $null
                        try { $live = Get-Process -Id ([int]$candidate.ProcessId) -ErrorAction SilentlyContinue } catch { $probeFailed = $true }
                        # WMI can retain an exited browser row for a short
                        # interval.  Only a live process counts as a failed
                        # cleanup; a probe error stays conservative.
                        if ($probeFailed -or ($live -and -not $live.HasExited)) { $candidate }
                    }
                )
                try {
                    $remainingTree = @(
                        Get-ManagerProcessTreeDiagnostics -Instance $Instance |
                            Where-Object { $_.process_alive -ne $false }
                    )
                } catch { $remainingTree = @() }
                try { $remainingDiagnostics = @(Get-ManagerProcessDiagnostics -Instance $Instance) } catch { $remainingDiagnostics = @() }
                if ($remainingMatching.Count -eq 0 -or [DateTime]::UtcNow -ge $terminationDeadline) { break }
                Start-Sleep -Milliseconds 100
            } while ($true)
            $terminationWaitMilliseconds = [int][Math]::Max(0, ([DateTime]::UtcNow - $terminationWaitStarted).TotalMilliseconds)
            $remainingWindowHandles = @(
                $remainingDiagnostics |
                    ForEach-Object { @($_.windows) } |
                    ForEach-Object { [int64]$_.handle } |
                    Where-Object { $_ -gt 0 }
            )
            $remainingVisibleWindowHandles = @(
                $remainingDiagnostics |
                    ForEach-Object { @($_.windows) } |
                    Where-Object { $_.visible } |
                    ForEach-Object { [int64]$_.handle } |
                    Where-Object { $_ -gt 0 }
            )
            $remainingOpenWindow = $false
            try { $remainingOpenWindow = [bool](Test-ManagerInstanceHasOpenWindow -Instance $Instance) } catch { $remainingOpenWindow = $true }
            Write-ManagerLog -Event 'orphan-cleanup-complete' -Fields @{
                cleanup_id=$cleanupId
                launcher_key=$Instance.Key
                port=$Instance.Port
                reason=$Reason
                process_ids_before=$processIdsBefore
                process_ids_after=@($remainingMatching | ForEach-Object { [int]$_.ProcessId })
                process_tree_after=$remainingTree
                process_diagnostics_after=$remainingDiagnostics
                associated_window_handles_after=$remainingWindowHandles
                associated_window_count_after=$remainingWindowHandles.Count
                associated_visible_window_count_after=$remainingVisibleWindowHandles.Count
                all_associated_windows_closed=(-not $remainingOpenWindow)
                remaining_process_count=$remainingMatching.Count
                remaining_process_tree_count=$remainingTree.Count
                termination_wait_milliseconds=$terminationWaitMilliseconds
                success=[string]::IsNullOrWhiteSpace($cleanupError) -and $remainingMatching.Count -eq 0 -and $remainingWindowHandles.Count -eq 0 -and -not $remainingOpenWindow
                error=$cleanupError
                automatic=$true
            }
            # Process-stop events may already have removed the browser from SeenProcessIds.
            if ($identity.ManagerKey -eq 'shared' -and $Instance.Key -eq 'shared' -and
                $Instance.LastBrowserPid -gt 0 -and $Instance.HasSeenWindow -and
                (Normalize-CodexPlusMatchPath $Instance.UserDataDirectory) -eq (Normalize-CodexPlusMatchPath (Get-CodexPlusUserDataDirectory))) {
                try {
                    $recoveryScript = Join-Path $runtimeRoot 'src/runtime/update-recovery.ps1'
                    . $recoveryScript
                    $handoff = Find-CodexUpdateHandoff -BrowserPid $Instance.LastBrowserPid -RegisteredAt $Instance.RegisteredAt
                    if ($handoff) {
                        Write-ManagerLog -Event 'update-handoff' -Fields @{ browser_pid=$Instance.LastBrowserPid; attempt=$handoff.Id; from=$handoff.Version }
                        $arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $recoveryScript),
                            '-UpdateAttempt',$handoff.Id,'-OldVersion',$handoff.Version,'-PreviousManager',$PID)
                        $worker = Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList $arguments -PassThru -ErrorAction Stop
                        Write-ManagerLog -Event 'update-recovery-started' -Fields @{ attempt=$handoff.Id; worker_pid=$worker.Id }
                    } else {
                        Write-ManagerLog -Event 'update-recovery-skipped' -Fields @{ browser_pid=$Instance.LastBrowserPid; reason='no-recent-store-handoff' }
                    }
                } catch {
                    Write-ManagerLog -Event 'update-recovery-error' -Fields @{ error=$_.Exception.Message }
                }
            }
            # Finish and persist the cleanup record before stopping an idle
            # manager.  This ordering guarantees that automatic cleanup is
            # auditable even when the manager has no remaining instances.
            if ($managerState -and $instances -and $instances.Count -eq 0) {
                $managerState.Stopping = $true
            }
        }

        function Test-ManagerInstanceHasOpenWindow {
            param($Instance)
            try {
                foreach ($process in @(Get-ManagerMatchingProcesses -Instance $Instance)) {
                    if (@(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId)).Count -gt 0) { return $true }
                    foreach ($handle in @(Get-CodexTopLevelWindowHandles -ProcessId ([int]$process.ProcessId))) {
                        if (Test-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$handle)) { return $true }
                    }
                }
            } catch {
                # A failed native-window query cannot establish that a process is orphaned.
                return $true
            }
            return $false
        }

        function Test-ManagerInstanceClosed {
            param($Instance)
            if (-not $Instance) { return }
            $matching = @(Get-ManagerMatchingProcesses -Instance $Instance)
            foreach ($process in $matching) {
                $Instance.SeenProcessIds[[string]$process.ProcessId] = $true
                Add-ProcessToManagerJob -Instance $Instance -ProcessId ([int]$process.ProcessId)
            }
            $visible = @($matching | Where-Object { Test-CodexProcessHasVisibleWindow -Process $_ }).Count
            $windowSnapshot = @(
                foreach ($process in $matching) {
                    $topLevelHandles = @()
                    $handles = @()
                    $minimizedHandles = @()
                    try { $topLevelHandles = @(Get-CodexTopLevelWindowHandles -ProcessId ([int]$process.ProcessId)) } catch { }
                    try { $handles = @($topLevelHandles | Where-Object { $_ -in @(Get-CodexVisibleWindowHandles -ProcessId ([int]$process.ProcessId)) }) } catch { }
                    try { $minimizedHandles = @($topLevelHandles | Where-Object { Test-CodexNativeWindowMinimized -WindowHandle ([IntPtr]$_) }) } catch { }
                    $mainWindowHandle = 0
                    try { $mainWindowHandle = [int64](Get-Process -Id $process.ProcessId -ErrorAction Stop).MainWindowHandle } catch { }
                    [ordered]@{
                        process_id = [int]$process.ProcessId
                        main_window_handle = $mainWindowHandle
                        top_level_window_handles = @($topLevelHandles | ForEach-Object { [int64]$_ })
                        top_level_window_count = $topLevelHandles.Count
                        visible_window_handles = @($handles | ForEach-Object { [int64]$_ })
                        minimized_window_handles = @($minimizedHandles | ForEach-Object { [int64]$_ })
                        minimized_window_count = $minimizedHandles.Count
                    }
                }
            )
            $topLevelWindowCount = @($windowSnapshot | ForEach-Object { [int]$_.top_level_window_count } | Measure-Object -Sum).Sum
            $visibleWindowCount = @($windowSnapshot | ForEach-Object { @($_.visible_window_handles) }).Count
            $minimizedWindowCount = @($windowSnapshot | ForEach-Object { @($_.minimized_window_handles) }).Count
            $hasVisibleWindow = ($visible -gt 0 -or $visibleWindowCount -gt 0)
            $hasMinimizedWindow = $minimizedWindowCount -gt 0
            $hasMainWindowHandle = @($windowSnapshot | Where-Object { [int64]$_.main_window_handle -ne 0 }).Count -gt 0
            if (-not $hasVisibleWindow) {
                $Instance.VisibleWindowObservationCount = 0
                $Instance.LastVisibleWindowObservationAt = [DateTime]::MinValue
            } else {
                $now = [DateTime]::UtcNow
                $last = $Instance.LastVisibleWindowObservationAt
                if ($last -eq [DateTime]::MinValue -or ($now - $last).TotalMilliseconds -ge 1000) {
                    $Instance.VisibleWindowObservationCount = [int]$Instance.VisibleWindowObservationCount + 1
                    $Instance.LastVisibleWindowObservationAt = $now
                }
                if ($Instance.VisibleWindowObservationCount -ge 2) {
                    $Instance.HasSeenWindow = $true
                }
            }
            $allProcessDiagnostics = @(Get-ManagerProcessDiagnostics -Instance $Instance)
            $processTreeDiagnostics = @(Get-ManagerProcessTreeDiagnostics -Instance $Instance)
            $allTargets = @(Get-CodexDevToolsTargets -Port $Instance.Port)
            $targets = @($allTargets | Where-Object { Test-CodexDevToolsTarget -Target $_ })
            $cdpSnapshot = Get-ManagerCdpDiagnostics -Port $Instance.Port -KnownTargets $allTargets
            $isAgent = ($Instance.Key -like 'codex-agent-*')
            # Hidden Chromium utility windows are diagnostic artifacts, not
            # evidence that a user-facing Codex window is still open.
            # Minimized windows are open regardless of visibility, startup
            # history, launcher identity, or the availability of CDP targets.
            if (-not $Instance.HasSeenWindow -and
                $hasMainWindowHandle -and
                $topLevelWindowCount -gt 0 -and
                $visibleWindowCount -eq 0 -and
                $targets.Count -gt 0) {
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    top_level_window_count=$topLevelWindowCount
                    visible_window_count=$visibleWindowCount
                    devtools_target_count=$targets.Count
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='keep-hidden-startup-window'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                return
            }
            if ($hasMinimizedWindow -and $matching.Count -gt 0) {
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    minimized_window_count=$minimizedWindowCount
                    devtools_target_count=$targets.Count
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='keep-minimized-window'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                $Instance.HasSeenWindow = $true
                return
            }
            if ($targets.Count -eq 0 -and $matching.Count -gt 0 -and
                ([DateTime]::UtcNow -ge $Instance.StartupDeadline -or $Instance.HasSeenTarget)) {
                if ($visible -gt 0 -or $visibleWindowCount -gt 0) {
                    Write-ManagerLog -Event 'close-check' -Fields @{
                        launcher_key=$Instance.Key
                        port=$Instance.Port
                        matching_process_count=$matching.Count
                        visible_process_count=$visible
                        visible_window_count=$visibleWindowCount
                        devtools_target_count=0
                        process_snapshot=$windowSnapshot
                        has_seen_target=[bool]$Instance.HasSeenTarget
                        action='keep-visible-no-devtools-targets'
                        process_diagnostics=$allProcessDiagnostics
                        process_tree=$processTreeDiagnostics
                        cdp_snapshot=$cdpSnapshot
                    }
                    $Instance.HasSeenWindow = $true
                    return
                }
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    devtools_target_count=0
                    process_snapshot=$windowSnapshot
                    has_seen_target=[bool]$Instance.HasSeenTarget
                    action='auto-clean-orphan-processes'
                    cleanup_reason='empty-devtools-target-list'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                Resolve-ManagerOrphanProcesses -Instance $Instance -ProcessDiagnostics $allProcessDiagnostics -CdpSnapshot $cdpSnapshot -Reason 'empty-devtools-target-list'
                return
            }
            if ($hasVisibleWindow) {
                if ($Instance.VisibleWindowObservationCount -ge 2) {
                    $Instance.HasSeenWindow = $true
                }
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='keep-visible'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                return
            }
            if ($Instance.HasSeenWindow -or ($isAgent -and $Instance.HasSeenTarget)) {
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='auto-clean-orphan-processes'
                    cleanup_reason='all-windows-closed'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                Resolve-ManagerOrphanProcesses -Instance $Instance -ProcessDiagnostics $allProcessDiagnostics -CdpSnapshot $cdpSnapshot -Reason 'all-windows-closed'
            } elseif ([DateTime]::UtcNow -ge $Instance.StartupDeadline -and $matching.Count -eq 0) {
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='remove-startup-timeout'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
                Remove-ManagerInstance -Key $Instance.Key -StopManagerWhenEmpty
            } else {
                Write-ManagerLog -Event 'close-check' -Fields @{
                    launcher_key=$Instance.Key
                    port=$Instance.Port
                    matching_process_count=$matching.Count
                    visible_process_count=$visible
                    visible_window_count=$visibleWindowCount
                    process_snapshot=$windowSnapshot
                    has_seen_window=[bool]$Instance.HasSeenWindow
                    action='keep-not-ready'
                    process_diagnostics=$allProcessDiagnostics
                    process_tree=$processTreeDiagnostics
                    cdp_snapshot=$cdpSnapshot
                }
            }
        }

        function Get-UsageCandidate {
            param([string[]]$Paths)
            $sessionsRoot = Join-Path $env:USERPROFILE '.codex\sessions'
            $pathList = @($Paths | Where-Object { $_ } | Select-Object -Unique)
            $isFallbackScan = $pathList.Count -eq 0
            $files = @()
            if ($isFallbackScan) {
                # The fallback is intentionally infrequent. Normal session
                # writes only re-read the changed file and reuse this cache,
                # avoiding a recursive directory walk and 100 JSON parses per
                # FileSystemWatcher debounce window.
                $recentFiles = @(Get-ChildItem -LiteralPath $sessionsRoot -Recurse -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 100)
                $recentPaths = @($recentFiles | ForEach-Object { [string]$_.FullName })
                foreach ($cacheKey in @($usageFileCache.Keys)) {
                    if ($cacheKey -notin $recentPaths) { $usageFileCache.Remove($cacheKey) }
                }
                $files = @($recentFiles)
            } else {
                $files = @(
                    foreach ($path in $pathList) {
                        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
                            $usageFileCache.Remove([string]$path)
                            continue
                        }
                        $file = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
                        if ($file -and $file.Extension -ieq '.jsonl') { $file }
                    }
                )
            }

            foreach ($file in $files) {
                $cacheKey = [string]$file.FullName
                $lastWriteTime = $file.LastWriteTimeUtc
                $fileLength = [int64]$file.Length
                $cachedEntry = $usageFileCache[$cacheKey]
                if ($cachedEntry -and
                    [int64]$cachedEntry.length -eq $fileLength -and
                    [int64]$cachedEntry.last_write_ticks -eq [int64]$lastWriteTime.Ticks) {
                    continue
                }

                $tailLines = if ($file.Length -gt 65536) {
                    Get-CodexFastTailLines -Path $file.FullName -MaxLines 10
                } else {
                    Get-Content -LiteralPath $file.FullName -Tail 10 -ErrorAction SilentlyContinue
                }
                # Most session records do not contain usage data. Avoid
                # ConvertFrom-Json allocations for those lines altogether.
                $rateLimitLines = @($tailLines | Where-Object { $_ -match '"rate_limits"\s*:' })
                $rateLimits = $null
                $rateLimitTimestamp = $null
                foreach ($line in $rateLimitLines) {
                    try { $object = $line | ConvertFrom-Json } catch { continue }
                    $payload = if ($object.payload -is [pscustomobject]) { $object.payload } elseif ($object.event_msg -is [pscustomobject]) { $object.event_msg } else { $null }
                    if ($payload -and $payload.rate_limits -and $payload.rate_limits.primary) {
                        $recordTimestamp = [DateTimeOffset]$lastWriteTime
                        if ($object.timestamp) {
                            try {
                                $recordTimestamp = [DateTimeOffset]::Parse(
                                    [string]$object.timestamp,
                                    [Globalization.CultureInfo]::InvariantCulture,
                                    [Globalization.DateTimeStyles]::AssumeUniversal
                                )
                            } catch { }
                        }
                        if ($null -eq $rateLimitTimestamp -or $recordTimestamp -ge $rateLimitTimestamp) {
                            $rateLimits = $payload.rate_limits
                            $rateLimitTimestamp = $recordTimestamp
                        }
                    }
                }

                # FileSystemWatcher can report the write before the token_count
                # record is flushed. Preserve the last valid usage record when
                # that happens; the next periodic fallback can replace it once
                # the record is visible.
                $storedRateLimits = if ($rateLimits) { $rateLimits } elseif ($cachedEntry) { $cachedEntry.rate_limits } else { $null }
                $storedTimestamp = if ($rateLimitTimestamp) { $rateLimitTimestamp } elseif ($cachedEntry) { $cachedEntry.record_timestamp } else { $null }
                $usageFileCache[$cacheKey] = [pscustomobject]@{
                    path = $cacheKey
                    length = $fileLength
                    last_write_ticks = [int64]$lastWriteTime.Ticks
                    last_write_time = $lastWriteTime
                    rate_limits = $storedRateLimits
                    record_timestamp = $storedTimestamp
                }
            }

            $bestCandidate = $null
            foreach ($entry in @($usageFileCache.Values)) {
                if (-not $entry.rate_limits -or
                    -not $entry.rate_limits.primary -or
                    $null -eq $entry.rate_limits.primary.used_percent -or
                    $null -eq $entry.rate_limits.primary.resets_at) { continue }
                $recordTimestamp = if ($entry.record_timestamp) {
                    [DateTimeOffset]$entry.record_timestamp
                } else {
                    [DateTimeOffset]$entry.last_write_time
                }
                $candidate = [pscustomobject]@{
                    RateLimits = $entry.rate_limits
                    Path = $entry.path
                    LastWriteTime = [DateTime]$entry.last_write_time
                    RecordTimestamp = $recordTimestamp
                }
                if (-not $bestCandidate -or
                    $candidate.RecordTimestamp -gt $bestCandidate.RecordTimestamp -or
                    ($candidate.RecordTimestamp -eq $bestCandidate.RecordTimestamp -and $candidate.LastWriteTime -gt $bestCandidate.LastWriteTime)) {
                    $bestCandidate = $candidate
                }
            }
            return $bestCandidate
        }

        function Get-UsageLimitFingerprint {
            param($RateLimits)
            if (-not $RateLimits) { return '' }
            return ([ordered]@{
                primary = $RateLimits.primary
                secondary = $RateLimits.secondary
            } | ConvertTo-Json -Depth 8 -Compress)
        }

        function Schedule-UsageBoundary {
            Remove-ManagerTask -Key 'usage-boundary'
            $cache = $script:CodexPlusRateLimitTitleCache
            if (-not $cache) { return }
            $now = [DateTimeOffset]::UtcNow
            $next = $null
            foreach ($window in @($cache.primary, $cache.secondary)) {
                if (-not $window -or $null -eq $window.resets_at) { continue }
                $reset = [DateTimeOffset]::FromUnixTimeSeconds([long]$window.resets_at)
                $remaining = $reset - $now
                if ($remaining.TotalSeconds -le 0) { continue }
                if ($remaining.TotalDays -ge 1) {
                    $units = [Math]::Round($remaining.TotalDays, 0, [MidpointRounding]::AwayFromZero)
                    $countdownBoundary = $reset.AddDays(-($units - 0.5)).AddMilliseconds(50)
                } elseif ($remaining.TotalHours -ge 1) {
                    $units = [Math]::Ceiling($remaining.TotalHours)
                    $countdownBoundary = $reset.AddHours(-($units - 1)).AddMilliseconds(50)
                } else {
                    $units = [Math]::Ceiling($remaining.TotalMinutes)
                    $countdownBoundary = $reset.AddMinutes(-($units - 1)).AddMilliseconds(50)
                }
                if ($countdownBoundary -gt $now -and ($null -eq $next -or $countdownBoundary -lt $next)) {
                    $next = $countdownBoundary
                }

                $windowMinutes = if ($null -ne $window.window_minutes -and [int]$window.window_minutes -gt 0) { [int]$window.window_minutes } else { 10080 }
                $windowStart = $reset.AddMinutes(-$windowMinutes)
                $windowSeconds = [double]($windowMinutes * 60)
                $elapsedSeconds = [Math]::Max(0, [Math]::Min($windowSeconds, ($now - $windowStart).TotalSeconds))
                $elapsedPercent = [Math]::Floor(($elapsedSeconds / $windowSeconds) * 100)
                if ($elapsedPercent -lt 100) {
                    $elapsedBoundary = $windowStart.AddSeconds($windowSeconds * (($elapsedPercent + 1) / 100)).AddMilliseconds(50)
                    if ($elapsedBoundary -gt $now -and ($null -eq $next -or $elapsedBoundary -lt $next)) {
                        $next = $elapsedBoundary
                    }
                }
            }
            if ($null -eq $next) { return }
            $delay = [Math]::Max(1, [int][Math]::Min([int]::MaxValue, ($next - $now).TotalMilliseconds))
            Set-ManagerTask -Key 'usage-boundary' -DelayMilliseconds $delay -Kind 'usage-boundary' -Data $null
        }

        function Refresh-GlobalUsage {
            param([string[]]$Paths)
            $candidate = Get-UsageCandidate -Paths $Paths
            if ($candidate) {
                $fingerprint = Get-UsageLimitFingerprint -RateLimits $candidate.RateLimits
                $previousFingerprint = if ($script:CodexPlusRateLimitTitleCache -and $script:CodexPlusRateLimitTitleCache.fingerprint) {
                    [string]$script:CodexPlusRateLimitTitleCache.fingerprint
                } elseif ($script:CodexPlusRateLimitTitleCache) {
                    Get-UsageLimitFingerprint -RateLimits $script:CodexPlusRateLimitTitleCache
                } else { '' }
                $usageChanged = $fingerprint -ne $previousFingerprint
                $script:CodexPlusRateLimitTitleCache = [pscustomobject]@{
                    fetched_at = [DateTimeOffset]::UtcNow
                    primary = $candidate.RateLimits.primary
                    secondary = $candidate.RateLimits.secondary
                    fingerprint = $fingerprint
                    source_path = $candidate.Path
                }
                $managerState.UsageSource = $candidate.Path
                Schedule-UsageBoundary
                if ($usageChanged) {
                    $managerState.UsageRevision += 1
                    Add-EventCount 'usage_revision'
                    foreach ($instance in @($instances.Values)) { Refresh-ManagerInstance -Instance $instance -PublishUsage }
                }
            } elseif (@($Paths).Count -gt 0) {
                # The write notification may have preceded the flush. Retry
                # after the producer has had time to finish the JSONL record.
                Set-ManagerTask -Key 'usage-retry' -DelayMilliseconds 500 -Kind 'usage-refresh' -Data $null
            }
            if (@($Paths).Count -gt 0) {
                Update-CodexPrematureSessionState -Paths $Paths
                Update-CodexAutoContinueSessionState -Paths $Paths
                foreach ($pendingMap in @($script:CodexPlusPrematurePending, $script:CodexPlusAutoContinuePending)) {
                    foreach ($path in @($pendingMap.Keys)) {
                        $pending = $pendingMap[$path]
                        if (-not $pending) { continue }
                        $due = if ($pending.shell_error) { [DateTime]::UtcNow } else { $pending.last_activity.AddSeconds(120) }
                        $delay = [Math]::Max(1, [int][Math]::Min([int]::MaxValue, ($due - [DateTime]::UtcNow).TotalMilliseconds))
                        Set-ManagerTask -Key ("session-alert:$path") -DelayMilliseconds $delay -Kind 'session-alert' -Data $path
                    }
                }
            }
        }

        function Refresh-PrematureSessionWatchdog {
            $sessionsRoot = Join-Path $env:USERPROFILE '.codex\sessions'
            if (-not (Test-Path -LiteralPath $sessionsRoot -PathType Container)) { return }
            $paths = @(Get-ChildItem -LiteralPath $sessionsRoot -Recurse -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 100 | ForEach-Object { $_.FullName })
            if ($paths.Count -gt 0) {
                Update-CodexPrematureSessionState -Paths $paths
                Update-CodexAutoContinueSessionState -Paths $paths
            }
            foreach ($pendingMap in @($script:CodexPlusPrematurePending, $script:CodexPlusAutoContinuePending)) {
                foreach ($path in @($pendingMap.Keys)) {
                    $pending = $pendingMap[$path]
                    if (-not $pending) { continue }
                    $due = if ($pending.shell_error) { [DateTime]::UtcNow } else { $pending.last_activity.AddSeconds(120) }
                    $delay = [Math]::Max(1, [int][Math]::Min([int]::MaxValue, ($due - [DateTime]::UtcNow).TotalMilliseconds))
                    Set-ManagerTask -Key ("session-alert:$path") -DelayMilliseconds $delay -Kind 'session-alert' -Data $path
                }
            }
        }

        function Find-CodexAutoContinueTarget {
            param([Parameter(Mandatory)][string]$Session)
            $detail = (@{ session = $Session } | ConvertTo-Json -Compress)
            $probe = New-CodexCdpCommand -Id 91 -Method 'Runtime.evaluate' -Params @{
                expression = "JSON.stringify((()=>{const detail=$detail;return {can:Boolean(window.__CODEX_PLUS_AUTO_CONTINUE_CAN_HANDLE_ERROR?.(detail)),preference:Number(window.__CODEX_PLUS_AUTO_CONTINUE_PREFERS_ERROR?.(detail)||0)}})())"
                returnByValue = $true
            }
            $fallbackTarget = $null
            $bestTarget = $null
            $bestPreference = -1
            foreach ($instance in @($instances.Values)) {
                foreach ($target in @(Get-CodexDevToolsTargets -Port $instance.Port | Where-Object { Test-CodexDevToolsTarget -Target $_ })) {
                    try {
                        $probeResponse = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $probe
                        $probePayload = $probeResponse | ConvertFrom-Json
                        $probeResult = $probePayload.result.result.value | ConvertFrom-Json
                        if (-not [bool]$probeResult.can) { continue }
                        if (-not $fallbackTarget) { $fallbackTarget = $target }
                        $preference = [int]$probeResult.preference
                        if ($preference -gt $bestPreference) {
                            $bestPreference = $preference
                            $bestTarget = $target
                        }
                    } catch { }
                }
            }
            if ($bestTarget -and $bestPreference -gt 0) { return $bestTarget }
            return $fallbackTarget
        }

        function Publish-CodexUsageLimitNotice {
            param(
                [Parameter(Mandatory)]$Alert,
                [Parameter(Mandatory)][string]$Message
            )
            $notice = @{
                session = [string]$Alert.session
                name = [string]$Alert.name
                project = [string]$Alert.project
                message = $Message
            }
            $noticeJson = $notice | ConvertTo-Json -Compress
            $target = Find-CodexAutoContinueTarget -Session ([string]$Alert.session)
            if ($target) {
                $command = New-CodexCdpCommand -Id 93 -Method 'Runtime.evaluate' -Params @{
                    expression = "window.dispatchEvent(new CustomEvent('codex-plus-usage-limit-scheduled',{detail:$noticeJson}));"
                }
                try {
                    Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $command | Out-Null
                    return
                } catch { }
            }
            Show-CodexUsageLimitScheduledAlert -Alert $Alert -Message $Message
        }

        function Invoke-CodexAutoContinuation {
            param(
                [Parameter(Mandatory)]$Alert,
                [Parameter(Mandatory)][string]$AttemptKey,
                [ValidateSet('model-capacity','usage-limit')][string]$Trigger = 'model-capacity'
            )
            if ($script:CodexPlusAutoContinuationAttempted.ContainsKey($AttemptKey)) { return }
            $script:CodexPlusAutoContinuationAttempted[$AttemptKey] = $true
            $detail = (@{ session = [string]$Alert.session; attempt = $AttemptKey } | ConvertTo-Json -Compress)
            $selectedTarget = Find-CodexAutoContinueTarget -Session ([string]$Alert.session)
            $continuationStatus = 'failed'
            $continuationReason = 'no-live-codex-page'
            $continuationMessage = 'Auto-continue could not start because no live Codex page was available.'
            if ($selectedTarget) {
                $command = New-CodexCdpCommand -Id 92 -Method 'Runtime.evaluate' -Params @{
                    expression = "(async()=>{const detail=$detail;window.dispatchEvent(new CustomEvent('codex-plus-auto-continue',{detail}));const result=await window.__CODEX_PLUS_AUTO_CONTINUE_LAST_PROMISE;return JSON.stringify(result||{ok:false,reason:'handler-did-not-report'});})()"
                    awaitPromise = $true
                    returnByValue = $true
                }
                try {
                    $response = Invoke-CodexCdpCommand -WebSocketDebuggerUrl $selectedTarget.webSocketDebuggerUrl -Command $command
                    $value = $response.result.result.value
                    $result = if ($value -is [string]) { $value | ConvertFrom-Json } else { $value }
                    if ([bool]$result.ok) {
                        $continuationStatus = 'started'
                        $continuationReason = 'started'
                        $continuationMessage = if ($Trigger -eq 'usage-limit') {
                            'Auto-continue started a new turn after the usage-limit reset.'
                        } else {
                            'Auto-continue started a new turn after the model-capacity error.'
                        }
                    } elseif ($result.reason) {
                        $continuationReason = [string]$result.reason
                        $continuationMessage = if ($result.error) { "Auto-continue failed: $($result.error)" } elseif ($result.message) { [string]$result.message } else { "Auto-continue failed: $continuationReason." }
                    }
                } catch {
                    $continuationReason = 'cdp-dispatch-failed'
                    $continuationMessage = "Auto-continue could not reach the Codex page: $($_.Exception.Message)"
                }
            }
            Write-ManagerLog -Event (if ($continuationStatus -eq 'started') { 'auto-continue-started' } else { 'auto-continue-failed' }) -Fields @{
                session=[string]$Alert.session
                trigger=$Trigger
                reason=$continuationReason
                target_id=if ($selectedTarget) { [string]$selectedTarget.id } else { '' }
            }
            Show-CodexAutoContinueAlert -Status $continuationStatus -Message $continuationMessage -Session ([string]$Alert.session)
        }

        function Schedule-CodexUsageLimitContinuation {
            param([Parameter(Mandatory)]$Alert)
            $errorTimestamp = if ($Alert.last_activity) { [DateTime]$Alert.last_activity } else { $null }
            $plan = Get-CodexUsageLimitContinuationPlan -RateLimitCache $script:CodexPlusRateLimitTitleCache -ErrorMessage ([string]$Alert.error_message) -ErrorTimestamp $errorTimestamp
            if (-not $plan) {
                if ($errorTimestamp -and ([DateTime]::UtcNow - $errorTimestamp).TotalMinutes -gt 5) {
                    Write-ManagerLog -Event 'usage-limit-schedule-skipped' -Fields @{ session=[string]$Alert.session; reason='stale-or-already-reset' }
                    return
                }
                $message = 'Auto-continue could not be scheduled because the reset time was unavailable.'
                Publish-CodexUsageLimitNotice -Alert $Alert -Message $message
                Write-ManagerLog -Event 'usage-limit-schedule-failed' -Fields @{ session=[string]$Alert.session; reason='reset-time-unavailable' }
                return
            }
            $resetText = Format-CodexUsageLimitResetTime -ResetsAt ([long]$plan.reset_at)
            $message = "Auto-continue is scheduled for $resetText ($($plan.window_label) reset)."
            $due = [DateTimeOffset]::FromUnixTimeSeconds([long]$plan.reset_at).UtcDateTime.AddSeconds(1)
            $delay = [Math]::Max(1, [int][Math]::Min([int]::MaxValue, ($due - [DateTime]::UtcNow).TotalMilliseconds))
            $taskKey = "usage-limit-continue:$([string]$Alert.session)"
            Set-ManagerTask -Key $taskKey -DelayMilliseconds $delay -Kind 'usage-limit-continue' -Data ([pscustomobject]@{ alert=$Alert; plan=$plan })
            Publish-CodexUsageLimitNotice -Alert $Alert -Message $message
            Write-ManagerLog -Event 'usage-limit-scheduled' -Fields @{
                session=[string]$Alert.session
                reset_at=[long]$plan.reset_at
                window_label=[string]$plan.window_label
                source=[string]$plan.source
            }
        }

        function Invoke-CodexUsageLimitContinuation {
            param([Parameter(Mandatory)]$Data)
            $alert = $Data.alert
            $plan = $Data.plan
            $diagnostic = Get-CodexSessionDiagnostic -Path ([string]$alert.path)
            if (-not $diagnostic -or -not (Test-CodexUsageLimitError -Alert $diagnostic)) {
                Write-ManagerLog -Event 'usage-limit-continuation-skipped' -Fields @{ session=[string]$alert.session; reason='session-advanced-before-reset' }
                return
            }
            $attemptKey = "usage-limit:$([string]$alert.session):$([long]$plan.reset_at)"
            Invoke-CodexAutoContinuation -Alert $alert -AttemptKey $attemptKey -Trigger 'usage-limit'
        }

        function Publish-PrematureAlert {
            param([string]$Path)
            Update-CodexPrematureSessionState -Paths @($Path)
            Update-CodexAutoContinueSessionState -Paths @($Path)
            $allAlerts = @(Get-CodexPrematureSessionAlerts) + @(Get-CodexAutoContinueSessionAlerts)
            $seenAlertKeys = @{}
            foreach ($alert in $allAlerts) {
                $alertPath = if ($alert.path) { [string]$alert.path } else { $Path }
                $dedupeKey = "$alertPath|$([string]$alert.session)|$([string]$alert.record_timestamp)"
                if ($seenAlertKeys.ContainsKey($dedupeKey)) { continue }
                $seenAlertKeys[$dedupeKey] = $true
                if (Test-CodexUsageLimitError -Alert $alert) {
                    Schedule-CodexUsageLimitContinuation -Alert $alert
                    $script:CodexPlusPrematurePending.Remove($alertPath)
                    $script:CodexPlusAutoContinuePending.Remove($alertPath)
                    continue
                }
                if (Test-CodexAutomaticContinuationError -Alert $alert) {
                    # The manager is process-global for all Plus windows. Keep
                    # capacity retries keyed by thread so a failed continuation
                    # cannot recursively create another immediate attempt.
                    Invoke-CodexAutoContinuation -Alert $alert -AttemptKey ([string]$alert.session) -Trigger 'model-capacity'
                    $script:CodexPlusPrematurePending.Remove($alertPath)
                    $script:CodexPlusAutoContinuePending.Remove($alertPath)
                    continue
                }
                $runtimeState = Get-CodexPlusSessionRuntimeState -Session ([string]$alert.session) -Instances $instances
                if ($runtimeState -and [bool]$runtimeState.known -and [bool]$runtimeState.isResponseInProgress) {
                    # React's isResponseInProgress is the live execution state;
                    # the Stop button can remount independently of the turn.
                    # Keep the file pending and retry after the state settles.
                    foreach ($alertedKey in @($script:CodexPlusPrematureAlerted.Keys)) {
                        if ([string]$alertedKey -like "$Path|*") {
                            $script:CodexPlusPrematureAlerted.Remove($alertedKey)
                        }
                    }
                    Set-ManagerTask -Key ("session-alert:$Path") -DelayMilliseconds 15000 -Kind 'session-alert' -Data $Path
                    Write-ManagerLog -Event 'session-alert-deferred-active-runtime' -Fields @{
                        session=[string]$alert.session
                        path=$Path
                        source=[string]$runtimeState.source
                    }
                    continue
                }
                if ($runtimeState -and [bool]$runtimeState.known) {
                    $alert | Add-Member -NotePropertyName runtime_state -NotePropertyValue ([string]$runtimeState.source) -Force
                    $alert | Add-Member -NotePropertyName is_response_in_progress -NotePropertyValue ([bool]$runtimeState.isResponseInProgress) -Force
                    $alert | Add-Member -NotePropertyName active_flags -NotePropertyValue @($runtimeState.activeFlags) -Force
                } else {
                    $alert | Add-Member -NotePropertyName runtime_state -NotePropertyValue 'unavailable' -Force
                    $alert | Add-Member -NotePropertyName is_response_in_progress -NotePropertyValue $null -Force
                    $alert | Add-Member -NotePropertyName active_flags -NotePropertyValue @() -Force
                }
                Show-CodexPrematureSessionAlert -Alert $alert
                $alertJson = $script:CodexPlusPrematureAlertPayload
                $command = New-CodexCdpCommand -Id 91 -Method 'Runtime.evaluate' -Params @{
                    expression = "window.dispatchEvent(new CustomEvent('codex-plus-session-alert',{detail:$alertJson}));"
                }
                foreach ($instance in @($instances.Values)) {
                    foreach ($target in @(Get-CodexDevToolsTargets -Port $instance.Port | Where-Object { Test-CodexDevToolsTarget -Target $_ })) {
                        try { Invoke-CodexCdpCommand -WebSocketDebuggerUrl $target.webSocketDebuggerUrl -Command $command | Out-Null } catch { }
                    }
                }
            }
        }

        <# Usage Dashboard disabled: retain the server startup implementation for easy restoration.
        function Start-ManagerDashboard {
            if ($dashboard.PowerShell -and -not $dashboard.Async.IsCompleted) { return }
            if (-not (Test-TcpPortAvailable -Port 3000)) {
                $dashboard.State = 'external-transition'
                return
            }
            $dashboardScript = Join-Path $runtimeRoot 'src\runtime\dashboard-server.ps1'
            $dashboardRoot = Join-Path $runtimeRoot 'dashboard'
            $powerShell = [PowerShell]::Create()
            [void]$powerShell.AddCommand($dashboardScript).AddParameter('DashboardRoot', $dashboardRoot).AddParameter('Port', 3000)
            $dashboard.PowerShell = $powerShell
            $dashboard.Async = $powerShell.BeginInvoke()
            $dashboard.Root = $dashboardRoot
            $dashboard.State = 'starting'
            Set-ManagerTask -Key 'dashboard-check' -DelayMilliseconds 500 -Kind 'dashboard-check' -Data $null
        }
        #>

        function Get-ManagerStatus {
            $instanceStatus = foreach ($instance in @($instances.Values)) {
                [ordered]@{
                    launcher_key = $instance.Key
                    agent_title = [string]$instance.AgentTitle
                    port = $instance.Port
                    user_data_dir = $instance.UserDataDirectory
                    cdp_connected = [bool]$instance.CdpConnected
                    targets_seen = [bool]$instance.HasSeenTarget
                    injection_ready = (Get-ManagerVerifiedPayloadTargetCount -Instance $instance) -gt 0
                    visible_window_seen = [bool]$instance.HasSeenWindow
                    process_ids = @($instance.SeenProcessIds.Keys | ForEach-Object { [int]$_ })
                    injected_target_count = Get-ManagerVerifiedPayloadTargetCount -Instance $instance
                    taskbar_needs_input = [bool]$instance.TaskbarNeedsInput
                    taskbar_needs_input_known = [bool]$instance.TaskbarNeedsInputKnown
                    taskbar_needs_input_count = [int]$instance.TaskbarNeedsInputCount
                    taskbar_unread = [bool]($instance.TaskbarUnreadCount -gt 0)
                    taskbar_unread_known = [bool]$instance.TaskbarUnreadKnown
                    taskbar_unread_count = [int]$instance.TaskbarUnreadCount
                    taskbar_working = [bool]$instance.TaskbarWorking
                    taskbar_working_known = [bool]$instance.TaskbarWorkingKnown
                    taskbar_working_count = [int]$instance.TaskbarWorkingCount
                    taskbar_window_states = $instance.TaskbarWindowStates
                    last_refresh = if ($instance.LastRefresh) { $instance.LastRefresh.ToString('o') } else { $null }
                }
            }
            [ordered]@{
                ok = $true
                protocol_version = $identity.ProtocolVersion
                runtime_version = $runtimeVersion
                runtime_fingerprint = $runtimeFingerprint
                manager_pid = $PID
                manager_key = $identity.ManagerKey
                pipe_name = $identity.PipeName
                health_path = $healthPath
                log_path = $logPath
                started_at = $startedAt.ToString('o')
                instance_count = $instances.Count
                instances = @($instanceStatus)
                usage = [ordered]@{
                    revision = $managerState.UsageRevision
                    source_path = $managerState.UsageSource
                    title = Get-CodexUsageWindowTitle
                }
                dashboard = [ordered]@{ state = $dashboard.State; root = $dashboard.Root; port = 3000 }
                event_counters = $eventCounters
                scheduled_task_count = $scheduled.Count
            }
        }

        function Handle-ManagerCommand {
            param($Request)
            switch ([string]$Request.action) {
                'status' { return Get-ManagerStatus }
                'report-taskbar-state' {
                    $key = [string]$Request.launcher_key
                    if (-not $instances.ContainsKey($key)) { return @{ ok=$false; error='instance-not-registered' } }
                    $accepted = Receive-ManagerTaskbarReport -Instance $instances[$key] -TargetId ([string]$Request.target_id) -State $Request
                    return @{ ok=$accepted; error=if ($accepted) { $null } else { 'invalid-taskbar-report' } }
                }
                'register' {
                    $key = [string]$Request.launcher_key
                    if ([string]::IsNullOrWhiteSpace($key)) { $key = 'shared' }
                    if ($key -ne $identity.ManagerKey) {
                        return [ordered]@{ ok=$false; error="manager '$($identity.ManagerKey)' cannot register launcher '$key'" }
                    }
                    if ([int]$Request.port -le 0) {
                        return [ordered]@{ ok=$false; error='launcher_key and port are required' }
                    }
                    if ($instances.ContainsKey($key)) {
                        $existing = $instances[$key]
                        if ($null -ne $Request.PSObject.Properties['agent_title']) {
                            $existing.AgentTitle = ([string]$Request.agent_title).Trim()
                        }
                        $sameProfile = [string]$existing.UserDataDirectory -ieq [string]$Request.user_data_dir
                        $samePort = [int]$existing.Port -eq [int]$Request.port
                        $existingProcessAlive = $false
                        foreach ($pidText in @($existing.SeenProcessIds.Keys)) {
                            try {
                                if (Get-Process -Id ([int]$pidText) -ErrorAction Stop) {
                                    $existingProcessAlive = $true
                                    break
                                }
                            } catch {
                            }
                        }
                        $withinStartupWindow = [DateTime]::UtcNow -lt $existing.StartupDeadline
                        $reuseExisting = $sameProfile -and (
                            $samePort -or
                            $existingProcessAlive -or
                            [bool]$existing.CdpConnected -or
                            $withinStartupWindow
                        )
                        if ($reuseExisting) {
                            # Multiple launchers can ask the already-running
                            # shared Codex process for another native window.
                            # Keep its Job Object, CDP worker, and discovered
                            # targets. Closing that Job Object while replacing
                            # the record would terminate every live Plus window.
                            Write-ManagerLog -Event 'instance-registration-reused' -Fields @{
                                launcher_key=$key
                                active_port=[int]$existing.Port
                                requested_port=[int]$Request.port
                                same_port=$samePort
                                process_alive=$existingProcessAlive
                                cdp_connected=[bool]$existing.CdpConnected
                                within_startup_window=$withinStartupWindow
                            }
                            $existing.ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(30)
                            if (-not $existing.CdpConnected) {
                                Set-ManagerTask -Key ("cdp-retry:$key") -DelayMilliseconds 0 -Kind 'cdp-retry' -Data $key
                            }
                            return Get-ManagerStatus
                        }
                        Remove-ManagerInstance -Key $key
                    }
                    $instance = [pscustomobject]@{
                        Key = $key
                        AgentTitle = ([string]$Request.agent_title).Trim()
                        Port = [int]$Request.port
                        UserDataDirectory = [string]$Request.user_data_dir
                        JobHandle = (New-CodexPlusJobObject)
                        RegisteredAt = [DateTimeOffset]::UtcNow
                        StartupDeadline = [DateTime]::UtcNow.AddSeconds(30)
                        ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(30)
                        CdpAttempt = 0
                        CdpConnected = $false
                        CdpAutoAttach = $true
                        CdpStarting = $false
                        CdpPowerShell = $null
                        CdpCancellation = $null
                        CdpAsync = $null
                        LastError = $null
                        HasSeenProcess = $false
                        HasSeenTarget = $false
                        HasSeenWindow = $false
                        VisibleWindowObservationCount = 0
                        LastVisibleWindowObservationAt = [DateTime]::MinValue
                        LastBrowserPid = 0
                        SeenProcessIds = [hashtable]::Synchronized(@{})
                        AssignedProcessIds = [hashtable]::Synchronized(@{})
                        InjectedTargetIds = [hashtable]::Synchronized(@{})
                        InjectingTargetIds = [hashtable]::Synchronized(@{})
                        InjectionFailedAt = [hashtable]::Synchronized(@{})
                        PayloadRecoveryAttemptAt = [hashtable]::Synchronized(@{})
                        PayloadVerifiedDocumentOrigin = [hashtable]::Synchronized(@{})
                        DocumentScriptInstalledTargetIds = [hashtable]::Synchronized(@{})
                        InjectionWorkers = [hashtable]::Synchronized(@{})
                        KnownWindowHandles = [hashtable]::Synchronized(@{})
                        PrimaryWindowHandles = [hashtable]::Synchronized(@{})
                        WindowProjectNames = [hashtable]::Synchronized(@{})
                        WindowTitleOrdinals = [hashtable]::Synchronized(@{})
                        WindowOrdinalCandidates = [hashtable]::Synchronized(@{})
                        TitleSettleCandidates = [hashtable]::Synchronized(@{})
                        TaskbarWindowStates = [hashtable]::Synchronized(@{})
                        KnownTargetUrls = [hashtable]::Synchronized(@{})
                        ProjectWindowOrder = @()
                        TaskbarNeedsInput = $false
                        TaskbarNeedsInputKnown = $false
                        TaskbarNeedsInputCount = 0
                            TaskbarUnreadCount = 0
                            TaskbarUnreadKnown = $false
                        TaskbarWorking = $false
                        TaskbarWorkingKnown = $false
                        TaskbarWorkingCount = 0
                        TaskbarTargetStates = @{}
                        TaskbarReporters = @{}
                        PageHealthDiagnostics = [hashtable]::Synchronized(@{})
                        TaskbarNeedsInputScanPowerShell = $null
                        TaskbarNeedsInputScanAsync = $null
                        TaskbarNeedsInputScanRunning = $false
                        TaskbarNeedsInputScanPending = $false
                        TaskbarNeedsInputScanStartedAt = [DateTime]::MinValue
                        TaskbarNeedsInputScanRunId = ''
                        PageHealthScanPowerShell = $null
                        PageHealthScanAsync = $null
                        PageHealthScanRunning = $false
                        PageHealthScanPending = $false
                        PageHealthScanStartedAt = [DateTime]::MinValue
                        PageHealthScanRunId = ''
                        PageHealthScanProgress = $null
                        PageHealthScanLastTimeoutAt = [DateTime]::MinValue
                        PageHealthScanTimeoutCount = 0
                        PageHealthActiveTarget = $null
                        PageHealthTargetResults = [hashtable]::Synchronized(@{})
                        PageHealthSnagStates = [hashtable]::Synchronized(@{})
                        PageHealthIncidentCount = 0
                        PageHealthLastIncident = $null
                        PageHealthLastRecoveryAttempt = $null
                        PageHealthLastRecoveryFailure = $null
                        PageHealthLastRecovery = $null
                        PageHealthNativeNotice = ''
                        PageHealthNativeNoticePhase = ''
                        PageHealthNativeNoticeIncidentId = ''
                        PageHealthReloadCooldownUntil = [DateTime]::MinValue
                        Payload = $null
                        LastRefresh = $null
                        RefreshPowerShell = $null
                        RefreshAsync = $null
                        RefreshRunning = $false
                        RefreshPending = $false
                        UsagePublishPending = $false
                    }
                    $instances[$key] = $instance
                    Remove-ManagerTask -Key 'manager-idle'
                    Start-CdpWorker -Instance $instance
                    Set-ManagerTask -Key ("refresh:$key") -DelayMilliseconds 100 -Kind 'refresh' -Data $key
                    Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds 3000 -Kind 'page-health-scan' -Data $key
                    Set-ManagerTask -Key ("taskbar-needs-input:$key") -DelayMilliseconds 1500 -Kind 'taskbar-needs-input-scan' -Data $key
                    Set-ManagerTask -Key ("startup:$key") -DelayMilliseconds 30000 -Kind 'close-check' -Data $key
                    # Usage Dashboard disabled: Start-ManagerDashboard
                    Add-EventCount 'instance_registered'
                    Write-ManagerLog -Event 'instance-registered' -Fields @{
                        launcher_key=$key
                        port=$instance.Port
                        user_data_dir=$instance.UserDataDirectory
                    }
                    return Get-ManagerStatus
                }
                'unregister' {
                    $key = [string]$Request.launcher_key
                    if ([string]::IsNullOrWhiteSpace($key)) { $key = Get-CodexPlusSharedManagerKey }
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                        $matching = @()
                        try { $matching = @(Get-ManagerMatchingProcesses -Instance $instance) } catch { $matching = @() }
                        $seenLiveProcessIds = @(
                            foreach ($pidText in @($instance.SeenProcessIds.Keys)) {
                                try {
                                    $liveProcess = Get-Process -Id ([int]$pidText) -ErrorAction Stop
                                    if ($liveProcess -and -not $liveProcess.HasExited) { [int]$pidText }
                                } catch { }
                            }
                        )
                        $hasOpenWindow = $false
                        try { $hasOpenWindow = [bool](Test-ManagerInstanceHasOpenWindow -Instance $instance) } catch { $hasOpenWindow = $true }
                        if ($matching.Count -gt 0 -or $seenLiveProcessIds.Count -gt 0 -or $hasOpenWindow) {
                            # An unregister can come from a failed/concurrent
                            # launcher while the already-owned window is still
                            # alive.  Keep the exact instance and let the
                            # normal close-check remove it after the window
                            # really disappears; closing the record here would
                            # detach its lifecycle protection prematurely.
                            Write-ManagerLog -Event 'instance-unregister-kept-live-window' -Fields @{
                                launcher_key=$key
                                port=$instance.Port
                                matching_process_count=$matching.Count
                                seen_live_process_ids=$seenLiveProcessIds
                                live_window_preserved=$hasOpenWindow
                            }
                            Set-ManagerTask -Key ("close:$key") -DelayMilliseconds 250 -Kind 'close-check' -Data $key
                            return Get-ManagerStatus
                        }
                    }
                    Remove-ManagerInstance -Key $key -StopManagerWhenEmpty
                    return Get-ManagerStatus
                }
                default { return [ordered]@{ ok=$false; error='unknown action' } }
            }
        }

        function Register-ManagerEvents {
            $sessionsRoot = Join-Path $env:USERPROFILE '.codex\sessions'
            if (Test-Path -LiteralPath $sessionsRoot -PathType Container) {
                $watcher = [IO.FileSystemWatcher]::new($sessionsRoot, '*.jsonl')
                $watcher.IncludeSubdirectories = $true
                $watcher.NotifyFilter = [IO.NotifyFilters]'FileName, LastWrite, Size'
                $watcher.EnableRaisingEvents = $true
                [void]$eventSources.Add($watcher)
                $fileAction = {
                    $state = $Event.MessageData
                    $path = [string]$Event.SourceEventArgs.FullPath
                    [void]$state.Queue.Enqueue([pscustomobject]@{ kind='session-file'; path=$path })
                    [void]$state.Signal.Set()
                }
                foreach ($eventName in @('Changed','Created','Renamed')) {
                    [void]$eventRegistrations.Add((Register-ObjectEvent -InputObject $watcher -EventName $eventName -MessageData $shared -Action $fileAction))
                }
            }

            foreach ($eventType in @('start','stop')) {
                $traceClass = if ($eventType -eq 'start') { 'Win32_ProcessStartTrace' } else { 'Win32_ProcessStopTrace' }
                $query = "SELECT * FROM $traceClass WHERE ProcessName = 'ChatGPT.exe' OR ProcessName = 'Codex.exe' OR ProcessName = 'powershell.exe'"
                $processAction = {
                    $state = $Event.MessageData
                    $record = $Event.SourceEventArgs.NewEvent
                    $process = if ($record.TargetInstance) { $record.TargetInstance } else { $record }
                    $traceClass = if ([string]$record.__CLASS -eq '__InstanceCreationEvent') { 'Win32_ProcessStartTrace' } elseif ([string]$record.__CLASS -eq '__InstanceDeletionEvent') { 'Win32_ProcessStopTrace' } else { [string]$record.__CLASS }
                    [void]$state.Queue.Enqueue([pscustomobject]@{
                        kind='process-event'
                        trace_class=$traceClass
                        process_name=if ($process.ProcessName) { [string]$process.ProcessName } else { [string]$process.Name }
                        process_id=[int]$process.ProcessID
                    })
                    [void]$state.Signal.Set()
                }
                try {
                    $source = [Management.ManagementEventWatcher]::new([Management.WqlEventQuery]::new($query))
                    $registration = Register-ObjectEvent -InputObject $source -EventName EventArrived -MessageData $shared -Action $processAction -ErrorAction Stop
                } catch [Management.ManagementException] {
                    try { if ($source) { $source.Dispose() } } catch { }
                    Write-ManagerLog -Event 'process-trace-unavailable' -Fields @{ fallback='persistent-cdp-lifecycle' }
                    continue
                }
                [void]$eventSources.Add($source)
                [void]$eventRegistrations.Add($registration)
            }

            try {
                $powerSource = [Management.ManagementEventWatcher]::new(
                    [Management.WqlEventQuery]::new('SELECT * FROM Win32_PowerManagementEvent')
                )
                $powerAction = {
                    $state = $Event.MessageData
                    $record = $Event.SourceEventArgs.NewEvent
                    [void]$state.Queue.Enqueue([pscustomobject]@{
                        kind='power-event'
                        event_type=if ($record.EventType) { [int]$record.EventType } else { 0 }
                        event_name=if ($record.EventType) { [string]$record.EventType } else { '' }
                    })
                    [void]$state.Signal.Set()
                }
                $powerRegistration = Register-ObjectEvent -InputObject $powerSource -EventName EventArrived -MessageData $shared -Action $powerAction -ErrorAction Stop
                [void]$eventSources.Add($powerSource)
                [void]$eventRegistrations.Add($powerRegistration)
                Write-ManagerLog -Event 'power-event-hook-started' -Fields @{ source='Win32_PowerManagementEvent' }
            } catch {
                try { if ($powerSource) { $powerSource.Dispose() } } catch { }
                Write-ManagerLog -Event 'power-event-hook-error' -Fields @{ error=$_.Exception.ToString() }
            }
        }

        function Handle-ManagerEvent {
            param($Message)
            Add-EventCount ([string]$Message.kind)
            switch ([string]$Message.kind) {
                'session-file' {
                    if (-not $script:ManagerChangedPaths) { $script:ManagerChangedPaths = @{} }
                    if ($Message.path) { $script:ManagerChangedPaths[[string]$Message.path] = $true }
                    Set-ManagerTask -Key 'usage-debounce' -DelayMilliseconds $usageDebounceMilliseconds -Kind 'usage-refresh' -Data $null
                    <# Usage Dashboard disabled: do not retry starting the local server.
                    if ($dashboard.State -eq 'external-transition') {
                        Set-ManagerTask -Key 'dashboard-retry' -DelayMilliseconds 250 -Kind 'dashboard-start' -Data $null
                    }
                    #>
                }
                'power-event' {
                    $eventType = [int]$Message.event_type
                    $eventName = switch ($eventType) {
                        4 { 'suspend' }
                        7 { 'resume' }
                        18 { 'resume-automatic' }
                        default { 'power-event' }
                    }
                    Write-ManagerLog -Event 'power-event' -Fields @{
                        event_type=$eventType
                        event_name=$eventName
                        active_instance_count=$instances.Count
                    }
                    if ($eventType -eq 4) {
                        $managerState.PowerSuspended = $true
                        foreach ($instance in @($instances.Values)) {
                            if ($instance.PageHealthScanRunning) {
                                Stop-PageHealthScanWorker -Instance $instance
                                $instance.PageHealthScanPending = $false
                            }
                        }
                    } elseif ($eventType -in @(7,18)) {
                        $managerState.PowerSuspended = $false
                        $managerState.PowerResumeGraceUntil = [DateTime]::UtcNow.AddMilliseconds($pageHealthPowerResumeGraceMilliseconds)
                        foreach ($instance in @($instances.Values)) {
                            if ($instance.PageHealthScanRunning) {
                                Stop-PageHealthScanWorker -Instance $instance
                                $instance.PageHealthScanPending = $false
                            }
                            Set-ManagerTask -Key ("page-health:$($instance.Key)") -DelayMilliseconds $pageHealthPowerResumeGraceMilliseconds -Kind 'page-health-scan' -Data $instance.Key
                            $instance.ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(30)
                            if (-not $instance.CdpConnected) {
                                Set-ManagerTask -Key ("cdp-retry:$($instance.Key)") -DelayMilliseconds 100 -Kind 'cdp-retry' -Data $instance.Key
                            }
                            Set-ManagerTask -Key ("refresh:$($instance.Key)") -DelayMilliseconds 250 -Kind 'refresh' -Data $instance.Key
                        }
                    }
                }
                'process-event' {
                    $trackedInstanceKeys = @(
                        foreach ($instance in @($instances.Values)) {
                            if ($instance.SeenProcessIds.ContainsKey([string]$Message.process_id)) { $instance.Key }
                        }
                    )
                    $processState = [ordered]@{
                        exists = $false
                        main_window_handle = 0
                        main_window_title = ''
                    }
                    try {
                        $liveProcess = Get-Process -Id ([int]$Message.process_id) -ErrorAction Stop
                        $processState.exists = -not [bool]$liveProcess.HasExited
                        $processState.main_window_handle = [int64]$liveProcess.MainWindowHandle
                        $processState.main_window_title = [string]$liveProcess.MainWindowTitle
                    } catch { }
                    Write-ManagerLog -Event 'process-event' -Fields @{
                        trace_class=[string]$Message.trace_class
                        process_name=[string]$Message.process_name
                        process_id=[int]$Message.process_id
                        tracked_instance_keys=$trackedInstanceKeys
                        process_state=$processState
                    }
                    if ([string]$Message.process_name -ieq 'powershell.exe') {
                        <# Usage Dashboard disabled: do not retry starting the local server.
                        if ($dashboard.State -eq 'external-transition') {
                            Set-ManagerTask -Key 'dashboard-retry' -DelayMilliseconds 250 -Kind 'dashboard-start' -Data $null
                        }
                        #>
                        break
                    }
                    foreach ($instance in @($instances.Values)) {
                        if ($Message.trace_class -eq 'Win32_ProcessStartTrace') {
                            $instance.ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(30)
                            if (-not $instance.CdpConnected) { Set-ManagerTask -Key ("cdp-retry:$($instance.Key)") -DelayMilliseconds 100 -Kind 'cdp-retry' -Data $instance.Key }
                            Set-ManagerTask -Key ("refresh:$($instance.Key)") -DelayMilliseconds 100 -Kind 'refresh' -Data $instance.Key
                        } elseif ($Message.trace_class -eq 'Win32_ProcessStopTrace') {
                            if ($instance.SeenProcessIds.ContainsKey([string]$Message.process_id)) {
                                $instance.SeenProcessIds.Remove([string]$Message.process_id)
                                Set-ManagerTask -Key ("close:$($instance.Key)") -DelayMilliseconds 50 -Kind 'close-check' -Data $instance.Key
                            }
                        }
                    }
                }
                'cdp-connected' {
                    Write-ManagerLog -Event 'cdp-connected' -Fields @{ launcher_key=[string]$Message.launcher_key; port=[int]$Message.port }
                    $key = [string]$Message.launcher_key
                    if ($instances.ContainsKey($key)) {
                        $instances[$key].CdpConnected = $true
                        $instances[$key].CdpAutoAttach = $true
                        $instances[$key].CdpStarting = $false
                        $instances[$key].CdpAttempt = 0
                        Set-ManagerTask -Key ("refresh:$key") -DelayMilliseconds 0 -Kind 'refresh' -Data $key
                    }
                }
                'cdp-disconnected' {
                    $disconnectedKey = [string]$Message.launcher_key
                    $disconnectedInstance = if ($instances.ContainsKey($disconnectedKey)) { $instances[$disconnectedKey] } else { $null }
                    Write-ManagerLog -Event 'cdp-disconnected' -Fields @{
                        launcher_key=$disconnectedKey
                        reason=[string]$Message.reason
                        error=[string]$Message.error
                        process_snapshot=if ($disconnectedInstance) { @(Get-ManagerProcessDiagnostics -Instance $disconnectedInstance) } else { @() }
                        process_tree=if ($disconnectedInstance) { @(Get-ManagerProcessTreeDiagnostics -Instance $disconnectedInstance) } else { @() }
                        cdp_snapshot=if ($disconnectedInstance) { Get-ManagerCdpDiagnostics -Port $disconnectedInstance.Port } else { $null }
                    }
                    $key = $disconnectedKey
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                        $instance.CdpConnected = $false
                        $instance.CdpAutoAttach = $false
                        $instance.CdpStarting = $false
                        $visibleCount = @(Get-ManagerMatchingProcesses -Instance $instance | Where-Object { Test-CodexProcessHasVisibleWindow -Process $_ }).Count
                        $isAgent = ($instance.Key -like 'codex-agent-*')
                        if ($isAgent -and $instance.HasSeenTarget) {
                            $instance.ReconnectDeadline = [DateTime]::UtcNow
                            Set-ManagerTask -Key ("close:$key") -DelayMilliseconds 50 -Kind 'close-check' -Data $key
                        } elseif ($instance.HasSeenWindow -and $visibleCount -eq 0) {
                            $instance.ReconnectDeadline = [DateTime]::UtcNow
                            Set-ManagerTask -Key ("close:$key") -DelayMilliseconds 50 -Kind 'close-check' -Data $key
                        } elseif ($instance.HasSeenWindow) {
                            $instance.ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(5)
                            Set-ManagerTask -Key ("cdp-retry:$key") -DelayMilliseconds 100 -Kind 'cdp-retry' -Data $key
                        } else {
                            # During initial launch, allow retrying until startup settles so a slow launch does not lose injection
                            $instance.ReconnectDeadline = [DateTime]::UtcNow.AddSeconds(30)
                            Set-ManagerTask -Key ("cdp-retry:$key") -DelayMilliseconds 100 -Kind 'cdp-retry' -Data $key
                        }
                    }
                }
                'cdp-inspector-detached' {
                    Write-ManagerLog -Event 'cdp-inspector-detached' -Fields @{
                        launcher_key=[string]$Message.launcher_key
                        reason=[string]$Message.reason
                        error=[string]$Message.error
                    }
                }
                'native-window-event' {
                    $processId = [int]$Message.ProcessId
                    $windowHandle = [int64]$Message.WindowHandle
                    $eventType = [int]$Message.EventType
                    $objectId = [int]$Message.ObjectId
                    $childId = [int]$Message.ChildId
                    $eventName = switch ($eventType) {
                        32769 { 'EVENT_OBJECT_DESTROY' }
                        32770 { 'EVENT_OBJECT_SHOW' }
                        32771 { 'EVENT_OBJECT_HIDE' }
                        default { 'EVENT_OBJECT_UNKNOWN' }
                    }
                    foreach ($instance in @($instances.Values)) {
                        if ($instance.SeenProcessIds.ContainsKey([string]$processId)) {
                            Write-ManagerLog -Event 'native-window-event' -Fields @{
                                process_id=$processId
                                window_handle=$windowHandle
                                event_type=$eventType
                                event_name=$eventName
                                object_id=$objectId
                                child_id=$childId
                                launcher_key=$instance.Key
                            }
                            if ($eventType -eq 32770 -or $eventType -eq 32771) {
                                # A new Codex window can create its content page
                                # after the avatar target announces itself. A
                                # show/hide event is the precise trigger for a
                                # target reconciliation. Assign the native title
                                # immediately when the event is for a real,
                                # application-sized visible window; retries are
                                # cheap and do nothing for utility surfaces.
                                if ($eventType -eq 32770) {
                                    # Try in the event callback first so the
                                    # taskbar title does not wait behind the
                                    # manager's other scheduled work.
                                    Set-ManagerNativeWindowTitle `
                                        -Instance $instance `
                                        -ProcessId $processId `
                                        -WindowHandle $windowHandle | Out-Null
                                    foreach ($delay in @(50,150,300)) {
                                        Set-ManagerTask -Key ("native-title:$($instance.Key):${windowHandle}:$delay") -DelayMilliseconds $delay -Kind 'native-title' -Data ([pscustomobject]@{
                                            launcher_key=$instance.Key
                                            process_id=$processId
                                            window_handle=$windowHandle
                                        })
                                    }
                                }
                                foreach ($delay in @(100,500,1000,2000)) {
                                    Set-ManagerTask -Key ("target-reconcile:$($instance.Key):$delay") -DelayMilliseconds $delay -Kind 'target-reconcile' -Data $instance.Key
                                }
                            }
                            Set-ManagerTask -Key ("close:$($instance.Key)") -DelayMilliseconds 250 -Kind 'close-check' -Data $instance.Key
                        }
                    }
                }
                'cdp-target' {
                    $key = [string]$Message.launcher_key
                    if (-not $instances.ContainsKey($key)) { return }
                    $instance = $instances[$key]
                    $method = [string]$Message.method
                    $targetInfo = $Message.params.targetInfo
                    $targetId = if ($targetInfo) { [string]$targetInfo.targetId } else { [string]$Message.target_id }
                    $targetUrl = if ($targetInfo) { [string]$targetInfo.url } else { [string]$Message.target_url }
                    # Keep the coordinator defensive if a CDP provider emits
                    # duplicate metadata notifications despite the worker's
                    # semantic filter. Do this before logging or scheduling so
                    # a noisy browser cannot create PowerShell/file-system
                    # work in the manager process.
                    if ($method -eq 'Target.targetInfoChanged' -and
                        $targetId -and
                        $instance.KnownTargetUrls.ContainsKey($targetId) -and
                        [string]$instance.KnownTargetUrls[$targetId] -eq $targetUrl) {
                        return
                    }
                    Write-ManagerLog -Event 'cdp-target' -Fields @{
                        launcher_key=$key
                        method=$method
                        target_id=$targetId
                        target_type=[string]$Message.target_type
                        target_url=$targetUrl
                    }
                    if ($method -eq 'Target.targetDestroyed') {
                        $targetId = [string]$Message.params.targetId
                        if ($targetId) {
                            Stop-TaskbarStateReporter -Instance $instance -TargetId $targetId
                            $instance.TaskbarTargetStates.Remove($targetId)
                            Update-ManagerTaskbarReportedState -Instance $instance
                            $instance.KnownTargetUrls.Remove($targetId)
                            $instance.InjectedTargetIds.Remove($targetId)
                            $instance.InjectingTargetIds.Remove($targetId)
                            $instance.PayloadRecoveryAttemptAt.Remove($targetId)
                            $instance.PayloadVerifiedDocumentOrigin.Remove($targetId)
                            $instance.DocumentScriptInstalledTargetIds.Remove($targetId)
                            $instance.PageHealthTargetResults.Remove($targetId)
                            $instance.PageHealthSnagStates.Remove($targetId)
                            $instance.PageHealthDiagnostics.Remove($targetId)
                        }
                        return
                    }
                    if (-not $targetInfo -or [string]$targetInfo.type -ne 'page' -or [string]$targetInfo.url -notlike 'app://*') { return }
                    $instance.HasSeenTarget = $true
                    Start-CdpTargetInjection -Instance $instance -TargetId $targetId -TargetUrl $targetUrl
                    if ($targetId) { $instance.KnownTargetUrls[$targetId] = $targetUrl }
                    foreach ($delay in @(100,500,1000,2000)) {
                        Set-ManagerTask -Key ("target-reconcile:${key}:$delay") -DelayMilliseconds $delay -Kind 'target-reconcile' -Data $key
                    }
                    Set-ManagerTask -Key ("refresh:$key") -DelayMilliseconds 0 -Kind 'refresh' -Data $key
                    # Several independent settle tasks serialize into several
                    # full process/CDP refresh workers. One coalesced settle
                    # pass is enough after the immediate refresh and keeps a
                    # target announcement burst from multiplying CPU work.
                    Set-ManagerTask -Key ("settle:$key") -DelayMilliseconds 1000 -Kind 'refresh' -Data $key
                }
                'cdp-injection-complete' {
                    $key = [string]$Message.launcher_key
                    if ($instances.ContainsKey($key) -and $Message.target_id) {
                        $instance = $instances[$key]
                        $targetId = [string]$Message.target_id
                        $workerState = $instance.InjectionWorkers[$targetId]
                        # The worker publishes completion from its finally
                        # block. Never synchronously EndInvoke a pipeline that
                        # has not reported IsCompleted; doing so can freeze
                        # the coordinator exactly when a new window is ready.
                        if ($workerState -and $workerState.Async -and $workerState.Async.IsCompleted) {
                            try { if ($workerState.Worker) { $workerState.Worker.EndInvoke($workerState.Async) | Out-Null } } catch { }
                            try { if ($workerState.Worker) { $workerState.Worker.Dispose() } } catch { }
                        }
                        $instance.InjectionWorkers.Remove($targetId)
                        $instance.InjectingTargetIds.Remove($targetId)
                        if ($Message.error) {
                            $instance.LastError = [string]$Message.error
                            $instance.InjectionFailedAt[$targetId] = [DateTime]::UtcNow
                            Write-ManagerLog -Event 'cdp-injection-error' -Fields @{ launcher_key=$key; target_id=$targetId; target_url=[string]$Message.target_url; error=[string]$Message.error }
                            Set-ManagerInjectionFailureNotice -Instance $instance -Failed $true
                        } else {
                            $instance.LastError = $null
                            $instance.InjectionFailedAt.Remove($targetId)
                            $instance.InjectedTargetIds[$targetId] = $true
                            if ($instance.InjectionFailedAt.Count -eq 0) {
                                Set-ManagerInjectionFailureNotice -Instance $instance -Failed $false
                            }
                            Start-TaskbarStateReporter -Instance $instance -TargetId $targetId
                            Write-ManagerLog -Event 'cdp-injected' -Fields @{ launcher_key=$key; target_id=$targetId }
                            $lastIncidentTargetId = if ($instance.PageHealthLastIncident) { [string]$instance.PageHealthLastIncident.target_id } else { '' }
                            if ($instance.PageHealthLastIncident -and
                                (-not $lastIncidentTargetId -or $lastIncidentTargetId -eq $targetId)) {
                                $noticePhase = if ($instance.PageHealthLastRecovery) {
                                    'recovered'
                                } elseif ($instance.PageHealthLastRecoveryAttempt) {
                                    'recovery-attempt'
                                } else {
                                    'incident'
                                }
                                $noticeDetail = Get-PageHealthNoticeDetail -Instance $instance -Phase $noticePhase
                                $noticeTarget = [pscustomobject]@{
                                    id = $targetId
                                    type = 'page'
                                    url = [string]$Message.target_url
                                    webSocketDebuggerUrl = "ws://127.0.0.1:$($instance.Port)/devtools/page/$targetId"
                                }
                                Publish-CodexPageHealthNoticeToTarget -Target $noticeTarget -NoticeDetail $noticeDetail | Out-Null
                            }
                        }
                    }
                }
                'page-health-snag' {
                    $resolved = Resolve-PageHealthMessageInstance -Message $Message
                    if ($resolved) {
                        $instance = $resolved.Instance
                        $key = $resolved.Key
                        if (-not $Message.run_id -or [string]$Message.run_id -eq [string]$instance.PageHealthScanRunId) {
                            $targetId = [string]$Message.target_id
                            $snagState = if ($instance.PageHealthSnagStates.ContainsKey($targetId)) {
                                $instance.PageHealthSnagStates[$targetId]
                            } else { $null }
                            $duplicateSnag = $snagState -and [bool]$snagState.active
                            if ($duplicateSnag) {
                                $snagState.last_seen_at = [DateTimeOffset]::UtcNow.ToString('o')
                                $snagState.last_run_id = [string]$Message.run_id
                                if (-not [bool]$snagState.replacement_window_opened) {
                                    $retryAttempts = [int]$snagState.retry_attempts
                                    if ($retryAttempts -lt 3) {
                                        $retryAttempts++
                                        $snagState.retry_attempts = $retryAttempts
                                        $retryResult = Invoke-PageHealthSnagRetry -Instance $instance -TargetId $targetId
                                        Write-ManagerLog -Event 'page-health-snag-retry' -Fields @{
                                            launcher_key=$key
                                            port=[int]$Message.port
                                            incident_id=[string]$snagState.incident_id
                                            target_id=$targetId
                                            attempt=$retryAttempts
                                            result=$retryResult
                                        }
                                        Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds 10000 -Kind 'page-health-scan' -Data $key
                                    } else {
                                        $replacementResult = Open-PageHealthReplacementWindow -Instance $instance -TargetId $targetId
                                        $snagState.replacement_window_opened = $replacementResult -eq 'replacement-window-opened'
                                        $snagState.replacement_result = $replacementResult
                                        Write-ManagerLog -Event 'page-health-snag-replacement' -Fields @{
                                            launcher_key=$key
                                            port=[int]$Message.port
                                            incident_id=[string]$snagState.incident_id
                                            target_id=$targetId
                                            result=$replacementResult
                                            retry_attempts=$retryAttempts
                                        }
                                    }
                                }
                                Write-ManagerLog -Event 'page-health-snag-repeat' -Fields @{
                                    launcher_key=$key
                                    port=[int]$Message.port
                                    run_id=[string]$Message.run_id
                                    target_id=$targetId
                                    target_url=[string]$Message.target_url
                                    action=if ([bool]$snagState.replacement_window_opened) { 'replacement-already-opened' } else { 'retry-then-open-window' }
                                }
                                break
                            }

                            $knownTargets = @(
                                foreach ($knownTargetId in @($instance.KnownTargetUrls.Keys)) {
                                    [ordered]@{
                                        target_id = [string]$knownTargetId
                                        target_type = 'page'
                                        target_url = [string]$instance.KnownTargetUrls[$knownTargetId]
                                    }
                                }
                            )
                            $targetResult = $instance.PageHealthTargetResults[$targetId]
                            $targetStatus = if ($targetResult) { [string]$targetResult.status } else { 'responsive-snag' }
                            $bodyText = if ($targetResult) { [string]$targetResult.body_text } else { [string]$Message.body_text }
                            $bodyTextLength = if ($targetResult) { [int]$targetResult.body_text_length } else { [int]$Message.body_text_length }
                            $snagMatchContext = if ($targetResult) { [string]$targetResult.snag_match_context } else { [string]$Message.snag_match_context }
                            $snagMarkerFound = if ($targetResult) { [bool]$targetResult.snag_marker_found } else { [bool]$Message.snag_marker_found }
                            $retryMarkerFound = if ($targetResult) { [bool]$targetResult.retry_marker_found } else { [bool]$Message.retry_marker_found }
                            $snagMarkerVisible = if ($targetResult) { [bool]$targetResult.snag_marker_visible } else { [bool]$Message.snag_marker_visible }
                            $retryMarkerVisible = if ($targetResult) { [bool]$targetResult.retry_marker_visible } else { [bool]$Message.retry_marker_visible }
                            $snagTarget = [ordered]@{
                                target_id = $targetId
                                target_type = [string]$Message.target_type
                                target_url = [string]$Message.target_url
                                status = $targetStatus
                                body_text = $bodyText
                                body_text_length = $bodyTextLength
                                snag_marker_found = $snagMarkerFound
                                retry_marker_found = $retryMarkerFound
                                snag_marker_visible = $snagMarkerVisible
                                retry_marker_visible = $retryMarkerVisible
                                snag_match_context = $snagMatchContext
                            }
                            $incidentTargetResults = if ($targetResult) { @($targetResult) } else { @($snagTarget) }
                            $incident = Record-PageHealthIncident `
                                -Instance $instance `
                                -Reason 'snag-page' `
                                -RunId ([string]$Message.run_id) `
                                -TargetId $targetId `
                                -TargetUrl ([string]$Message.target_url) `
                                -TargetStatus $targetStatus `
                                -BodyText $bodyText `
                                -ActiveTarget $snagTarget `
                                -TargetResults $incidentTargetResults `
                                -KnownTargets $knownTargets `
                                -BodyTextLength $bodyTextLength `
                                -SnagMatchContext $snagMatchContext `
                                -SnagMarkerFound $snagMarkerFound `
                                -RetryMarkerFound $retryMarkerFound `
                                -SnagMarkerVisible $snagMarkerVisible `
                                -RetryMarkerVisible $retryMarkerVisible `
                                -PageDiagnostics @($instance.PageHealthDiagnostics[$targetId])
                            $instance.PageHealthSnagStates[$targetId] = [pscustomobject]@{
                                active = $true
                                target_id = $targetId
                                target_url = [string]$Message.target_url
                                incident_id = [string]$incident.incident_id
                                first_seen_at = [string]$incident.detected_at
                                last_seen_at = [string]$incident.detected_at
                                last_run_id = [string]$Message.run_id
                                retry_attempts = 1
                                replacement_window_opened = $false
                                replacement_result = $null
                            }
                            $retryResult = Invoke-PageHealthSnagRetry -Instance $instance -TargetId $targetId
                            Write-ManagerLog -Event 'page-health-snag-retry' -Fields @{
                                launcher_key=$key
                                port=[int]$Message.port
                                incident_id=[string]$incident.incident_id
                                target_id=$targetId
                                attempt=1
                                result=$retryResult
                            }
                            Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds 10000 -Kind 'page-health-scan' -Data $key
                        } else {
                            Write-ManagerLog -Event 'page-health-snag-stale' -Fields @{
                                launcher_key=$key
                                port=[int]$Message.port
                                run_id=[string]$Message.run_id
                                active_run_id=[string]$instance.PageHealthScanRunId
                                target_id=[string]$Message.target_id
                            }
                        }
                    } else {
                        $key = [string]$Message.launcher_key
                        Write-ManagerLog -Event 'snag-window-replacement-skipped' -Fields @{
                            launcher_key=$key
                            port=[int]$Message.port
                            target_id=[string]$Message.target_id
                            reason='instance-not-registered'
                        }
                    }
                }
                'page-health-diagnostic' {
                    $resolved = Resolve-PageHealthMessageInstance -Message $Message
                    if ($resolved -and $Message.target_id) {
                        $instance = $resolved.Instance
                        $targetId = [string]$Message.target_id
                        $reporter = $instance.TaskbarReporters[$targetId]
                        if ($reporter -and $reporter.Generation -eq [string]$Message.generation) {
                            $category = [string]$Message.category
                            if ($category -notin @('network','console','javascript')) { break }
                            $diagnostic = [pscustomobject][ordered]@{
                                captured_at = [string]$Message.captured_at
                                category = $category
                                type = [string]$Message.diagnostic_type
                                message = [string]$Message.message
                                url = [string]$Message.url
                                method = [string]$Message.method
                                resource_type = [string]$Message.resource_type
                                status_code = [int]$Message.status_code
                                error_text = [string]$Message.error_text
                                blocked_reason = [string]$Message.blocked_reason
                                canceled = [bool]$Message.canceled
                                line_number = [int]$Message.line_number
                                column_number = [int]$Message.column_number
                                source = [string]$Message.source
                                level = [string]$Message.level
                            }
                            $history = $instance.PageHealthDiagnostics[$targetId]
                            if (-not $history) {
                                $history = [Collections.ArrayList]::new()
                                $instance.PageHealthDiagnostics[$targetId] = $history
                            }
                            [void]$history.Add($diagnostic)
                            while ($history.Count -gt 20) { $history.RemoveAt(0) }
                        }
                    }
                }
                'taskbar-state-reported' {
                    $instance = $instances[[string]$Message.launcher_key]
                    if ($instance) {
                        $reporter = $instance.TaskbarReporters[[string]$Message.target_id]
                        if ($reporter -and $reporter.Generation -eq [string]$Message.generation) {
                            [void](Receive-ManagerTaskbarReport -Instance $instance -TargetId ([string]$Message.target_id) -State $Message.state)
                        }
                    }
                }
                'taskbar-reporter-error' {
                    Write-ManagerLog -Event 'taskbar-reporter-error' -Fields @{ launcher_key=$Message.launcher_key; target_id=$Message.target_id; error=$Message.error }
                }
                'taskbar-needs-input-scan-complete' {
                    $key = [string]$Message.launcher_key
                    $instance = $null
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                    } elseif ($Message.port) {
                        $messagePort = 0
                        [void][int]::TryParse([string]$Message.port, [ref]$messagePort)
                        $portMatches = @($instances.Values | Where-Object { [int]$_.Port -eq $messagePort })
                        if ($portMatches.Count -eq 1) {
                            $instance = $portMatches[0]
                            $key = [string]$instance.Key
                        }
                    }
                    if ($instance) {
                        if ($Message.run_id -and [string]$Message.run_id -ne [string]$instance.TaskbarNeedsInputScanRunId) {
                            Write-ManagerLog -Event 'taskbar-needs-input-scan-stale-complete' -Fields @{
                                launcher_key=$key
                                port=[int]$Message.port
                                run_id=[string]$Message.run_id
                                active_run_id=[string]$instance.TaskbarNeedsInputScanRunId
                            }
                            break
                        }
                        $pending = [bool]$instance.TaskbarNeedsInputScanPending
                        try {
                            if ($instance.TaskbarNeedsInputScanPowerShell -and $instance.TaskbarNeedsInputScanAsync) {
                                $instance.TaskbarNeedsInputScanPowerShell.EndInvoke($instance.TaskbarNeedsInputScanAsync) | Out-Null
                            }
                        } catch { }
                        Stop-TaskbarNeedsInputScanWorker -Instance $instance
                        Add-EventCount 'taskbar_needs_input_scan_completed'
                        if ($Message.error) {
                            Write-ManagerLog -Event 'taskbar-needs-input-scan-error' -Fields @{
                                launcher_key=$key
                                port=[int]$Message.port
                                error=[string]$Message.error
                                target_count=[int]$Message.target_count
                                responsive_target_count=[int]$Message.responsive_target_count
                            }
                        } else {
                            if (Get-Command -Name Write-ManagerLog -CommandType Function -ErrorAction SilentlyContinue) {
                                Write-ManagerLog -Event 'taskbar-scan-state' -Fields @{
                                    launcher_key=$key
                                    port=[int]$Message.port
                                    run_id=[string]$Message.run_id
                                    target_count=[int]$Message.target_count
                                    responsive_target_count=[int]$Message.responsive_target_count
                                    needs_input_count=[int]$Message.needs_input_count
                                    working_count=[int]$Message.working_count
                                    unread_count=[int]$Message.unread_count
                                    target_states=$Message.target_states
                                }
                            }
                            foreach ($targetId in @($Message.target_states.Keys)) {
                                $previousReport = $instance.TaskbarTargetStates[$targetId]
                                # An in-flight fallback must not overwrite a newer push.
                                if ($previousReport -and $previousReport.UpdatedAt -gt $Message.started_at) { continue }
                                if (-not $instance.KnownTargetUrls.ContainsKey($targetId)) { continue }
                                $targetState = $Message.target_states[$targetId]
                                $instance.TaskbarTargetStates[$targetId] = @{
                                    NeedsInputCount=[int]$targetState.needs_input_count
                                    WorkingCount=[int]$targetState.working_count
                                    UnreadCount=[int]$targetState.unread_count
                                    WorkingDiagnostics=$targetState.working_diagnostics
                                    UpdatedAt=$Message.started_at
                                }
                            }
                            Update-ManagerTaskbarReportedState -Instance $instance
                        }
                        if ($pending) {
                            Set-ManagerTask `
                                -Key ("taskbar-needs-input:$key") `
                                -DelayMilliseconds 0 `
                                -Kind 'taskbar-needs-input-scan' `
                                -Data $key
                        } else {
                            Set-ManagerTask `
                                -Key ("taskbar-needs-input:$key") `
                                -DelayMilliseconds $taskbarNeedsInputIntervalMilliseconds `
                                -Kind 'taskbar-needs-input-scan' `
                                -Data $key
                        }
                    }
                }
                'page-health-target-started' {
                    $resolved = Resolve-PageHealthMessageInstance -Message $Message
                    if ($resolved -and [string]$Message.run_id -eq [string]$resolved.Instance.PageHealthScanRunId) {
                        $resolved.Instance.PageHealthActiveTarget = [ordered]@{
                            target_id = [string]$Message.target_id
                            target_type = [string]$Message.target_type
                            target_url = [string]$Message.target_url
                            started_at = [DateTimeOffset]::UtcNow.ToString('o')
                        }
                        Write-ManagerLog -Event 'page-health-target-started' -Fields @{
                            launcher_key=$resolved.Key
                            port=[int]$Message.port
                            run_id=[string]$Message.run_id
                            target_id=[string]$Message.target_id
                            target_type=[string]$Message.target_type
                            target_url=[string]$Message.target_url
                        }
                    }
                }
                'page-health-target-result' {
                    $resolved = Resolve-PageHealthMessageInstance -Message $Message
                    if ($resolved -and [string]$Message.run_id -eq [string]$resolved.Instance.PageHealthScanRunId) {
                        $targetId = [string]$Message.target_id
                        $result = [pscustomobject][ordered]@{
                            run_id = [string]$Message.run_id
                            target_id = $targetId
                            target_type = [string]$Message.target_type
                            target_url = [string]$Message.target_url
                            document_url = [string]$Message.document_url
                            document_time_origin = [double]$Message.document_time_origin
                            document_ready_state = [string]$Message.document_ready_state
                            document_present = [bool]$Message.document_present
                            payload_version = [string]$Message.payload_version
                            page_health_listener = [bool]$Message.page_health_listener
                            snag = [bool]$Message.snag
                            body_text = [string]$Message.body_text
                            body_text_length = [int]$Message.body_text_length
                            snag_marker_found = [bool]$Message.snag_marker_found
                            retry_marker_found = [bool]$Message.retry_marker_found
                            snag_marker_visible = [bool]$Message.snag_marker_visible
                            retry_marker_visible = [bool]$Message.retry_marker_visible
                            snag_match_context = [string]$Message.snag_match_context
                            status = [string]$Message.status
                            duration_ms = [int]$Message.duration_ms
                            error = [string]$Message.error
                        }
                        $resolved.Instance.PageHealthTargetResults[$targetId] = $result
                        if ([string]$Message.target_url -eq 'app://-/index.html') {
                            $expectedPayloadVersion = Get-CodexPlusPayloadBundleVersion
                            $documentOrigin = [string]$Message.document_time_origin
                            if ([string]$Message.status -eq 'responsive' -and [string]$Message.payload_version -eq $expectedPayloadVersion) {
                                if ($documentOrigin -and [double]$documentOrigin -gt 0) {
                                    $resolved.Instance.PayloadVerifiedDocumentOrigin[$targetId] = $documentOrigin
                                    $resolved.Instance.PayloadRecoveryAttemptAt[$targetId] = $documentOrigin
                                }
                            } elseif ([string]$Message.status -eq 'responsive') {
                                $lastRecoveryOrigin = if ($resolved.Instance.PayloadRecoveryAttemptAt.ContainsKey($targetId)) {
                                    [string]$resolved.Instance.PayloadRecoveryAttemptAt[$targetId]
                                } else { '' }
                                $verifiedOrigin = if ($resolved.Instance.PayloadVerifiedDocumentOrigin.ContainsKey($targetId)) {
                                    [string]$resolved.Instance.PayloadVerifiedDocumentOrigin[$targetId]
                                } else { '' }
                                if ($documentOrigin -and [double]$documentOrigin -gt 0 -and
                                    $documentOrigin -ne $verifiedOrigin -and $documentOrigin -ne $lastRecoveryOrigin) {
                                    $resolved.Instance.PayloadRecoveryAttemptAt[$targetId] = $documentOrigin
                                    $resolved.Instance.InjectedTargetIds.Remove($targetId)
                                    $resolved.Instance.InjectionFailedAt.Remove($targetId)
                                    Write-ManagerLog -Event 'renderer-payload-missing' -Fields @{
                                        launcher_key=$resolved.Key
                                        port=[int]$Message.port
                                        target_id=$targetId
                                        target_url=[string]$Message.target_url
                                        expected_payload_version=$expectedPayloadVersion
                                        actual_payload_version=[string]$Message.payload_version
                                        document_time_origin=[double]$Message.document_time_origin
                                    }
                                    Start-CdpTargetInjection -Instance $resolved.Instance -TargetId $targetId -TargetUrl ([string]$Message.target_url)
                                }
                            }
                        }
                        if ([string]$Message.status -ne 'responsive-snag' -and $resolved.Instance.PageHealthSnagStates.ContainsKey($targetId)) {
                            $previousSnag = $resolved.Instance.PageHealthSnagStates[$targetId]
                            $resolved.Instance.PageHealthSnagStates.Remove($targetId)
                            Write-ManagerLog -Event 'page-health-snag-cleared' -Fields @{
                                launcher_key=$resolved.Key
                                port=[int]$Message.port
                                run_id=[string]$Message.run_id
                                target_id=$targetId
                                previous_incident_id=[string]$previousSnag.incident_id
                                status=[string]$Message.status
                            }
                        }
                        if ($resolved.Instance.PageHealthActiveTarget -and [string]$resolved.Instance.PageHealthActiveTarget.target_id -eq $targetId) {
                            $resolved.Instance.PageHealthActiveTarget = $null
                        }
                        Write-ManagerLog -Event 'page-health-target-result' -Fields @{
                            launcher_key=$resolved.Key
                            port=[int]$Message.port
                            run_id=[string]$Message.run_id
                            target_id=$targetId
                            target_type=[string]$Message.target_type
                            target_url=[string]$Message.target_url
                            status=[string]$Message.status
                            duration_ms=[int]$Message.duration_ms
                            error=[string]$Message.error
                        }
                    }
                }
                'page-health-scan-complete' {
                    $key = [string]$Message.launcher_key
                    $instance = $null
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                    } elseif ($Message.port) {
                        $messagePort = 0
                        [void][int]::TryParse([string]$Message.port, [ref]$messagePort)
                        $portMatches = @($instances.Values | Where-Object { [int]$_.Port -eq $messagePort })
                        if ($portMatches.Count -eq 1) {
                            $instance = $portMatches[0]
                            $key = [string]$instance.Key
                        }
                    }
                    if ($instance) {
                        if ($Message.run_id -and [string]$Message.run_id -ne [string]$instance.PageHealthScanRunId) {
                            Write-ManagerLog -Event 'page-health-scan-stale-complete' -Fields @{
                                launcher_key=$key
                                port=[int]$Message.port
                                run_id=[string]$Message.run_id
                                active_run_id=[string]$instance.PageHealthScanRunId
                            }
                            break
                        }
                        $pending = [bool]$instance.PageHealthScanPending
                        try {
                            if ($instance.PageHealthScanPowerShell -and $instance.PageHealthScanAsync) {
                                $instance.PageHealthScanPowerShell.EndInvoke($instance.PageHealthScanAsync) | Out-Null
                            }
                        } catch { }
                        $reloadRecoveryFailure = $false
                        if (-not $Message.error -and
                            $instance.PageHealthLastRecoveryAttempt -and
                            [string]$instance.PageHealthLastRecoveryAttempt.action -eq 'reload' -and
                            [string]$instance.PageHealthLastRecoveryAttempt.result -eq 'reload-acknowledged' -and
                            $instance.PageHealthLastIncident -and
                            [string]$instance.PageHealthLastRecoveryAttempt.incident_id -eq [string]$instance.PageHealthLastIncident.incident_id) {
                            $reloadTargetId = [string]$instance.PageHealthLastRecoveryAttempt.target_id
                            $reloadTargetResult = $instance.PageHealthTargetResults[$reloadTargetId]
                            if (-not $reloadTargetResult) {
                                Record-PageHealthRecoveryFailed `
                                    -Instance $instance `
                                    -IncidentId ([string]$instance.PageHealthLastIncident.incident_id) `
                                    -TargetId $reloadTargetId `
                                    -Result 'target-missing-after-reload' | Out-Null
                                $reloadRecoveryFailure = $true
                            } elseif ([string]$reloadTargetResult.status -ne 'responsive') {
                                Record-PageHealthRecoveryFailed `
                                    -Instance $instance `
                                    -IncidentId ([string]$instance.PageHealthLastIncident.incident_id) `
                                    -TargetId $reloadTargetId `
                                    -Result ([string]$reloadTargetResult.status) `
                                    -ErrorMessage ([string]$reloadTargetResult.error) `
                                    -TargetResult $reloadTargetResult | Out-Null
                                $reloadRecoveryFailure = $true
                            }
                        }
                        if (-not $Message.error -and -not $reloadRecoveryFailure) {
                            Record-PageHealthRecoveryObserved -Instance $instance -ScanRunId ([string]$Message.run_id) | Out-Null
                        }
                        Stop-PageHealthScanWorker -Instance $instance
                        Add-EventCount 'page_health_scan_completed'
                        if ($Message.error) {
                            Write-ManagerLog -Event 'page-health-scan-error' -Fields @{ launcher_key=$key; error=[string]$Message.error }
                        }
                        $snagRetryPending = @(
                            $instance.PageHealthSnagStates.Values |
                                Where-Object { [bool]$_.active -and -not [bool]$_.replacement_window_opened }
                        ).Count -gt 0
                        if ($pending) {
                            Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds 0 -Kind 'page-health-scan' -Data $key
                        } elseif ($snagRetryPending) {
                            # The regular interval is one minute, which leaves
                            # a responsive snag page sitting idle after a
                            # failed retry click. Recheck quickly while this
                            # target is still in its bounded retry sequence.
                            Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds $pageHealthSnagRetryIntervalMilliseconds -Kind 'page-health-scan' -Data $key
                        } else {
                            Set-ManagerTask -Key ("page-health:$key") -DelayMilliseconds $pageHealthIntervalMilliseconds -Kind 'page-health-scan' -Data $key
                        }
                    }
                }
                'refresh-complete' {
                    $key = [string]$Message.launcher_key
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                        $pending = [bool]$instance.RefreshPending
                        try { if ($instance.RefreshPowerShell -and $instance.RefreshAsync) { $instance.RefreshPowerShell.EndInvoke($instance.RefreshAsync) | Out-Null } } catch { }
                        Stop-RefreshWorker -Instance $instance
                        Add-EventCount 'instance_refresh'
                        if ($Message.error) {
                            Write-ManagerLog -Event 'refresh-error' -Fields @{ launcher_key=$key; error=[string]$Message.error }
                        }
                        Write-ManagerHealth -State 'running'
                        if ($pending) { Set-ManagerTask -Key ("refresh:$key") -DelayMilliseconds 0 -Kind 'refresh' -Data $key }
                        else {
                            # A refresh can leave a newly-created native window
                            # in the short-lived ordinal-candidate state while
                            # its renderer adopts the project title. Give each
                            # candidate one follow-up pass only. Re-queueing the
                            # same candidate after every refresh creates a hot
                            # title-settle loop when a window remains minimized
                            # or its native handle is temporarily unstable.
                            if (-not $instance.TitleSettleCandidates) {
                                $instance.TitleSettleCandidates = [hashtable]::Synchronized(@{})
                            }
                            foreach ($settledKey in @($instance.TitleSettleCandidates.Keys)) {
                                if (-not $instance.WindowOrdinalCandidates.ContainsKey([string]$settledKey)) {
                                    $instance.TitleSettleCandidates.Remove([string]$settledKey)
                                }
                            }
                            $newCandidateKeys = @(
                                foreach ($candidateKey in @($instance.WindowOrdinalCandidates.Keys)) {
                                    $candidateText = [string]$candidateKey
                                    if (-not $instance.TitleSettleCandidates.ContainsKey($candidateText)) {
                                        $instance.TitleSettleCandidates[$candidateText] = $true
                                        $candidateText
                                    }
                                }
                            )
                            if ($newCandidateKeys.Count -gt 0) {
                                Set-ManagerTask -Key ("title-settle:$key") -DelayMilliseconds 750 -Kind 'refresh' -Data $key
                            }
                        }
                    }
                }
            }
        }

        function Invoke-ManagerTask {
            param($Task)
            switch ($Task.Kind) {
                'usage-refresh' {
                    $paths = if ($script:ManagerChangedPaths) { @($script:ManagerChangedPaths.Keys) } else { @() }
                    $script:ManagerChangedPaths = @{}
                    Refresh-GlobalUsage -Paths $paths
                }
                'usage-fallback' {
                    Refresh-GlobalUsage -Paths @()
                    Set-ManagerTask -Key 'usage-fallback' -DelayMilliseconds $usageFallbackIntervalMilliseconds -Kind 'usage-fallback' -Data $null
                }
                'usage-boundary' {
                    foreach ($instance in @($instances.Values)) { Refresh-ManagerInstance -Instance $instance -PublishUsage }
                    Schedule-UsageBoundary
                }
                'refresh' { if ($instances.ContainsKey([string]$Task.Data)) { Refresh-ManagerInstance -Instance $instances[[string]$Task.Data] } }
                'page-health-scan' { if ($instances.ContainsKey([string]$Task.Data)) { Start-PageHealthScan -Instance $instances[[string]$Task.Data] } }
                'taskbar-needs-input-scan' { if ($instances.ContainsKey([string]$Task.Data)) { Start-TaskbarNeedsInputScan -Instance $instances[[string]$Task.Data] } }
                'page-health-watchdog' { if ($instances.ContainsKey([string]$Task.Data)) { Invoke-PageHealthScanWatchdog -Instance $instances[[string]$Task.Data] } }
                'close-check' { if ($instances.ContainsKey([string]$Task.Data)) { Test-ManagerInstanceClosed -Instance $instances[[string]$Task.Data] } }
                'manager-heartbeat' { Write-ManagerHeartbeat }
                'cdp-retry' {
                    $key = [string]$Task.Data
                    if (-not $instances.ContainsKey($key)) { break }
                    $instance = $instances[$key]
                    if ($instance.CdpConnected) { break }
                    if ($instance.CdpStarting -and $instance.CdpAsync -and -not $instance.CdpAsync.IsCompleted) {
                        Set-ManagerTask -Key ("cdp-retry:$key") -DelayMilliseconds 250 -Kind 'cdp-retry' -Data $key
                        break
                    }
                    if ([DateTime]::UtcNow -gt $instance.ReconnectDeadline) {
                        Set-ManagerTask -Key ("close:$key") -DelayMilliseconds 0 -Kind 'close-check' -Data $key
                        break
                    }
                    Start-CdpWorker -Instance $instance
                    $delays = @(100,250,500,1000,2000,5000)
                    $delayIndex = [Math]::Min([Math]::Max(0, $instance.CdpAttempt - 1), $delays.Count - 1)
                    Set-ManagerTask -Key ("cdp-retry:$key") -DelayMilliseconds $delays[$delayIndex] -Kind 'cdp-retry' -Data $key
                }
                'session-alert' { Publish-PrematureAlert -Path ([string]$Task.Data) }
                'usage-limit-continue' { Invoke-CodexUsageLimitContinuation -Data $Task.Data }
                'session-scan' { Refresh-PrematureSessionWatchdog }
                'windows-diagnostics' {
                    $recentWindowsDiagnostics = @(Get-ManagerWindowsDiagnosticsSnapshot -Minutes ([int]$Task.Data))
                    $crashpadByInstance = @(
                        foreach ($instance in @($instances.Values)) {
                            [ordered]@{
                                launcher_key = $instance.Key
                                user_data_dir = $instance.UserDataDirectory
                                reports = @(Get-ManagerCrashpadReportsSnapshot -UserDataDirectory $instance.UserDataDirectory)
                            }
                        }
                    )
                    Write-ManagerLog -Event 'windows-diagnostics-snapshot' -Fields @{
                        lookback_minutes=[int]$Task.Data
                        windows_errors=$recentWindowsDiagnostics
                        crashpad=$crashpadByInstance
                    }
                }
                'target-reconcile' {
                    $key = [string]$Task.Data
                    if ($instances.ContainsKey($key)) { Reconcile-CdpTargets -Instance $instances[$key] }
                }
                'page-health-recovery-check' {
                    $data = $Task.Data
                    $key = [string]$data.launcher_key
                    if ($instances.ContainsKey($key)) {
                        $instance = $instances[$key]
                        if ($instance.PageHealthLastIncident -and
                            [string]$instance.PageHealthLastIncident.incident_id -eq [string]$data.incident_id -and
                            $instance.PageHealthLastRecoveryAttempt -and
                            [string]$instance.PageHealthLastRecoveryAttempt.result -eq 'reload-acknowledged' -and
                            -not $instance.PageHealthLastRecoveryFailure -and
                            -not $instance.PageHealthLastRecovery) {
                            Start-PageHealthScan -Instance $instance
                        }
                    }
                }
                'page-health-native-notice-clear' {
                    $data = $Task.Data
                    $key = [string]$data.launcher_key
                    if ($instances.ContainsKey($key)) {
                        Clear-ManagerNativePageHealthNotice -Instance $instances[$key] -IncidentId ([string]$data.incident_id)
                    }
                }
                'native-title' {
                    $data = $Task.Data
                    $key = [string]$data.launcher_key
                    if ($instances.ContainsKey($key)) {
                        Set-ManagerNativeWindowTitle `
                            -Instance $instances[$key] `
                            -ProcessId ([int]$data.process_id) `
                            -WindowHandle ([int64]$data.window_handle) | Out-Null
                    }
                }
                <# Usage Dashboard disabled: dashboard tasks are not dispatched.
                'dashboard-start' { Start-ManagerDashboard }
                'dashboard-check' {
                    if ($dashboard.PowerShell -and -not $dashboard.Async.IsCompleted -and -not (Test-TcpPortAvailable -Port 3000)) {
                        $dashboard.State = 'owned'
                    } elseif (-not (Test-TcpPortAvailable -Port 3000)) {
                        $dashboard.State = 'external-transition'
                    } else {
                        $dashboard.State = 'stopped'
                    }
                }
                #>
                'manager-idle' {
                    if ($instances.Count -eq 0) {
                        $managerStopReason = 'idle-no-instances'
                        $managerState.Stopping = $true
                    }
                }
            }
        }

                Write-ManagerLog -Event 'manager-start' -Fields @{
                    manager_key=$identity.ManagerKey
                    pipe_name=$identity.PipeName
                    process_id=$PID
                    parent_process_id=$managerParentProcessId
                    manager_generation=$managerGeneration
                    command_line=$managerCommandLine
                    runtime_root=$runtimeRoot
                    runtime_version=$runtimeVersion
                    runtime_fingerprint=$runtimeFingerprint
                    startup_reason=$startupReason
                    previous_manager_pid=$previousManagerPid
                    previous_manager_alive=$previousManagerAlive
                    previous_health_state=if ($previousHealth) { [string]$previousHealth.state } else { '' }
                    previous_health_timestamp=if ($previousHealth) { [string]$previousHealth.timestamp } else { '' }
                    previous_heartbeat_age_seconds=$previousHeartbeatAgeSeconds
                    previous_health_error=$previousHealthError
                    log_rotation_status=$logRotation.status
                    previous_log_path=$logRotation.previous_log_path
                    log_rotation_error=$logRotation.error
                }
                Write-ManagerHealth -State 'running'
                Register-ManagerEvents
                $managerStage = 'events-registered'
        try {
            $nativeWindowWatcher = Start-CodexNativeWindowEventWatcher -Queue $shared.Queue -Signal $shared.Signal
            $shared.Watcher = $nativeWindowWatcher
            [void]$eventSources.Add($nativeWindowWatcher)
            Write-ManagerLog -Event 'native-window-hook-started' -Fields @{ hook_events='EVENT_OBJECT_DESTROY,EVENT_OBJECT_SHOW,EVENT_OBJECT_HIDE' }
        } catch {
            Write-ManagerLog -Event 'native-window-hook-error' -Fields @{ error=$_.Exception.ToString() }
        }
        # Usage Dashboard disabled: Start-ManagerDashboard
        Set-ManagerTask -Key 'usage-startup' -DelayMilliseconds 500 -Kind 'usage-refresh' -Data $null
        Set-ManagerTask -Key 'usage-fallback' -DelayMilliseconds $usageFallbackIntervalMilliseconds -Kind 'usage-fallback' -Data $null
        Set-ManagerTask -Key 'windows-diagnostics-startup' -DelayMilliseconds 1000 -Kind 'windows-diagnostics' -Data 30
        # Session diagnostics are intentionally deferred until after startup.
        # The scan reads recent JSONL history and can be expensive enough to
        # delay the manager pipe, which would prevent renderer registration and
        # Codex Plus injection during launch.
        Set-ManagerTask -Key 'manager-idle' -DelayMilliseconds 10000 -Kind 'manager-idle' -Data $null
        Set-ManagerTask -Key 'manager-heartbeat' -DelayMilliseconds 10000 -Kind 'manager-heartbeat' -Data $null

        $pipe = New-CodexPlusManagerPipeServer -Identity $identity
        $pipeWait = $pipe.BeginWaitForConnection($null, $null)
        Write-ManagerLog -Event 'manager-pipe-ready'
        $managerStage = 'running'
        while (-not $managerState.Stopping) {
            $now = [DateTime]::UtcNow
            $dueTasks = @($scheduled.Values | Where-Object { $_.Due -le $now } | Sort-Object Due)
            foreach ($task in $dueTasks) {
                if ($scheduled.ContainsKey($task.Key) -and $scheduled[$task.Key] -eq $task) { $scheduled.Remove($task.Key) }
                try {
                    Invoke-ManagerTask -Task $task
                } catch {
                    Write-ManagerLog -Event 'scheduled-task-error' -Fields @{ kind=$task.Kind; error=$_.Exception.Message }
                }
            }
            if ($managerState.Stopping) { break }

            $message = $null
            $processedEventCount = 0
            while ($processedEventCount -lt 256 -and $shared.Queue.TryDequeue([ref]$message)) {
                $processedEventCount++
                try {
                    Handle-ManagerEvent -Message $message
                } catch {
                    Write-ManagerLog -Event 'event-handler-error' -Fields @{ kind=$message.kind; error=$_.Exception.Message }
                }
            }
            if ($processedEventCount -ge 256 -and $shared.Queue.Count -gt 0) {
                [void]$shared.Signal.Set()
            }

            $next = @($scheduled.Values | Sort-Object Due | Select-Object -First 1)
            $timeout = if ($next.Count -eq 0) { -1 } else { [Math]::Max(0, [int][Math]::Min([int]::MaxValue, ($next[0].Due - [DateTime]::UtcNow).TotalMilliseconds)) }
            # The native window hook can produce a continuous stream of
            # desktop-wide events. Prefer a waiting manager command whenever
            # both handles are signaled so registration/status cannot starve
            # behind the event queue and block renderer injection.
            $waitResult = [Threading.WaitHandle]::WaitAny(@($pipeWait.AsyncWaitHandle, $shared.Signal), $timeout)
            if ($waitResult -eq 0) {
                try {
                    $pipe.EndWaitForConnection($pipeWait)
                    $reader = [IO.StreamReader]::new($pipe)
                    $writer = [IO.StreamWriter]::new($pipe)
                    $writer.AutoFlush = $true
                    try {
                        $requestLine = $reader.ReadLine()
                        $request = $requestLine | ConvertFrom-Json
                        $response = Handle-ManagerCommand -Request $request
                    } catch {
                        $response = [ordered]@{ ok=$false; error=$_.Exception.Message }
                    }
                    $writer.WriteLine(($response | ConvertTo-Json -Depth 10 -Compress))
                } catch {
                    Write-ManagerLog -Event 'pipe-request-error' -Fields @{ error=$_.Exception.Message }
                } finally {
                    try { $pipe.Dispose() } catch { }
                }
                $pipe = New-CodexPlusManagerPipeServer -Identity $identity
                $pipeWait = $pipe.BeginWaitForConnection($null, $null)
            }
        }
    } catch {
        $managerStopReason = 'fatal-exception'
        try { Write-ManagerHealth -State 'fatal' -Failure $_.Exception.ToString() } catch { }
        try {
            $fatalEntry = [ordered]@{
                timestamp = [DateTimeOffset]::UtcNow.ToString('o')
                event = 'manager-fatal'
                manager_pid = $PID
                manager_key = $identity.ManagerKey
                manager_generation = $managerGeneration
                manager_stage = $managerStage
                startup_reason = $startupReason
                last_event = if ($managerState) { $managerState.LastEvent } else { '' }
                last_event_at = if ($managerState) { $managerState.LastEventAt.ToString('o') } else { '' }
                stop_reason = $managerStopReason
                error = $_.Exception.ToString()
                active_instance_count = if ($instances) { $instances.Count } else { 0 }
                scheduled_task_count = if ($scheduled) { $scheduled.Count } else { 0 }
                event_counters = $eventCounters
            }
            Add-Content -LiteralPath $logPath -Encoding UTF8 -Value ($fatalEntry | ConvertTo-Json -Depth 12 -Compress)
        } catch { }
        throw
    } finally {
        try { if ($pipe) { $pipe.Dispose() } } catch { }
        try {
            foreach ($instance in @($instances.Values)) {
                Stop-RefreshWorker -Instance $instance
                Stop-TaskbarNeedsInputScanWorker -Instance $instance
                foreach ($targetId in @($instance.TaskbarReporters.Keys)) { Stop-TaskbarStateReporter -Instance $instance -TargetId $targetId }
                Stop-CdpWorker -Instance $instance
            }
        } catch { }
        try {
            foreach ($registration in @($eventRegistrations)) {
                Unregister-Event -SourceIdentifier $registration.Name -ErrorAction SilentlyContinue
                Remove-Job -Id $registration.Id -Force -ErrorAction SilentlyContinue
            }
        } catch { }
        try {
            foreach ($source in @($eventSources)) {
                if ($source -is [CodexPlusWindowEventWatcher]) {
                    try { $source.Dispose() } catch { }
                    continue
                }
                try { $source.Stop() } catch { }
                try { $source.EnableRaisingEvents = $false } catch { }
                try { $source.Dispose() } catch { }
            }
        } catch { }
        try {
            if ($dashboard -and $dashboard.PowerShell) {
                try {
                    $client = [System.Net.Sockets.TcpClient]::new()
                    $asyncConnect = $client.BeginConnect('127.0.0.1', 3000, $null, $null)
                    if ($asyncConnect.AsyncWaitHandle.WaitOne(100)) {
                        $client.EndConnect($asyncConnect)
                        $stream = $client.GetStream()
                        $writer = [System.IO.StreamWriter]::new($stream)
                        $writer.WriteLine("GET /__codex_shutdown HTTP/1.1`r`nHost: 127.0.0.1:3000`r`nConnection: close`r`n`r`n")
                        $writer.Flush()
                    }
                    $client.Close()
                } catch { }
                $dashboard.PowerShell.Stop()
                $dashboard.PowerShell.Dispose()
            }
        } catch { }
        try { if ($shared -and $shared.Signal) { $shared.Signal.Dispose() } } catch { }
        try { if ($ownsMutex) { $mutex.ReleaseMutex() } } catch { }
        try { $mutex.Dispose() } catch { }
        try {
            if ($managerStopReason -eq 'unknown') { $managerStopReason = if ($managerState -and $managerState.Stopping) { 'loop-exit' } else { 'finally' } }
            Write-ManagerLog -Event 'manager-stop' -Fields @{
                stopping_flag = if ($managerState) { [bool]$managerState.Stopping } else { $null }
                manager_generation = $managerGeneration
                stop_reason = $managerStopReason
                last_event = if ($managerState) { $managerState.LastEvent } else { '' }
                last_event_at = if ($managerState) { $managerState.LastEventAt.ToString('o') } else { '' }
                active_instance_count = if ($instances) { $instances.Count } else { 0 }
                scheduled_task_count = if ($scheduled) { $scheduled.Count } else { 0 }
                event_counters = $eventCounters
            }
            Write-ManagerHealth -State 'stopping'
        } catch { }
    }
}
