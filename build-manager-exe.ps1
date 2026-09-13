[CmdletBinding()]
param([string]$OutputPath)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $root 'src\runtime\ChatGPT Codex Plus Manager.exe'
}

$entryPath = Join-Path $root 'src\runtime\manager-entry.ps1'
if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
    throw "Manager entry script not found: $entryPath"
}

Import-Module ps2exe
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutputPath) | Out-Null
Invoke-PS2EXE -inputFile $entryPath -outputFile $OutputPath -x64 -conHost `
    -title 'ChatGPT Codex Plus Manager' `
    -product 'ChatGPT Codex Plus Manager' `
    -version '1.0.0.0'

if (-not (Test-Path -LiteralPath $OutputPath -PathType Leaf)) {
    throw "PS2EXE did not create the manager executable: $OutputPath"
}

Write-Host "Created $OutputPath" -ForegroundColor Green
