$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'patch.ps1') -SkipMain
$runtimeRoot = Install-CodexPlusRuntimeFiles -SourceRoot $repo
Install-CodexPlusLauncherScript -PatchScriptPath (Join-Path $runtimeRoot 'patch.ps1') | Out-Null
Write-Host "Runtime files synced successfully."
