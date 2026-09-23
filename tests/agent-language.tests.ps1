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
    Assert-True ($enabled.Contains('<!-- End Codex Plus managed language -->')) 'Config should contain the closed managed block.'
    Assert-True ($enabled.Contains('Answer in Hebrew even if the user writes in another language')) 'Config should contain the requested instruction.'
    $agentsPath = Join-Path $expectedHome 'AGENTS.md'
    Assert-True (-not (Test-Path $agentsPath)) 'Must not create AGENTS.md.'
    [IO.File]::WriteAllText($agentsPath, '# Existing guidance')
    $values = @('"Keep existing guidance. \"quoted\" and \\paths"', "'Keep literal guidance.'", ('"""' + "`nKeep multiline guidance.`n[not_a_table]`n" + '"""'), ("'''" + "`nKeep literal multiline guidance.`n[not_a_table]`n" + "'''"))
    foreach ($value in $values) {
        $originalConfig = 'model = "custom-model"' + "`n" + 'developer_instructions = ' + $value + " # keep comment`n[other]`nsetting = true`n"
        [IO.File]::WriteAllText($configPath, $originalConfig)
        Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
        $enabled = [IO.File]::ReadAllText($configPath)
        Assert-True ($enabled.Contains('Keep ')) 'Existing guidance must remain.'
        Assert-True ($enabled.Contains(" # keep comment`n[other]`nsetting = true`n")) 'Other configuration must remain.'
        Set-CodexPlusAgentLanguageConfig -Enabled $true | Out-Null
        Assert-True ([IO.File]::ReadAllText($configPath) -ceq $enabled) 'Enable must be idempotent.'
        Set-CodexPlusAgentLanguageConfig -Enabled $false | Out-Null
        $disabled = [IO.File]::ReadAllText($configPath)
        Assert-True (-not $disabled.Contains('<!-- Codex Plus managed language -->')) 'Disable must remove managed block.'
        if (-not ($value.StartsWith("'") -and -not $value.StartsWith("'''"))) {
            Assert-True ($disabled -ceq $originalConfig) 'Disable must restore existing config.'
        }
        Assert-True ([IO.File]::ReadAllText($agentsPath) -ceq '# Existing guidance') 'AGENTS.md must remain untouched.'
    }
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
