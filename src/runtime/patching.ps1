function Install-CodexPlusPatch {
    param(
        [string]$ReplyLanguage = 'Hebrew',
        [switch]$DeveloperDiagnostics,
        [switch]$NoUpdate
    )

    $installInfo = Get-CodexInstallInfo
    if (-not $installInfo.PackageFound -or -not $installInfo.AppExe -or -not (Test-Path -LiteralPath $installInfo.AppExe)) {
        throw 'Codex Desktop was not found.'
    }

    $sourceRoot = if ($PSScriptRoot) { Split-Path -Parent (Split-Path -Parent $PSScriptRoot) } else { Split-Path -Parent (Get-CodexPlusPatchScriptPath) }
    $runtimeRoot = Install-CodexPlusRuntimeFiles -SourceRoot $sourceRoot
    $runtimePatchScript = Join-Path $runtimeRoot 'patch.ps1'

    $existingState = Read-CodexPlusState
    $replyLanguageEnabled = Resolve-CodexPlusAgentLanguageEnabled -Requested $ReplyLanguage -State $existingState
    Set-CodexPlusAgentLanguageConfig -Enabled $replyLanguageEnabled | Out-Null
    $preferredPort = if ($existingState -and $existingState.Port) { [int]$existingState.Port } else { 0 }
    $port = Get-CodexPlusLaunchPort -PreferredPort $preferredPort
    Install-CodexPlusLauncherScript -PatchScriptPath $runtimePatchScript | Out-Null
    Remove-CodexPlusOwnedShortcut -ShortcutPath (Get-CodexPlusShortcutPath) | Out-Null

    $ownedArtifacts = @()
    $shortcutInventory = @(Get-CodexShortcutInventory)
    $seedableShortcuts = @($shortcutInventory | Where-Object {
        Test-CodexShortcutSeedable -Shortcut $_
    })
    $skippedCodexShortcuts = @($shortcutInventory | Where-Object {
        (Test-CodexShortcutCandidate -Shortcut $_) -and -not (Test-CodexShortcutSeedable -Shortcut $_)
    })
    $createdOrRefreshedCount = 0
    foreach ($shortcut in $seedableShortcuts) {
        try {
            $shortcutSpec = New-CodexLauncherShortcutSpec -ShortcutPath $shortcut.Path -InstallInfo $installInfo
            if (Install-CodexParallelRtlShortcutIfPossible -SourceShortcut $shortcut -Spec $shortcutSpec) {
                $ownedArtifacts += Get-CodexSiblingRtlShortcutPath -ShortcutPath $shortcut.Path
                $createdOrRefreshedCount++
            } else {
                $skippedCodexShortcuts += $shortcut
            }
        } catch {
            $skippedCodexShortcuts += $shortcut
            Write-Warn "Codex Plus shortcut creation skipped for $($shortcut.Path): $($_.Exception.Message)"
        }
    }

    try {
        $startMenuShortcutSpec = New-CodexLauncherShortcutSpec -ShortcutPath (Get-CodexPlusShortcutPath) -InstallInfo $installInfo
        if (Install-CodexStartMenuRtlShortcut -Spec $startMenuShortcutSpec) {
            $ownedArtifacts += Get-CodexPlusShortcutPath
            $createdOrRefreshedCount++
        }
    } catch {
        Write-Warn "Codex Plus Start Menu shortcut creation skipped for $(Get-CodexPlusShortcutPath): $($_.Exception.Message)"
    }

    try {
        $desktopShortcutPath = Join-Path $env:USERPROFILE 'Desktop\Codex Plus.lnk'
        if (-not (Test-Path -LiteralPath $desktopShortcutPath) -or (Test-CodexPlusOwnedShortcut -ShortcutPath $desktopShortcutPath)) {
            $desktopSpec = New-CodexLauncherShortcutSpec -ShortcutPath $desktopShortcutPath -InstallInfo $installInfo
            New-CodexLauncherShortcut -ShortcutPath $desktopShortcutPath -Spec $desktopSpec
            $ownedArtifacts += $desktopShortcutPath
            $createdOrRefreshedCount++
        }
    } catch {
        Write-Warn "Codex Plus Desktop shortcut creation skipped for $env:USERPROFILE\Desktop\Codex Plus.lnk: $($_.Exception.Message)"
    }

    $state = New-CodexPlusState `
        -InstallInfo $installInfo `
        -Port $port `
        -ReplyLanguageEnabled $replyLanguageEnabled `
        -DeveloperDiagnostics:$DeveloperDiagnostics `
        -NoUpdate:$NoUpdate `
        -ShortcutBackups @() `
        -OwnedArtifacts $ownedArtifacts
    Save-CodexPlusState -State $state

    Write-Host "Codex Plus launcher installed." -ForegroundColor Green
    Write-Host "Created or refreshed $createdOrRefreshedCount Codex Plus shortcut(s)." -ForegroundColor Green
    Write-Host "Skipped $($skippedCodexShortcuts.Count) candidate location(s)." -ForegroundColor Green
    Write-Host ("Reply language: " + $(if ($replyLanguageEnabled) { 'Hebrew' } else { 'Off' })) -ForegroundColor Green
    Write-Host "Launch Codex using a Codex Plus shortcut." -ForegroundColor Green
}

function Restore-CodexPlusPatch {
    $state = Read-CodexPlusState
    $patchedRunningProcess = $null
    $restoreAppExe = $null
    if ($state -and $state.Port) {
        $patchedRunningProcess = @(
            Get-CodexDesktopProcesses | Where-Object {
                Test-CodexProcessHasRtlDebugPort -Process $_ -Port ([int]$state.Port)
            }
        ) | Select-Object -First 1
    }
    if ($patchedRunningProcess) {
        if ($state -and $state.AppExe -and (Test-Path -LiteralPath $state.AppExe)) {
            $restoreAppExe = $state.AppExe
        } else {
            $installInfo = Get-CodexInstallInfo
            if ($installInfo.PackageFound -and $installInfo.AppExe -and (Test-Path -LiteralPath $installInfo.AppExe)) {
                $restoreAppExe = $installInfo.AppExe
            }
        }
        Stop-CodexDesktopProcesses
    }

    $restored = @()
    if ($state -and $state.ShortcutBackups) {
        $restored = @(Restore-CodexShortcutBackups -Backups @($state.ShortcutBackups))
    }

    $ownedArtifacts = if ($state -and $state.OwnedArtifacts) { @($state.OwnedArtifacts) } else { @() }
    if ($ownedArtifacts.Count -eq 0) {
        $ownedArtifacts = @((Get-CodexPlusShortcutPath))
    }
    $removedOwnedShortcutCount = 0
    foreach ($ownedArtifact in $ownedArtifacts) {
        $existedBeforeRemoval = Test-Path -LiteralPath $ownedArtifact
        Remove-CodexPlusOwnedShortcut -ShortcutPath $ownedArtifact | Out-Null
        if ($existedBeforeRemoval -and (-not (Test-Path -LiteralPath $ownedArtifact))) {
            $removedOwnedShortcutCount += 1
        }
    }

    $launcherScriptPath = if ($state -and $state.LauncherScriptPath) { $state.LauncherScriptPath } else { Get-CodexPlusLauncherScriptPath }
    if ($launcherScriptPath -and (Test-Path -LiteralPath $launcherScriptPath)) {
        Remove-Item -LiteralPath $launcherScriptPath -Force
    }

    $statePath = Get-CodexPlusStatePath
    if (Test-Path -LiteralPath $statePath) {
        Remove-Item -LiteralPath $statePath -Force
    }

    if ($patchedRunningProcess -and $restoreAppExe) {
        Start-CodexNormally -AppExe $restoreAppExe
        Write-Host "Codex Plus runtime removed." -ForegroundColor Yellow
        Write-Host "Restored $($restored.Count) shortcut backup(s)." -ForegroundColor Yellow
        Write-Host "Removed $removedOwnedShortcutCount owned Codex Plus shortcut(s)." -ForegroundColor Yellow
        Write-Host "Restarted Codex in normal mode." -ForegroundColor Yellow
    } else {
        Write-Host "Codex Plus runtime removed." -ForegroundColor Yellow
        Write-Host "Restored $($restored.Count) shortcut backup(s)." -ForegroundColor Yellow
        Write-Host "Removed $removedOwnedShortcutCount owned Codex Plus shortcut(s)." -ForegroundColor Yellow
        Write-Host "Restart Codex normally if it is still open." -ForegroundColor Yellow
    }
}

function Launch-Codex {
    param(
        [AllowEmptyString()][string]$LauncherKey,
        [int]$PreferredPort = 0,
        [AllowEmptyString()]
        [string]$ReplyLanguage = '',
        [switch]$NoUpdate
    )

    $startupState = Read-CodexPlusState
    $skipUpdate = $NoUpdate -or ($startupState -and $startupState.NoUpdate -eq $true) -or ($env:CODEX_PLUS_NO_UPDATE -eq '1')
    if (-not $skipUpdate) {
        Invoke-CodexPlusStartupUpdate -TargetDirectory (Get-CodexPlusRuntimeRoot) -NoUpdate:$NoUpdate | Out-Null
    }

    $installInfo = Get-CodexInstallInfo
    if (-not $installInfo.PackageFound -or -not $installInfo.AppExe -or -not (Test-Path -LiteralPath $installInfo.AppExe)) {
        throw 'Codex Desktop was not found.'
    }

    if ([string]::IsNullOrWhiteSpace($LauncherKey)) {
        $LauncherKey = $env:CODEX_PLUS_LAUNCHER_KEY
    }
    $state = Read-CodexPlusState
    $showManagerErrors = [bool]($state -and $state.DeveloperDiagnostics -eq $true)
    $replyLanguageEnabled = Resolve-CodexPlusAgentLanguageEnabled -Requested $ReplyLanguage -State $state
    Set-CodexPlusAgentLanguageConfig -Enabled $replyLanguageEnabled | Out-Null
    if ($state -and $ReplyLanguage) {
        $state.ReplyLanguageEnabled = $replyLanguageEnabled
        Save-CodexPlusState -State $state
    }
    $env:CODEX_HOME = Get-CodexPlusAgentHome
    $statePreferredPort = if ($state -and $state.Port) { [int]$state.Port } else { 0 }
    # A desktop shortcut supplies a fresh candidate port on every invocation.
    # Resolve that candidate against the live shared profile before registering
    # it with the manager; otherwise a second shortcut launch can replace the
    # healthy shared instance and close its auto-kill Job Object.
    $portSeed = if ($PreferredPort -gt 0) { $PreferredPort } else { $statePreferredPort }
    $port = Get-CodexPlusLaunchPort -PreferredPort $portSeed -LauncherKey $LauncherKey
    if ($PreferredPort -le 0 -and ([string]::IsNullOrWhiteSpace($LauncherKey)) -and $state -and $state.Port -ne $port) {
        $state.Port = $port
        $state.UpdatedAt = [DateTimeOffset]::Now.ToString('o')
        Save-CodexPlusState -State $state
    }
    if (Invoke-CodexLaunchRecoveryCheck) {
        return
    }
    if ($env:CODEX_PLUS_DESKTOP_LAUNCH -eq '1') {
        Invoke-CodexGraphicsDriverCheck | Out-Null
    }
    $userDataDirectory = Get-CodexPlusUserDataDirectory -LauncherKey $LauncherKey
    $managerRegistered = $false
    try {
        $registration = Register-CodexPlusManagerInstance -LauncherKey $LauncherKey -Port $port -UserDataDirectory $userDataDirectory
        $activeManagerKey = Get-CodexPlusSharedManagerKey
        $activeRegistration = @($registration.instances | Where-Object {
            [string]$_.launcher_key -eq $activeManagerKey -and [int]$_.port -gt 0
        } | Select-Object -First 1)
        if ($activeRegistration.Count -gt 0) {
            # The manager may protect a healthy shared instance from a stale or
            # concurrent launch request. Continue on the port it actually owns.
            $port = [int]$activeRegistration[0].port
        }
        $managerRegistered = $true
    } catch {
        $managerError = $_.Exception.Message
        Write-CodexPlusManagerClientLog -Event 'manager-registration-error' -Fields @{ launcher_key=$LauncherKey; port=$port; error=$managerError }
        if ($showManagerErrors) {
            Write-Warn "Codex Plus manager registration failed; using one-shot launch injection: $managerError"
        }
    }
    try {
        Start-CodexForRtl -Inspection $installInfo -Port $port -LauncherKey $LauncherKey | Out-Null
    } catch {
        if ($managerRegistered) { Unregister-CodexPlusManagerInstance -LauncherKey $LauncherKey | Out-Null }
        throw
    }
    $injectionReady = $false
    if ($managerRegistered -and -not (Wait-CodexPlusManagerInstanceTarget -LauncherKey $LauncherKey -Port $port)) {
        Write-CodexPlusManagerClientLog -Event 'manager-target-timeout' -Fields @{ launcher_key=$LauncherKey; port=$port }
        if ($showManagerErrors) {
            Write-Warn 'Codex Plus manager did not remain ready through renderer startup; using one-shot launch injection.'
        }
        $managerRegistered = $false
    }
    if ($managerRegistered) {
        $injectionReady = Wait-CodexPlusManagerInstanceInjection -LauncherKey $LauncherKey -Port $port
        if (-not $injectionReady) {
            if ($showManagerErrors) {
                Write-Warn 'Codex Plus renderer injection did not become ready before the startup gate timed out.'
            }
            Write-CodexPlusManagerClientLog -Event 'startup-injection-timeout' -Fields @{ launcher_key=$LauncherKey; port=$port }
        }
    } else {
        try {
            $injectionReady = [bool](Invoke-CodexPlusInjection -Port $port -LauncherKey $LauncherKey)
        } catch {
            $injectionError = $_.Exception.Message
            if ($showManagerErrors) {
                Write-Warn "One-shot Codex Plus injection failed: $injectionError"
            }
            Write-CodexPlusManagerClientLog -Event 'startup-injection-error' -Fields @{ launcher_key=$LauncherKey; port=$port; error=$injectionError }
        }
    }
    if ($injectionReady) {
        Write-CodexPlusManagerClientLog -Event 'startup-injection-ready' -Fields @{ launcher_key=$LauncherKey; port=$port }
    }
}

function Launch-CodexAgentWindow {
    param(
        [AllowEmptyString()]
        [string]$ReplyLanguage = '',
        [AllowEmptyString()]
        [string]$AgentTitle = ''
    )

    # Port probing is not atomic: two agent launchers can both observe the
    # same free port before either Chromium process has bound it. Serialize
    # the complete agent startup (selection through renderer injection) so a
    # new-port launch cannot race another agent and attach two managers to one
    # browser endpoint. The mutex is per-user and is released on every path.
    $portMutex = $null
    $portMutexOwned = $false
    try {
        $sidToken = ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value).Replace('-', '_')
        $portMutex = [Threading.Mutex]::new($false, "Local\CodexPlusAgentLaunch_$sidToken")
        try {
            $portMutexOwned = $portMutex.WaitOne([TimeSpan]::FromMinutes(3))
        } catch [Threading.AbandonedMutexException] {
            # The previous launcher exited while holding the startup gate; the
            # port/profile scan below is authoritative, so safely take over.
            $portMutexOwned = $true
        }
        if (-not $portMutexOwned) { throw 'Timed out waiting for another Codex agent launch to finish.' }

    $installInfo = Get-CodexInstallInfo
    if (-not $installInfo.PackageFound -or -not $installInfo.AppExe -or -not (Test-Path -LiteralPath $installInfo.AppExe)) {
        throw 'Codex Desktop was not found.'
    }

    $agentKey = 'codex-agent-{0}' -f ([guid]::NewGuid().ToString('N'))
    $replyLanguageEnabled = Resolve-CodexPlusAgentLanguageEnabled -Requested $ReplyLanguage -State (Read-CodexPlusState)
    Set-CodexPlusAgentLanguageConfig -Enabled $replyLanguageEnabled | Out-Null
    $env:CODEX_HOME = Get-CodexPlusAgentHome
    $port = Get-CodexPlusAvailablePort -StartPort ((Get-CodexPlusDefaultPort) + 1)
    $userDataDirectory = Get-CodexPlusAgentUserDataDirectory -AgentKey $agentKey
    $registration = Register-CodexPlusManagerInstance `
        -LauncherKey $agentKey `
        -ManagerKey $agentKey `
        -Port $port `
        -UserDataDirectory $userDataDirectory `
        -AgentTitle $AgentTitle

    $managerRegistered = $true
    try {
        Start-CodexWithRtlDebug `
            -AppExe $installInfo.AppExe `
            -Port $port `
            -LauncherKey $agentKey `
            -UserDataDirectory $userDataDirectory `
            -AgentTitle $AgentTitle `
            -StartMinimized

        # Do not return a half-started agent window.  The caller receives the
        # identity only after the manager has observed the renderer and the
        # Plus payload has completed, which removes startup flicker on fresh
        # debug ports and gives close logic a fully owned instance.
        $rendererTimeoutMilliseconds = 120000
        $injectionTimeoutMilliseconds = 300000
        if (-not (Wait-CodexPlusManagerInstanceTarget `
                -LauncherKey $agentKey `
                -ManagerKey $agentKey `
                -Port $port `
                -TimeoutMilliseconds $rendererTimeoutMilliseconds)) {
            throw "Codex agent renderer did not become ready on port $port."
        }
        if (-not (Wait-CodexPlusManagerInstanceInjection `
                -LauncherKey $agentKey `
                -ManagerKey $agentKey `
                -Port $port `
                -TimeoutMilliseconds $injectionTimeoutMilliseconds)) {
            throw "Codex agent RTL injection did not become ready on port $port."
        }
        # Registration returns a pre-start snapshot. Report the live manager
        # state after both readiness gates so callers do not receive stale
        # targets_seen=false / injection_ready=false values for a ready window.
        $readyStatus = Wait-CodexPlusManagerStatus `
            -TimeoutMilliseconds 5000 `
            -ConnectTimeoutMilliseconds 250 `
            -ManagerKey $agentKey
        $readyInstances = @($readyStatus.instances | Where-Object {
            [string]$_.launcher_key -eq $agentKey -and [int]$_.port -eq $port
        } | Select-Object -First 1)
        if (
            $readyInstances.Count -eq 0 `
            -or -not [bool]$readyInstances[0].targets_seen `
            -or -not [bool]$readyInstances[0].injection_ready
        ) {
            throw "Codex agent readiness changed before launch status was returned on port $port."
        }
    } catch {
        try { if ($managerRegistered) { Unregister-CodexPlusManagerInstance -LauncherKey $agentKey -ManagerKey $agentKey | Out-Null } } catch { }
        # If the manager pipe disappeared during startup, retain the same
        # exact profile/port identity for a last-resort cleanup.  This cannot
        # select the shared user window.
        try { Stop-CodexDesktopProcesses -Port $port -LauncherKey $agentKey -CurrentInstanceOnly } catch { }
        throw
    }

    [pscustomobject]@{
        ok = $true
        launcher_key = $agentKey
        manager_key = $agentKey
        agent_title = $AgentTitle
        port = $port
        user_data_dir = $userDataDirectory
        instances = $readyInstances
    }
    } finally {
        if ($portMutex -and $portMutexOwned) {
            try { $portMutex.ReleaseMutex() } catch { }
        }
        if ($portMutex) { $portMutex.Dispose() }
    }
}
