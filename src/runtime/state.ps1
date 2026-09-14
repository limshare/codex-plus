function Get-CodexPlusStateRoot {
    Join-Path $env:LOCALAPPDATA 'Codex Plus'
}

function Get-CodexPlusRuntimeRoot {
    Join-Path (Get-CodexPlusStateRoot) 'runtime'
}

function Get-CodexPlusStatePath {
    Join-Path (Get-CodexPlusStateRoot) 'state.json'
}

function Get-CodexPlusWorkingDirectory {
    $root = Get-CodexPlusStateRoot
    if (-not (Test-Path -LiteralPath $root)) {
        New-Item -ItemType Directory -Force -Path $root | Out-Null
    }
    return $root
}

function Get-CodexLauncherIdentity {
    param([Parameter(Mandatory)][string]$ShortcutPath)

    $normalizedPath = $ShortcutPath.Trim().Trim('"')
    try {
        $normalizedPath = [System.IO.Path]::GetFullPath($normalizedPath)
    } catch {
    }
    $normalizedPath = $normalizedPath.Replace('\\', '\').TrimEnd('\').ToLowerInvariant()

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($normalizedPath))
        return ([BitConverter]::ToString($hashBytes)).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }
}

function Get-CodexPlusUserDataDirectory {
    param([AllowEmptyString()][string]$LauncherKey)

    $profileRoot = Join-Path (Get-CodexPlusStateRoot) 'profile'
    # Codex owns the cross-window state only when all Plus windows use the
    # same Electron profile. LauncherKey remains an instance identity for
    # logging and manager calls, but must not split the Codex storage again.
    $profilePath = Join-Path $profileRoot 'shared'
    if (-not (Test-Path -LiteralPath $profilePath)) {
        New-Item -ItemType Directory -Force -Path $profilePath | Out-Null
    }
    return $profilePath
}

function Get-CodexPlusAgentUserDataDirectory {
    param([Parameter(Mandatory)][string]$AgentKey)

    $profileRoot = Join-Path (Get-CodexPlusStateRoot) 'profile'
    $safeKey = [regex]::Replace($AgentKey, '[^a-zA-Z0-9._-]', '_')
    $profilePath = Join-Path $profileRoot ("agent-{0}" -f $safeKey)
    if (-not (Test-Path -LiteralPath $profilePath)) {
        New-Item -ItemType Directory -Force -Path $profilePath | Out-Null
    }
    return $profilePath
}

function Test-CodexPlusAgentLauncherKey {
    param([AllowEmptyString()][string]$LauncherKey)

    return $LauncherKey -like 'codex-agent-*'
}

function Get-CodexPlusSharedManagerKey {
    'shared'
}

function Read-CodexPlusState {
    $path = Get-CodexPlusStatePath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $state = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $ownedArtifacts = @()
        if ($state.PSObject.Properties.Name -contains 'OwnedArtifacts') {
            $ownedArtifacts = @($state.OwnedArtifacts)
        } elseif ($state.PSObject.Properties.Name -contains 'ShortcutBackups') {
            $ownedArtifacts = @($state.ShortcutBackups | ForEach-Object { $_.OriginalPath } | Where-Object { $_ })
        }

        [pscustomobject]@{
            Version = if ($state.PSObject.Properties.Name -contains 'Version') { [int]$state.Version } else { 1 }
            Port = $state.Port
            PackageVersion = $state.PackageVersion
            InstallLocation = $state.InstallLocation
            AppExe = $state.AppExe
            RuntimeRoot = if ($state.RuntimeRoot) { $state.RuntimeRoot } else { Get-CodexPlusRuntimeRoot }
            LauncherScriptPath = if ($state.LauncherScriptPath) { $state.LauncherScriptPath } else { Get-CodexPlusLauncherScriptPath }
            ReplyLanguageEnabled = if ($state.PSObject.Properties.Name -contains 'ReplyLanguageEnabled') {
                [bool]$state.ReplyLanguageEnabled
            } else { $true }
            DeveloperDiagnostics = if ($state.PSObject.Properties.Name -contains 'DeveloperDiagnostics') {
                [bool]$state.DeveloperDiagnostics
            } else { $false }
            NoUpdate = if ($state.PSObject.Properties.Name -contains 'NoUpdate') { [bool]$state.NoUpdate } else { $false }
            RuntimeCommitSha = if ($state.PSObject.Properties.Name -contains 'RuntimeCommitSha') { [string]$state.RuntimeCommitSha } else { '' }
            LastUpdateCheck = $state.LastUpdateCheck
            LastUpdated = $state.LastUpdated
            ShortcutBackups = @($state.ShortcutBackups)
            OwnedArtifacts = @($ownedArtifacts)
            UpdatedAt = $state.UpdatedAt
        }
    } catch {
        Write-Warn "Codex Plus state is unreadable and will be replaced: $($_.Exception.Message)"
        return $null
    }
}

function Save-CodexPlusState {
    param([Parameter(Mandatory)]$State)

    $root = Get-CodexPlusStateRoot
    if (-not (Test-Path -LiteralPath $root)) {
        New-Item -ItemType Directory -Force -Path $root | Out-Null
    }
    $State | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Get-CodexPlusStatePath) -Encoding UTF8
}

function New-CodexPlusState {
    param(
        [Parameter(Mandatory)]$InstallInfo,
        [int]$Port = (Get-CodexPlusDefaultPort),
        [bool]$ReplyLanguageEnabled = $true,
        [switch]$DeveloperDiagnostics,
        [object[]]$ShortcutBackups = @(),
        [string[]]$OwnedArtifacts = @(),
        [switch]$NoUpdate
    )

    $allOwnedArtifacts = @(
        @($ShortcutBackups | ForEach-Object { $_.OriginalPath })
        $OwnedArtifacts
    ) | Where-Object { $_ } | Select-Object -Unique

    [pscustomobject]@{
        Version = 1
        Port = $Port
        PackageVersion = $InstallInfo.PackageVersion
        InstallLocation = $InstallInfo.InstallLocation
        AppExe = $InstallInfo.AppExe
        RuntimeRoot = Get-CodexPlusRuntimeRoot
        LauncherScriptPath = Get-CodexPlusLauncherScriptPath
        ReplyLanguageEnabled = $ReplyLanguageEnabled
        DeveloperDiagnostics = [bool]$DeveloperDiagnostics
        NoUpdate = [bool]$NoUpdate
        RuntimeCommitSha = ''
        LastUpdateCheck = $null
        LastUpdated = $null
        ShortcutBackups = @($ShortcutBackups)
        OwnedArtifacts = @($allOwnedArtifacts)
        UpdatedAt = [DateTimeOffset]::Now.ToString('o')
    }
}
