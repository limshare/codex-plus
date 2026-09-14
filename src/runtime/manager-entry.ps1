<#
.SYNOPSIS
    Entry point for the native-named Codex Plus global manager executable.

The compiled executable intentionally loads the installed runtime so normal
runtime updates continue to apply without embedding a second copy of the
manager implementation.
#>
param([AllowEmptyString()][string]$ManagerKey = 'shared')

$runtimeRoot = Join-Path $env:LOCALAPPDATA 'Codex Plus\runtime'
$patchPath = Join-Path $runtimeRoot 'patch.ps1'
if (-not (Test-Path -LiteralPath $patchPath -PathType Leaf)) {
    throw "Codex Plus runtime patch was not found: $patchPath"
}

. $patchPath -SkipMain -StartGlobalManager -ManagerKey $ManagerKey
