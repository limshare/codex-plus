$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$installInfo = [pscustomobject]@{
    PackageVersion = 'test'
    InstallLocation = 'C:\Codex'
    AppExe = 'C:\Codex\Codex.exe'
}
$defaultState = New-CodexPlusState -InstallInfo $installInfo
$developerState = New-CodexPlusState -InstallInfo $installInfo -DeveloperDiagnostics

Assert-True (-not $defaultState.DeveloperDiagnostics) 'Manager diagnostics must be disabled for normal installs.'
Assert-True ([bool]$developerState.DeveloperDiagnostics) 'Developer diagnostics must be enabled when explicitly requested.'

$launchBody = (Get-Command -Name Launch-Codex -CommandType Function).ScriptBlock.ToString()
Assert-True ($launchBody.Contains('$showManagerErrors = [bool]($state -and $state.DeveloperDiagnostics -eq $true)')) 'Launch should derive manager error visibility from the saved developer diagnostics flag.'
Assert-True ($launchBody.Contains("Write-CodexPlusManagerClientLog -Event 'manager-registration-error'")) 'Hidden manager errors must still be written to the client log.'
Assert-True ($launchBody.Contains('if ($showManagerErrors)')) 'Manager warnings should be visible only in developer diagnostics mode.'

$installerBody = Get-Content -Raw (Join-Path $repoRoot 'install.ps1')
Assert-True ($installerBody.Contains('[switch]$DeveloperDiagnostics')) 'The local installer should expose the explicit developer diagnostics switch.'
Assert-True ($installerBody.Contains('-DeveloperDiagnostics:$DeveloperDiagnostics')) 'The local installer should not infer diagnostics from LocalDev, because the EXE uses LocalDev internally.'

Write-Host 'manager-diagnostics.tests.ps1 passed'
