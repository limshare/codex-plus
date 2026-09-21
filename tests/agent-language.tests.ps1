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
    $agentsPath = Join-Path $expectedHome 'AGENTS.md'
    $enabledAgents = [IO.File]::ReadAllText($agentsPath)
    $expectedInstruction = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('16LXoNeUINeR16LXkdeo15nXqiDXkNec15Ag15DXnSDXlNee16nXqtee16kg157Xkden16kg15HXntek15XXqNepINep16TXlCDXkNeX16jXqi4g16nXnteV16gg16fXldeTLCDXpNen15XXk9eV16osINeg16rXmdeR15nXnSwg15vXqteV15HXldeqIFVSTCDXldep157XldeqINee15XXpteo15nXnSDXnNec15Ag16nXmdeg15XXmS4='))
    Assert-True ($enabledAgents.Contains('<!-- Codex Plus managed language -->')) 'Enabled agent language should write the managed global AGENTS block.'
    Assert-True ($enabledAgents.Contains($expectedInstruction)) 'Managed global AGENTS guidance should require Hebrew unless another language is explicitly requested.'

    $originalConfig = "model = `"custom-model`"`r`n"
    [IO.File]::WriteAllText($configPath, $originalConfig)
    Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
    $enabledWithExistingConfig = [IO.File]::ReadAllText($configPath)
    Assert-True ($enabledWithExistingConfig.Contains('model = "custom-model"')) 'Enabled language should preserve existing shared settings.'
    Assert-True (($enabledWithExistingConfig -split 'developer_instructions').Count -eq 2) 'Enabled language should write exactly one managed developer_instructions key.'
    Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
    Assert-True (([IO.File]::ReadAllText($configPath) -split 'developer_instructions').Count -eq 2) 'Repeated enable should not duplicate the managed instruction.'
    Assert-True (([IO.File]::ReadAllText($agentsPath) -split '<!-- Codex Plus managed language -->').Count -eq 2) 'Repeated enable should not duplicate the managed global AGENTS block.'
    $originalAgents = "# Existing global guidance`r`n"
    [IO.File]::WriteAllText($agentsPath, $originalAgents)
    Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
    Assert-True ([IO.File]::ReadAllText($agentsPath).Contains('# Existing global guidance')) 'Enabled language should preserve existing global AGENTS guidance.'
    Set-CodexPlusAgentLanguageConfig -Enabled $false | Out-Null
    Assert-True ([IO.File]::ReadAllText($configPath) -ceq $originalConfig) 'Disabled language should remove only the managed instruction.'
    Assert-True ([IO.File]::ReadAllText($agentsPath) -ceq $originalAgents) 'Disabled language should remove only the managed global AGENTS block.'
    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested '' -State $null) 'Agent language should default to on without state.'
    Assert-True (Resolve-CodexPlusAgentLanguageEnabled -Requested 'Hebrew' -State $null) 'The Hebrew reply language should enable the Hebrew instruction.'
    Assert-True (-not (Resolve-CodexPlusAgentLanguageEnabled -Requested 'Off' -State $null)) 'The Off reply language should disable agent language.'
    Assert-True (-not (Get-CodexPlusAgentLanguageEnabled -State ([pscustomobject]@{ReplyLanguageEnabled = $false}))) 'Saved reply language state should be readable.'

    $launcher = New-CodexPlusLauncherScriptContent -PatchScriptPath 'C:\Codex Plus\patch.ps1'
    Assert-True ($launcher.Contains('candidateLanguage = Mid(argumentValue, 16)')) 'The launcher should accept a reply language override argument.'
    Assert-True ($launcher.Contains('reply-language=')) 'The launcher should recognize the reply language override argument.'
    Assert-True ($launcher.Contains('-ReplyLanguage')) 'The launcher should forward the reply language override to PowerShell.'
    Assert-True (-not $launcher.Contains('hebrew-reply=')) 'The launcher should not preserve the removed Hebrew reply override argument.'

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
