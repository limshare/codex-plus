$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'patch.ps1') -SkipMain

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

$oldLocalAppData = $env:LOCALAPPDATA
$oldUserProfile = $env:USERPROFILE
$oldCodexHome = $env:CODEX_HOME
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-plus-agent-language-' + [guid]::NewGuid().ToString('N'))
try {
    $env:LOCALAPPDATA = $testRoot
    $env:USERPROFILE = Join-Path $testRoot 'User Profile'
    $env:CODEX_HOME = Join-Path $testRoot 'Codex Plus/codex-home'
    $expectedHome = Join-Path $env:USERPROFILE '.codex'
    Assert-True ((Get-CodexPlusAgentHome) -eq $expectedHome) 'Plus should use the regular Codex home, ignoring an inherited private home.'
    $configPath = Set-CodexPlusAgentLanguageConfig -Enabled $true
    Assert-True ($configPath -eq (Join-Path $expectedHome 'config.toml')) 'Install and launch should resolve the shared config.'
    $enabled = [IO.File]::ReadAllText($configPath)
    Assert-True ($enabled -match 'developer_instructions') 'Enabled agent language should write developer_instructions to the shared config.'
    Assert-True ($enabled -match '[\u0590-\u05ff]') 'Enabled agent language should preserve the Hebrew instruction.'

    $originalConfig = "model = `"custom-model`"`r`n"
    [IO.File]::WriteAllText($configPath, $originalConfig)
    Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
    $enabledWithExistingConfig = [IO.File]::ReadAllText($configPath)
    Assert-True ($enabledWithExistingConfig.Contains('model = "custom-model"')) 'Enabled language should preserve existing shared settings.'
    Assert-True (($enabledWithExistingConfig -split 'developer_instructions').Count -eq 2) 'Enabled language should write exactly one managed developer_instructions key.'
    Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
    Assert-True (([IO.File]::ReadAllText($configPath) -split 'developer_instructions').Count -eq 2) 'Repeated enable should not duplicate the managed instruction.'
    Set-CodexPlusAgentLanguageConfig -Enabled $false | Out-Null
    Assert-True ([IO.File]::ReadAllText($configPath) -ceq $originalConfig) 'Disabled language should remove only the managed instruction.'
    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested '' -State $null) 'Agent language should default to on without state.'
    Assert-True (-not (Resolve-CodexPlusAgentLanguageEnabled -Requested 'off' -State $null)) 'The off launch flag should disable agent language.'
    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested 'on' -State ([pscustomobject]@{HebrewReplyEnabled = $false})) 'The on launch flag should override saved state.'
    Assert-True (-not (Get-CodexPlusAgentLanguageEnabled -State ([pscustomobject]@{AgentLanguageEnabled = $false}))) 'Legacy saved state should remain readable.'

    $launcher = New-CodexPlusLauncherScriptContent -PatchScriptPath 'C:\Codex Plus\patch.ps1'
    Assert-True ($launcher.Contains('candidateReply = "off"')) 'The launcher should accept a Hebrew reply override argument.'
    Assert-True ($launcher.Contains('hebrew-reply=')) 'The launcher should recognize the Hebrew reply override argument.'
    Assert-True ($launcher.Contains('-HebrewReply')) 'The launcher should forward the Hebrew reply override to PowerShell.'

    $installer = Get-Content -Raw (Join-Path $repoRoot 'install.ps1')
    Assert-True ($installer.Contains("'src/runtime/agent-language.ps1'")) 'The online installer should stage the agent-language module.'
} finally {
    $env:LOCALAPPDATA = $oldLocalAppData
    $env:USERPROFILE = $oldUserProfile
    $env:CODEX_HOME = $oldCodexHome
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}

Write-Host 'agent-language.tests.ps1 passed'
