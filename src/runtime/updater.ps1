function Get-CodexPlusTrackedRuntimeFiles {
    @(
        'patch.ps1',
        'src/runtime/ChatGPT Codex Plus Manager.exe',
        'src/runtime/assets/codex-plus.ico',
        'src/runtime/dashboard-server.ps1',
        'src/runtime/dashboard/index.html',
        'src/runtime/global-manager.ps1',
        'src/runtime/update-recovery.ps1',
        'src/shared/logging.ps1',
        'src/shared/prompting.ps1',
        'src/shared/asar.ps1',
        'src/codex/rtl-shared.ps1',
        'src/codex/detection.ps1',
        'src/codex/new-chat-button.ps1',
        'src/codex/new-window-button.ps1',
        'src/codex/rtl-payload.ps1',
        'src/codex/rtl-payload-Plan.ps1',
        'src/codex/payload-bundle.ps1',
        'src/codex/activity-onboarding-hider.ps1',
        'src/codex/open-elsewhere-hider.ps1',
        'src/codex/context-badge.ps1',
        'src/codex/split-model-effort-selector.ps1',
        'src/codex/project-selector-guard.ps1',
        'src/codex/sidebar-paging.ps1',
        'src/codex/auto-continue.ps1',
        'src/runtime/state.ps1',
        'src/runtime/agent-language.ps1',
        'src/runtime/files.ps1',
        'src/runtime/shortcuts.ps1',
        'src/runtime/launch.ps1',
        'src/runtime/patching.ps1',
        'src/runtime/updater.ps1',
        'src/ui/menu.ps1'
    )
}

function Get-CodexPlusGitHubRepoInfo {
    $repo = if ($env:CODEX_PLUS_REPO) { $env:CODEX_PLUS_REPO } else { 'limudim972/codex-plus' }
    $branch = if ($env:CODEX_PLUS_BRANCH) { $env:CODEX_PLUS_BRANCH } else { 'main' }
    [pscustomobject]@{
        Repo = $repo
        Branch = $branch
        ApiCommitUrl = "https://api.github.com/repos/$repo/commits/$branch"
    }
}

function Get-CodexPlusRemoteBytes {
    param(
        [Parameter(Mandatory)][string]$Url,
        [int]$TimeoutSeconds = 5
    )

    Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue
    $client = [System.Net.Http.HttpClient]::new()
    try {
        $client.Timeout = [TimeSpan]::FromSeconds([Math]::Max(1, $TimeoutSeconds))
        $client.DefaultRequestHeaders.UserAgent.ParseAdd('CodexPlus-Updater')
        $response = $client.GetAsync($Url).GetAwaiter().GetResult()
        $response.EnsureSuccessStatusCode()
        try { return $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult() } finally { $response.Dispose() }
    } finally {
        $client.Dispose()
    }
}

function Get-CodexPlusRemoteCommitSha {
    param([int]$TimeoutSeconds = 3)

    $repoInfo = Get-CodexPlusGitHubRepoInfo
    try {
        $bytes = Get-CodexPlusRemoteBytes -Url $repoInfo.ApiCommitUrl -TimeoutSeconds $TimeoutSeconds
        $response = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        if ($response -and $response.sha -match '^[0-9a-fA-F]{40}$') {
            return [string]$response.sha
        }
    } catch {
    }
    return $null
}

function Get-CodexPlusSha256Bytes {
    param([Parameter(Mandatory)][byte[]]$Bytes)

    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($algorithm.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant()
    } finally {
        $algorithm.Dispose()
    }
}

function Test-CodexPlusSafeRelativePath {
    param([Parameter(Mandatory)][string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path) -or [IO.Path]::IsPathRooted($Path)) { return $false }
    $normalized = $Path.Replace('\', '/')
    if ($normalized.StartsWith('/') -or $normalized -match '(^|/)\.\.(\/|$)' -or $normalized -match '^[A-Za-z]:') { return $false }
    return $true
}

function Test-CodexPlusStagedPowerShellFile {
    param([Parameter(Mandatory)][string]$Path)

    $tokens = $null
    $errors = $null
    [Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors) | Out-Null
    if (@($errors).Count -gt 0) {
        throw "Downloaded PowerShell file failed validation: $Path"
    }
}

function Get-CodexPlusRemoteManifest {
    param(
        [Parameter(Mandatory)][string]$RawBaseUrl,
        [int]$TimeoutSeconds = 5
    )

    $url = "$RawBaseUrl/runtime-manifest.json"
    $bytes = Get-CodexPlusRemoteBytes -Url $url -TimeoutSeconds $TimeoutSeconds
    $manifest = ([Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)) | ConvertFrom-Json
    if (-not $manifest -or [int]$manifest.schema -ne 1 -or @($manifest.files).Count -eq 0) {
        throw 'The remote Codex Plus runtime manifest is invalid.'
    }
    return [pscustomobject]@{ Manifest = $manifest; Bytes = $bytes }
}

function Update-CodexPlusRuntimeFilesFromCommit {
    param(
        [Parameter(Mandatory)][string]$TargetDirectory,
        [Parameter(Mandatory)][string]$CommitSha,
        [int]$TimeoutSeconds = 5
    )

    $repoInfo = Get-CodexPlusGitHubRepoInfo
    $rawBaseUrl = "https://raw.githubusercontent.com/$($repoInfo.Repo)/$CommitSha"
    $remoteManifest = Get-CodexPlusRemoteManifest -RawBaseUrl $rawBaseUrl -TimeoutSeconds $TimeoutSeconds
    $manifest = $remoteManifest.Manifest
    $parent = Split-Path -Parent $TargetDirectory
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }

    $stageDir = Join-Path $parent ('.codex-plus-update-' + [guid]::NewGuid().ToString('N'))
    $backupDir = Join-Path $parent ('.codex-plus-backup-' + [guid]::NewGuid().ToString('N'))
    $stageMoved = $false
    try {
        New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
        foreach ($entry in @($manifest.files)) {
            $sourcePath = [string]$entry.path
            $targetPath = if ($entry.target) { [string]$entry.target } else { $sourcePath }
            if (-not (Test-CodexPlusSafeRelativePath -Path $sourcePath) -or -not (Test-CodexPlusSafeRelativePath -Path $targetPath)) {
                throw "Unsafe path in the remote runtime manifest: $sourcePath"
            }
            if ($entry.sha256 -notmatch '^[0-9a-fA-F]{64}$') {
                throw "Missing SHA-256 for remote runtime file: $sourcePath"
            }

            $destination = Join-Path $stageDir ($targetPath.Replace('/', '\'))
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
            $bytes = Get-CodexPlusRemoteBytes -Url "$rawBaseUrl/$($sourcePath.Replace('\', '/'))" -TimeoutSeconds $TimeoutSeconds
            if ($entry.size -ne $null -and [int64]$entry.size -ne $bytes.Length) {
                throw "Size mismatch for remote runtime file: $sourcePath"
            }
            $actualHash = Get-CodexPlusSha256Bytes -Bytes $bytes
            if ($actualHash -ne ([string]$entry.sha256).ToLowerInvariant()) {
                throw "SHA-256 mismatch for remote runtime file: $sourcePath"
            }
            [IO.File]::WriteAllBytes($destination, $bytes)
            if ([IO.Path]::GetExtension($destination) -ieq '.ps1') {
                Test-CodexPlusStagedPowerShellFile -Path $destination
            }
        }

        [IO.File]::WriteAllBytes((Join-Path $stageDir 'runtime-manifest.json'), $remoteManifest.Bytes)
        $patchPath = Join-Path $stageDir 'patch.ps1'
        if (-not (Test-Path -LiteralPath $patchPath -PathType Leaf)) { throw 'The update did not contain patch.ps1.' }

        if (Test-Path -LiteralPath $TargetDirectory) {
            Move-Item -LiteralPath $TargetDirectory -Destination $backupDir -Force
        }
        Move-Item -LiteralPath $stageDir -Destination $TargetDirectory -Force
        $stageMoved = $true

        # Regenerate the user-specific launcher from the new runtime copy.
        $newFiles = Join-Path $TargetDirectory 'src\runtime\files.ps1'
        if (Test-Path -LiteralPath $newFiles) { . $newFiles }
        Install-CodexPlusLauncherScript -PatchScriptPath $patchPath.Replace($stageDir, $TargetDirectory) | Out-Null

        if (Test-Path -LiteralPath $backupDir) {
            Remove-Item -LiteralPath $backupDir -Recurse -Force
        }
        return $true
    } catch {
        if ($stageMoved -and (Test-Path -LiteralPath $TargetDirectory)) {
            Remove-Item -LiteralPath $TargetDirectory -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path -LiteralPath $backupDir) {
            try { Move-Item -LiteralPath $backupDir -Destination $TargetDirectory -Force -ErrorAction Stop }
            catch { Write-Warn "Codex Plus rollback could not restore the previous runtime: $($_.Exception.Message)" }
        }
        throw
    } finally {
        if (Test-Path -LiteralPath $stageDir) { Remove-Item -LiteralPath $stageDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Test-CodexPlusUpdateAvailable {
    param([int]$TimeoutSeconds = 3)

    $state = Read-CodexPlusState
    $currentSha = if ($state -and $state.RuntimeCommitSha) { [string]$state.RuntimeCommitSha } else { '' }
    $remoteSha = Get-CodexPlusRemoteCommitSha -TimeoutSeconds $TimeoutSeconds
    [pscustomobject]@{
        UpdateAvailable = ($remoteSha -and $remoteSha -ne $currentSha)
        RemoteSha = $remoteSha
        CurrentSha = $currentSha
    }
}

function Update-CodexPlus {
    param(
        [string]$TargetDirectory = '',
        [switch]$Force,
        [switch]$Silent,
        [int]$TimeoutSeconds = 5
    )

    if ([string]::IsNullOrWhiteSpace($TargetDirectory)) { $TargetDirectory = Get-CodexPlusRuntimeRoot }
    $repoInfo = Get-CodexPlusGitHubRepoInfo
    $state = Read-CodexPlusState
    $currentSha = if ($state -and $state.RuntimeCommitSha) { [string]$state.RuntimeCommitSha } else { '' }
    if (-not $Silent) { Write-Host "Checking for Codex Plus updates from $($repoInfo.Repo) ($($repoInfo.Branch))..." -ForegroundColor Cyan }

    $remoteSha = Get-CodexPlusRemoteCommitSha -TimeoutSeconds ([Math]::Min(3, $TimeoutSeconds))
    if (-not $remoteSha) { throw 'Could not resolve the latest Codex Plus commit from GitHub.' }
    if (-not $Force -and $currentSha -and $remoteSha -eq $currentSha) {
        if ($state) {
            $state | Add-Member -NotePropertyName 'LastUpdateCheck' -NotePropertyValue ([DateTimeOffset]::Now.ToString('o')) -Force
            Save-CodexPlusState -State $state
        }
        if (-not $Silent) { Write-Host "Codex Plus is already up to date ($($remoteSha.Substring(0, 7)))." -ForegroundColor Green }
        return $false
    }

    try {
        Update-CodexPlusRuntimeFilesFromCommit -TargetDirectory $TargetDirectory -CommitSha $remoteSha -TimeoutSeconds $TimeoutSeconds | Out-Null
        if (-not $state) {
            $installInfo = Get-CodexInstallInfo
            $state = New-CodexPlusState -InstallInfo $installInfo
        }
        $state | Add-Member -NotePropertyName 'RuntimeCommitSha' -NotePropertyValue $remoteSha -Force
        $state | Add-Member -NotePropertyName 'LastUpdateCheck' -NotePropertyValue ([DateTimeOffset]::Now.ToString('o')) -Force
        $state | Add-Member -NotePropertyName 'LastUpdated' -NotePropertyValue ([DateTimeOffset]::Now.ToString('o')) -Force
        Save-CodexPlusState -State $state
        if (-not $Silent) { Write-Host "Codex Plus updated from GitHub ($($remoteSha.Substring(0, 7)))." -ForegroundColor Green }
        return $true
    } catch {
        if (-not $Silent) { Write-Warn "Codex Plus update failed; the previous runtime was kept: $($_.Exception.Message)" }
        return $false
    }
}

function Invoke-CodexPlusStartupUpdate {
    param(
        [string]$TargetDirectory = '',
        [switch]$NoUpdate,
        [int]$TimeoutSeconds = 3
    )

    if ($NoUpdate -or $env:CODEX_PLUS_NO_UPDATE -eq '1') { return $false }
    try {
        return [bool](Update-CodexPlus -TargetDirectory $TargetDirectory -Silent -TimeoutSeconds $TimeoutSeconds)
    } catch {
        return $false
    }
}
