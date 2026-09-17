<#
.SYNOPSIS
    Launch one Codex Plus window for Codex/debugger verification.

.DESCRIPTION
    Starts Codex with a fresh remote-debugging port and an isolated Electron
    profile. The shared user-launched Codex Plus runtime is not reused.
#>
param(
    [AllowEmptyString()][string]$AgentTitle = ''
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
$result = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'patch.ps1') @launchArguments
if ($LASTEXITCODE -ne 0) {
    throw "Codex Plus agent launch failed with exit code $LASTEXITCODE."
}

$result | Select-Object -Last 1
