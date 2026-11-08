param(
    [switch]$SkipPayloadSyntaxCheck
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $SkipPayloadSyntaxCheck) {
    # Refuse to deploy a payload that the renderer would reject as a whole.
    & (Join-Path $PSScriptRoot 'test-payload-syntax.ps1') -Quiet
}
. (Join-Path $repo 'patch.ps1') -SkipMain
$runtimeRoot = Install-CodexPlusRuntimeFiles -SourceRoot $repo
Install-CodexPlusLauncherScript -PatchScriptPath (Join-Path $runtimeRoot 'patch.ps1') | Out-Null
Write-Host "Runtime files synced successfully."
