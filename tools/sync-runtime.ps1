$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'patch.ps1') -SkipMain
Install-CodexPlusRuntimeFiles -SourceRoot $repo | Out-Null
Write-Host "Runtime files synced successfully."

