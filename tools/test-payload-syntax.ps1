param(
    [switch]$Quiet
)

# Validates the JavaScript that Codex Plus injects into the renderer. A single
# SyntaxError anywhere in the bundle makes Runtime.evaluate discard the whole
# payload, so every module and the combined bundle are parsed with `node --check`.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'patch.ps1') -SkipMain

$node = Get-Command -Name node -ErrorAction SilentlyContinue
if (-not $node) {
    throw 'node is required to validate the Codex Plus payload syntax.'
}

$bundleSource = Get-Content -Raw -LiteralPath (Join-Path $repo 'src\codex\payload-bundle.ps1')
$moduleFunctions = @(
    [regex]::Matches($bundleSource, '(?m)^\s+(Get-Codex\w+Payload\w*)\s*$') |
        ForEach-Object { $_.Groups[1].Value }
)
if ($moduleFunctions.Count -eq 0) {
    throw 'No payload module functions were found in src\codex\payload-bundle.ps1.'
}

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-plus-payload-check-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$failures = @()
try {
    $targets = [ordered]@{}
    foreach ($function in $moduleFunctions) { $targets[$function] = (& $function) }
    $targets['Get-CodexPlusPayloadBundle (combined)'] = Get-CodexPlusPayloadBundle

    $index = 0
    foreach ($name in $targets.Keys) {
        $index++
        $path = Join-Path $tempRoot ('{0:D2}.js' -f $index)
        [System.IO.File]::WriteAllText($path, [string]$targets[$name], (New-Object System.Text.UTF8Encoding($false)))
        $output = & $node.Path --check $path 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) {
            $failures += "[$name]`n$($output | Out-String)"
        } elseif (-not $Quiet) {
            Write-Host "OK  $name"
        }
    }
} finally {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) {
    throw "Codex Plus payload syntax check failed:`n$($failures -join "`n")"
}
if (-not $Quiet) { Write-Host 'Codex Plus payload syntax check passed.' }
