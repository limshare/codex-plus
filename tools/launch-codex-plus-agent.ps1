<#
.SYNOPSIS
    Launch one Codex Plus window for Codex/debugger verification.

.DESCRIPTION
    Starts Codex with a fresh remote-debugging port and an isolated Electron
    profile. The shared user-launched Codex Plus runtime is not reused.
#>
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$result = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'patch.ps1') -LaunchCodexAgent
if ($LASTEXITCODE -ne 0) {
    throw "Codex Plus agent launch failed with exit code $LASTEXITCODE."
}

$result | Select-Object -Last 1
