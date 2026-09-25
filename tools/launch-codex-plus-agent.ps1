<#
.SYNOPSIS
    Launch one Codex Plus window for Codex/debugger verification.

.DESCRIPTION
    Starts Codex with a fresh remote-debugging port and an isolated Electron
    profile. The shared user-launched Codex Plus runtime is not reused.
#>
param(
    [AllowEmptyString()][string]$AgentTitle = '',
    [ValidateSet('auto', 'ps', 'exe')][string]$ManagerBackend = 'ps'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($AgentTitle)) {
    $AgentTitle = [string]$env:CODEX_THREAD_TITLE
}
if ([string]::IsNullOrWhiteSpace($AgentTitle)) {
    $AgentTitle = [string]$env:CODEX_AGENT_TITLE
}
$launchArguments = @('-LaunchByAgent')
if (-not [string]::IsNullOrWhiteSpace($AgentTitle)) {
    $launchArguments += @('-AgentTitle', $AgentTitle)
}
$previousManagerBackend = $env:CODEX_PLUS_MANAGER_BACKEND
try {
    if ($ManagerBackend -eq 'auto') {
        Remove-Item Env:\CODEX_PLUS_MANAGER_BACKEND -ErrorAction SilentlyContinue
    } else {
        $env:CODEX_PLUS_MANAGER_BACKEND = $ManagerBackend
    }
    $result = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'patch.ps1') @launchArguments
    $exitCode = $LASTEXITCODE
} finally {
    if ($null -eq $previousManagerBackend) {
        Remove-Item Env:\CODEX_PLUS_MANAGER_BACKEND -ErrorAction SilentlyContinue
    } else {
        $env:CODEX_PLUS_MANAGER_BACKEND = $previousManagerBackend
    }
}
if ($exitCode -ne 0) {
    throw "Codex Plus agent launch failed with exit code $exitCode."
}

$result | Select-Object -Last 1
